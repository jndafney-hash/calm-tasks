import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/gaming.dart';
import '../../core/hint_chat.dart';
import '../../data/hint_store.dart';
import '../../platform/ai_key.dart';
import '../../platform/links.dart';
import '../store_scope.dart';
import '../widgets/keep_place.dart' show Draft;
import 'gaming_widgets.dart';
import '../voice.dart';

const _purple = Color(0xFF6C5CE7);
const _lilac = Color(0xFF9B7CF0);

/// Build 332: screenshots shared from another app → pick the game (Now
/// Playing first, then the rest A–Z) → its hint chat with them attached.
Future<void> shareToHint(BuildContext context, List<String> files) async {
  final store = StoreScope.read(context);
  final games = <(int, Game)>[];
  for (final (l, _) in store.index.listTree()) {
    if (!showsGaming(store, l.id)) continue;
    for (final g in gamingOf(store, l.id).games) {
      games.add((l.id, g));
    }
  }
  games.sort((a, b) {
    final pa = a.$2.status == GameStatus.playing ? 0 : 1;
    final pb = b.$2.status == GameStatus.playing ? 0 : 1;
    if (pa != pb) return pa - pb;
    return a.$2.title.toLowerCase().compareTo(b.$2.title.toLowerCase());
  });
  if (games.isEmpty) {
    ScaffoldMessenger.maybeOf(context)?.showSnackBar(
      const SnackBar(content: Text('Add a game to a Gaming page first')),
    );
    return;
  }
  final pick = await showModalBottomSheet<(int, Game)>(
    context: context,
    showDragHandle: true,
    isScrollControlled: true,
    builder: (s) => _GamePick(games: games),
  );
  if (pick == null || !context.mounted) return;
  openHintChat(context, pick.$1, pick.$2.id, images: files);
}

class _GamePick extends StatefulWidget {
  const _GamePick({required this.games});
  final List<(int, Game)> games;

  @override
  State<_GamePick> createState() => _GamePickState();
}

class _GamePickState extends State<_GamePick> {
  String _q = '';

  @override
  Widget build(BuildContext context) {
    final shown = [
      for (final x in widget.games)
        if (_q.isEmpty || x.$2.title.toLowerCase().contains(_q)) x,
    ];
    return SizedBox(
      height: MediaQuery.sizeOf(context).height * 0.7,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              '✨ Which game is it?',
              style: Theme.of(context).textTheme.titleMedium,
            ),
            const SizedBox(height: 8),
            TextField(
              key: const ValueKey('hint-pick-search'),
              decoration: const InputDecoration(
                prefixIcon: Icon(Icons.search_rounded),
                hintText: 'Search your games',
              ),
              onChanged: (v) => setState(() => _q = v.trim().toLowerCase()),
            ),
            Expanded(
              child: ListView(
                children: [
                  for (final (listId, g) in shown)
                    ListTile(
                      key: ValueKey('hint-pick-${g.id}'),
                      leading: const Icon(Icons.sports_esports_rounded),
                      title: Text(g.title),
                      subtitle: g.status == GameStatus.playing
                          ? const Text('Now Playing')
                          : null,
                      onTap: () => Navigator.pop(context, (listId, g)),
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

void openHintChat(
  BuildContext context,
  int listId,
  String gameId, {
  String? ask,
  List<String> images = const [],
}) => Navigator.of(context).push(
  MaterialPageRoute<void>(
    builder: (_) =>
        HintChat(listId: listId, gameId: gameId, ask: ask, images: images),
  ),
);

/// ✨ Ask Claude when you're stuck (build 265): a chat per game that knows
/// where you left off, takes photos and screenshots, gives a small hint
/// first, and can save a good answer as a tip.
class HintChat extends StatefulWidget {
  const HintChat({
    super.key,
    required this.listId,
    required this.gameId,
    this.ask,
    this.images = const [],
  });
  final int listId;
  final String gameId;

  /// Sent right away (a quick ask from the game page).
  final String? ask;

  /// Pictures already attached (shared screenshots).
  final List<String> images;

  @override
  State<HintChat> createState() => _HintChatState();
}

class _HintChatState extends State<HintChat> {
  final _text = TextEditingController();
  final _scroll = ScrollController();
  late List<HintTurn> _turns;
  late List<String> _pics = [...widget.images];
  bool _sending = false;
  bool _spoilers = false;
  String? _problem;

  @override
  void initState() {
    super.initState();
    final store = StoreScope.read(context);
    _turns = [...HintStore.turns(store, widget.listId, widget.gameId)];
    _spoilers = store.pref('hints.spoilers') == '1';
    // Build 330: a half-typed question stays with this game.
    _draft = Draft(store, 'hint.${widget.listId}.${widget.gameId}', _text);
    final ask = widget.ask;
    if (ask != null && AiKey.has(store)) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _send(ask));
    }
  }

  late final Draft _draft;

  @override
  void dispose() {
    _draft.dispose();
    _text.dispose();
    _scroll.dispose();
    super.dispose();
  }

  Game? get _game =>
      gamingOf(StoreScope.read(context), widget.listId).game(widget.gameId);

  String get _device {
    final data = gamingOf(StoreScope.read(context), widget.listId);
    final g = _game;
    if (g == null) return '';
    return [for (final id in g.installedOn) ?data.device(id)?.name].join(', ');
  }

  Future<void> _send(String text) async {
    final g = _game;
    final t = text.trim();
    if (g == null || _sending || (t.isEmpty && _pics.isEmpty)) return;
    final store = StoreScope.read(context);
    final mine = HintTurn(user: true, text: t, images: _pics, at: store.now);
    setState(() {
      _turns = [..._turns, mine];
      _pics = [];
      _text.clear();
      _draft.sent();
      _sending = true;
      _problem = null;
    });
    _toEnd();
    final r = await HintStore.ask(
      store,
      g,
      _turns,
      spoilers: _spoilers,
      device: _device,
    );
    if (!mounted) return;
    switch (r) {
      case HintAnswer(:final turn):
        setState(() => _turns = [..._turns, turn]);
        await HintStore.save(store, widget.listId, widget.gameId, _turns);
      case HintProblem(:final message):
        // Your question stays in the box to try again.
        setState(() {
          _turns = [..._turns]..removeLast();
          _pics = mine.images;
          _text.text = mine.text;
          _problem = message;
        });
    }
    if (mounted) setState(() => _sending = false);
    _toEnd();
  }

  void _toEnd() => WidgetsBinding.instance.addPostFrameCallback((_) {
    if (_scroll.hasClients) {
      _scroll.animateTo(
        _scroll.position.maxScrollExtent,
        duration: const Duration(milliseconds: 300),
        curve: Curves.easeOutCubic,
      );
    }
  });

  Future<void> _addPicture({required bool camera}) async {
    String? path;
    if (camera) {
      path = await HintStore.takePhoto();
    } else {
      final r = await FilePicker.pickFiles(type: FileType.image);
      path = r.isEmpty ? null : r.first.path;
    }
    if (path == null) return;
    final small = await HintStore.shrink(path) ?? path;
    if (mounted) setState(() => _pics = [..._pics, small]);
  }

  Future<void> _saveTip(HintTurn t) async {
    final store = StoreScope.read(context);
    final g = _game;
    if (g == null) return;
    await saveGaming(
      store,
      widget.listId,
      gamingOf(
        store,
        widget.listId,
      ).withGame(g.copyWith(tips: [...g.tips, t.text])),
    );
    if (mounted) {
      ScaffoldMessenger.of(context)
          .showSnackBar(const SnackBar(content: Text('Saved to your tips')));
    }
  }

  @override
  Widget build(BuildContext context) {
    final store = StoreScope.of(context);
    final g = _game;
    final hasKey = AiKey.has(store);
    return Scaffold(
      key: const ValueKey('hint-chat'),
      appBar: AppBar(
        foregroundColor: Colors.white,
        flexibleSpace: const DecoratedBox(
          decoration: BoxDecoration(
            gradient: LinearGradient(colors: [_purple, _lilac]),
          ),
        ),
        title: Text('✨ ${g?.title ?? 'Hints'}'),
        actions: [
          IconButton(
            key: const ValueKey('hint-settings'),
            tooltip: 'Hint settings',
            icon: const Icon(Icons.tune_rounded),
            onPressed: () => showHintSettings(
              context,
              onCleared: () {
                setState(() => _turns = []);
              },
              listId: widget.listId,
              gameId: widget.gameId,
            ),
          ),
        ],
      ),
      body: !hasKey
          ? const _KeySetup()
          : Column(
              children: [
                Expanded(
                  child: ListView(
                    controller: _scroll,
                    padding: const EdgeInsets.fromLTRB(12, 12, 12, 8),
                    children: [
                      if (_turns.isEmpty) _Hello(title: g?.title ?? ''),
                      for (final t in _turns)
                        _Bubble(turn: t, onTip: () => _saveTip(t)),
                      if (_sending) const _Thinking(),
                      if (_problem != null)
                        Padding(
                          padding: const EdgeInsets.all(8),
                          child: Text(
                            _problem!,
                            key: const ValueKey('hint-problem'),
                            style: TextStyle(
                              color: Theme.of(context).colorScheme.error,
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
                _Composer(
                  text: _text,
                  pics: _pics,
                  sending: _sending,
                  spoilers: _spoilers,
                  onSpoilers: (v) {
                    setState(() => _spoilers = v);
                    store.setPref('hints.spoilers', v ? '1' : '0');
                  },
                  onQuick: _send,
                  onSend: () => _send(_text.text),
                  onCamera: () => _addPicture(camera: true),
                  onGallery: () => _addPicture(camera: false),
                  onRemovePic: (p) =>
                      setState(() => _pics = [..._pics]..remove(p)),
                ),
              ],
            ),
    );
  }
}

class _Hello extends StatelessWidget {
  const _Hello({required this.title});
  final String title;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(8, 24, 8, 24),
    child: Column(
      children: [
        const Text('✨', style: TextStyle(fontSize: 42)),
        const SizedBox(height: 8),
        Text(
          'Stuck in $title?',
          style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 17),
        ),
        const SizedBox(height: 6),
        Text(
          'Ask anything, or snap a photo of the screen. You get a small '
          'hint first, without spoilers.',
          textAlign: TextAlign.center,
          style: TextStyle(color: Theme.of(context).colorScheme.outline),
        ),
      ],
    ),
  );
}

class _Bubble extends StatelessWidget {
  const _Bubble({required this.turn, required this.onTip});
  final HintTurn turn;
  final VoidCallback onTip;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final me = turn.user;
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0.85, end: 1),
      duration: const Duration(milliseconds: 320),
      curve: Curves.easeOutBack,
      builder: (_, s, child) => Transform.scale(
        scale: s,
        alignment: me ? Alignment.centerRight : Alignment.centerLeft,
        child: child,
      ),
      child: Align(
        alignment: me ? Alignment.centerRight : Alignment.centerLeft,
        child: Container(
          constraints: const BoxConstraints(maxWidth: 320),
          margin: const EdgeInsets.only(bottom: 8),
          padding: const EdgeInsets.fromLTRB(12, 10, 12, 8),
          decoration: BoxDecoration(
            gradient: me
                ? const LinearGradient(colors: [_purple, _lilac])
                : null,
            color: me ? null : scheme.surfaceContainerHigh,
            borderRadius: BorderRadius.only(
              topLeft: const Radius.circular(18),
              topRight: const Radius.circular(18),
              bottomLeft: Radius.circular(me ? 18 : 4),
              bottomRight: Radius.circular(me ? 4 : 18),
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              for (final p in turn.images)
                Padding(
                  padding: const EdgeInsets.only(bottom: 6),
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(12),
                    child: Image.file(
                      File(p),
                      height: 140,
                      fit: BoxFit.cover,
                      errorBuilder: (_, _, _) => const SizedBox.shrink(),
                    ),
                  ),
                ),
              if (turn.text.isNotEmpty)
                SelectableText(
                  turn.text,
                  style: TextStyle(color: me ? Colors.white : null),
                ),
              if (!me)
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    TextButton.icon(
                      key: ValueKey('hint-save-tip-${turn.text.hashCode}'),
                      onPressed: onTip,
                      icon: const Icon(Icons.bookmark_add_outlined, size: 16),
                      label: const Text('Save as tip'),
                    ),
                    IconButton(
                      tooltip: 'Copy',
                      iconSize: 16,
                      onPressed: () =>
                          Clipboard.setData(ClipboardData(text: turn.text)),
                      icon: const Icon(Icons.copy_rounded),
                    ),
                  ],
                ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Three dots bouncing while Claude thinks.
class _Thinking extends StatefulWidget {
  const _Thinking();
  @override
  State<_Thinking> createState() => _ThinkingState();
}

class _ThinkingState extends State<_Thinking>
    with SingleTickerProviderStateMixin {
  late final _c = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 900),
  );

  @override
  void initState() {
    super.initState();
    if (!MediaQuery.disableAnimationsOf(context)) _c.repeat();
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Align(
    alignment: Alignment.centerLeft,
    child: Container(
      key: const ValueKey('hint-thinking'),
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.surfaceContainerHigh,
        borderRadius: BorderRadius.circular(18),
      ),
      child: AnimatedBuilder(
        animation: _c,
        builder: (_, _) => Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            for (var i = 0; i < 3; i++)
              Transform.translate(
                offset: Offset(
                  0,
                  -4 *
                      (1 - ((_c.value * 3 - i) % 3 - 0.5).abs() * 2).clamp(
                        0.0,
                        1.0,
                      ),
                ),
                child: Container(
                  width: 8,
                  height: 8,
                  margin: const EdgeInsets.symmetric(horizontal: 2),
                  decoration: const BoxDecoration(
                    color: _lilac,
                    shape: BoxShape.circle,
                  ),
                ),
              ),
          ],
        ),
      ),
    ),
  );
}

class _Composer extends StatelessWidget {
  const _Composer({
    required this.text,
    required this.pics,
    required this.sending,
    required this.spoilers,
    required this.onSpoilers,
    required this.onQuick,
    required this.onSend,
    required this.onCamera,
    required this.onGallery,
    required this.onRemovePic,
  });
  final TextEditingController text;
  final List<String> pics;
  final bool sending;
  final bool spoilers;
  final ValueChanged<bool> onSpoilers;
  final ValueChanged<String> onQuick;
  final VoidCallback onSend;
  final VoidCallback onCamera;
  final VoidCallback onGallery;
  final ValueChanged<String> onRemovePic;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return SafeArea(
      top: false,
      child: Container(
        padding: const EdgeInsets.fromLTRB(8, 6, 8, 8),
        decoration: BoxDecoration(
          color: scheme.surface,
          border: Border(top: BorderSide(color: scheme.outlineVariant)),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            SizedBox(
              height: 36,
              child: ListView(
                scrollDirection: Axis.horizontal,
                children: [
                  FilterChip(
                    key: const ValueKey('hint-spoilers'),
                    label: Text(spoilers ? 'Spoilers OK' : 'No spoilers'),
                    selected: !spoilers,
                    onSelected: (v) => onSpoilers(!v),
                  ),
                  for (final (label, ask) in hintQuick)
                    Padding(
                      padding: const EdgeInsets.only(left: 6),
                      child: ActionChip(
                        key: ValueKey('hint-quick-$label'),
                        label: Text(label),
                        onPressed: sending ? null : () => onQuick(ask),
                      ),
                    ),
                ],
              ),
            ),
            if (pics.isNotEmpty)
              SizedBox(
                height: 64,
                child: ListView(
                  scrollDirection: Axis.horizontal,
                  padding: const EdgeInsets.only(top: 6),
                  children: [
                    for (final p in pics)
                      Padding(
                        padding: const EdgeInsets.only(right: 6),
                        child: Stack(
                          children: [
                            ClipRRect(
                              borderRadius: BorderRadius.circular(10),
                              child: Image.file(
                                File(p),
                                width: 58,
                                height: 58,
                                fit: BoxFit.cover,
                                errorBuilder: (_, _, _) => Container(
                                  width: 58,
                                  height: 58,
                                  color: scheme.surfaceContainerHigh,
                                  child: const Icon(Icons.image_outlined),
                                ),
                              ),
                            ),
                            Positioned(
                              right: 0,
                              top: 0,
                              child: GestureDetector(
                                onTap: () => onRemovePic(p),
                                child: const CircleAvatar(
                                  radius: 9,
                                  backgroundColor: Colors.black54,
                                  child: Icon(
                                    Icons.close_rounded,
                                    size: 12,
                                    color: Colors.white,
                                  ),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                  ],
                ),
              ),
            const SizedBox(height: 6),
            Row(
              children: [
                IconButton(
                  key: const ValueKey('hint-camera'),
                  tooltip: 'Take a photo',
                  onPressed: sending ? null : onCamera,
                  icon: const Icon(Icons.photo_camera_outlined),
                ),
                IconButton(
                  key: const ValueKey('hint-gallery'),
                  tooltip: 'Choose a screenshot',
                  onPressed: sending ? null : onGallery,
                  icon: const Icon(Icons.image_outlined),
                ),
                Expanded(
                  child: TextField(
                    key: const ValueKey('hint-text'),
                    controller: text,
                    minLines: 1,
                    maxLines: 4,
                    textCapitalization: TextCapitalization.sentences,
                    decoration: InputDecoration(
                      suffixIcon: micSuffix(context, text),
                      hintText: 'Where am I stuck…',
                      isDense: true,
                      filled: true,
                      fillColor: scheme.surfaceContainerHigh,
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(20),
                        borderSide: BorderSide.none,
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 6),
                IconButton.filled(
                  key: const ValueKey('hint-send'),
                  style: IconButton.styleFrom(backgroundColor: _purple),
                  onPressed: sending ? null : onSend,
                  icon: const Icon(Icons.arrow_upward_rounded),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

/// No key yet: paste one (it's encrypted on the phone).
class _KeySetup extends StatefulWidget {
  const _KeySetup();
  @override
  State<_KeySetup> createState() => _KeySetupState();
}

class _KeySetupState extends State<_KeySetup> {
  final _c = TextEditingController();
  String? _error;

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return ListView(
      padding: const EdgeInsets.all(20),
      children: [
        const Text('🔑', style: TextStyle(fontSize: 40)),
        const SizedBox(height: 8),
        const Text(
          'Add your Anthropic API key',
          style: TextStyle(fontWeight: FontWeight.w800, fontSize: 18),
        ),
        const SizedBox(height: 8),
        Text(
          'Hints use your own key, so you pay Anthropic a little per '
          'question (a few cents; more with pictures). The key is '
          'encrypted by your phone\'s secure hardware, only ever sent to '
          'Anthropic, and never shown again in full.',
          style: TextStyle(color: scheme.outline),
        ),
        const SizedBox(height: 6),
        TextButton.icon(
          onPressed: () => Links.open(
            Uri.parse('https://platform.claude.com/settings/keys'),
          ),
          icon: const Icon(Icons.open_in_new_rounded, size: 16),
          label: const Text('Get a key in the Claude Console'),
        ),
        const SizedBox(height: 8),
        TextField(
          key: const ValueKey('hint-key-field'),
          controller: _c,
          obscureText: true,
          autocorrect: false,
          enableSuggestions: false,
          decoration: InputDecoration(
            labelText: 'API key (sk-ant-…)',
            errorText: _error,
            border: const OutlineInputBorder(),
          ),
        ),
        const SizedBox(height: 12),
        FilledButton(
          key: const ValueKey('hint-key-save'),
          style: FilledButton.styleFrom(backgroundColor: _purple),
          onPressed: () async {
            final store = StoreScope.read(context);
            final k = _c.text.trim();
            if (!AiKey.looksRight(k)) {
              setState(() => _error = 'Keys start with sk-ant-');
              return;
            }
            final ok = await AiKey.save(store, k);
            _c.clear();
            if (!ok && mounted) {
              setState(() => _error = 'This phone couldn\'t lock the key away');
            }
          },
          child: const Text('Save key'),
        ),
      ],
    );
  }
}

/// ✨ settings: the key (change / remove), and clearing this chat.
Future<void> showHintSettings(
  BuildContext context, {
  required int listId,
  required String gameId,
  required VoidCallback onCleared,
}) => showModalBottomSheet<void>(
  context: context,
  showDragHandle: true,
  builder: (sheet) {
    final store = StoreScope.read(context);
    return SafeArea(
      child: FutureBuilder<String?>(
        future: AiKey.read(store),
        builder: (_, snap) => Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: const Icon(Icons.key_rounded),
              title: const Text('Anthropic key'),
              subtitle: Text(
                !AiKey.has(store)
                    ? 'Not added'
                    : snap.data == null
                    ? 'Saved (locked)'
                    : AiKey.masked(snap.data!),
              ),
              trailing: AiKey.has(store)
                  ? TextButton(
                      key: const ValueKey('hint-key-remove'),
                      onPressed: () async {
                        await AiKey.clear(store);
                        if (sheet.mounted) Navigator.pop(sheet);
                      },
                      child: const Text('Remove'),
                    )
                  : null,
            ),
            ListTile(
              key: const ValueKey('hint-clear'),
              leading: const Icon(Icons.delete_sweep_outlined),
              title: const Text('Clear this chat'),
              subtitle: const Text('Saved tips stay'),
              onTap: () async {
                await HintStore.clear(store, listId, gameId);
                onCleared();
                if (sheet.mounted) Navigator.pop(sheet);
              },
            ),
          ],
        ),
      ),
    );
  },
);

/// Build 359: the key setup on its own (for ✨ Clay).
Future<void> showAiKeySheet(BuildContext context) => showModalBottomSheet<void>(
  context: context,
  isScrollControlled: true,
  showDragHandle: true,
  builder: (s) => SizedBox(
    height: MediaQuery.sizeOf(s).height * 0.7,
    child: const _KeySetup(),
  ),
);
