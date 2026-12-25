import 'package:material_ui/material_ui.dart';

import '../../core/bug_shortcuts.dart';
import '../../core/testrun.dart';
import '../../data/task_store.dart';
import '../../data/test_run.dart';
import '../../data/vibe_sync.dart';
import '../app_nav.dart';
import '../settings/test_run_screen.dart';
import '../store_scope.dart';
import '../widgets/keep_place.dart' show Draft;
import 'markup_board.dart';

export 'markup_board.dart' show colorName;

/// Build 320: the bug button opens this page: mark up the screenshot
/// (each pen color has a meaning), write a note with #shortcuts, Send.
/// Every report is saved under Bug reports; Send also copies it for
/// Claude and opens the chat, as before.

const _shortcutsPref = 'bug.shortcuts';

List<BugShortcut> bugShortcuts(TaskStore s) =>
    decodeShortcuts(s.pref(_shortcutsPref));

Future<void> saveBugShortcuts(TaskStore s, List<BugShortcut> l) =>
    s.setPref(_shortcutsPref, encodeShortcuts(l));

class BugReportPage extends StatefulWidget {
  const BugReportPage({
    super.key,
    required this.files,
    this.projectId,
    this.screen,
    this.asFeature,
    this.asHint,
  });
  final List<String> files;
  final int? projectId;
  final String? screen;
  final VoidCallback? asFeature;

  /// Build 332: a shared screenshot can go to a game's hint chat.
  final VoidCallback? asHint;

  @override
  State<BugReportPage> createState() => _BugReportPageState();
}

class _BugReportPageState extends State<BugReportPage> {
  // Build 334: clean and light (the dark arcade look is gone).
  static const bg = Color(0xFFF7F8FC);
  static const panel = Colors.white;
  static const sub = Color(0xFF5F6577);
  static const hot = Color(0xFF2F6BFF);
  static const text = Color(0xFF1D2433);
  static const line = Color(0xFFDFE3EC);

  final _mk = MarkupController();
  final _note = TextEditingController();
  late int? _project = widget.projectId;
  var _busy = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    // No picture: the note still works.
    if (await _mk.load(widget.files.first) && mounted) setState(() {});
  }

  /// Build 330: the note survives backing out (asks to pick it up again).
  late final _draft = Draft.of(context, 'bug.page', _note);

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _draft;
  }

  @override
  void dispose() {
    _mk.dispose();
    _draft.dispose();
    _note.dispose();
    super.dispose();
  }

  TaskStore get _store => StoreScope.read(context);

  TestRun _run() => _project == null
      ? TestRun.of(_store)
      : TestRun.forProject(_store, _project!);

  List<(int?, String)> _apps() {
    final sync = VibeSync.of(_store);
    return [
      (null, 'Calm Tasks'),
      for (final e in sync.links.entries)
        if (e.key != ownRepo)
          if (_store.index.list(e.value) case final l? when !l.archived)
            (l.id, l.name),
    ];
  }

  /// The picture with your marks (and their numbers), as a new file.
  Future<List<String>> _pictures() async {
    final path = await _mk.save('testrun_files', 'marked.png');
    if (path == null) return widget.files;
    return [path, ...widget.files.skip(1)];
  }

  Future<void> _finish({required bool send}) async {
    if (_busy) return;
    setState(() => _busy = true);
    final run = _run();
    final files = await _pictures();
    final note = _note.text.trim();
    final screen = widget.screen?.trim() ?? '';
    final full = bugReportText(
      note: note,
      marks: _mk.groups(markMeanings(_store)),
      shortcuts: bugShortcuts(_store),
    );
    final key = await run.addIdea(
      note.isEmpty ? (screen.isEmpty ? 'Bug report' : 'Bug on $screen') : note,
      bug: true,
      page: screen.isEmpty ? null : screen,
      brief: IdeaBrief(
        files: files,
        now: full,
        areas: [if (screen.isNotEmpty) screen],
      ),
    );
    _draft.sent();
    if (!mounted) return;
    final nav = Navigator.of(context);
    final messenger = ScaffoldMessenger.maybeOf(context);
    final store = _store;
    nav.pop();
    final idea = key == null ? null : run.ideaByKey(key);
    if (send && idea != null) {
      final ctx = appNavigator.currentContext ?? nav.context;
      if (ctx.mounted) await sendIdeas(ctx, run, [idea]);
      return;
    }
    messenger?.showSnackBar(
      SnackBar(
        content: Text('Saved in ${run.appName} › Test Run › Bug reports'),
        action: SnackBarAction(
          label: 'View',
          onPressed: () async {
            await TestRun.setActive(store, run.projectId);
            await run.setKind('bugs');
            appNavigator.currentState?.push(TestRunScreen.route(tab: 1));
          },
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final run = _run();
    final apps = _apps();
    final app = apps
        .firstWhere((a) => a.$1 == _project, orElse: () => apps.first)
        .$2;
    final h = MediaQuery.sizeOf(context).height;
    return Scaffold(
      key: const ValueKey('bug-page'),
      backgroundColor: bg,
      appBar: AppBar(
        backgroundColor: bg,
        surfaceTintColor: Colors.transparent,
        foregroundColor: text,
        title: const Text(
          'Report a bug',
          style: TextStyle(fontWeight: FontWeight.w800),
        ),
        actions: [
          Padding(
            padding: const EdgeInsets.only(right: 12),
            child: DecoratedBox(
              decoration: BoxDecoration(
                color: hot,
                borderRadius: BorderRadius.circular(99),
              ),
              child: TextButton(
                key: const ValueKey('bug-send'),
                onPressed: _busy ? null : () => _finish(send: true),
                style: TextButton.styleFrom(foregroundColor: Colors.white),
                child: const Text(
                  'Send ›',
                  style: TextStyle(fontWeight: FontWeight.w800, fontSize: 15),
                ),
              ),
            ),
          ),
        ],
      ),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
          children: [
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                PopupMenuButton<int>(
                  key: const ValueKey('bug-app'),
                  tooltip: 'Which app',
                  onSelected: (i) => setState(() => _project = apps[i].$1),
                  itemBuilder: (_) => [
                    for (final (i, a) in apps.indexed)
                      PopupMenuItem(value: i, child: Text(a.$2)),
                  ],
                  child: _chip(Text('$app ▾')),
                ),
                if (run.currentBuild > 0)
                  _chip(Text('Build ${run.currentBuild}')),
                if ((widget.screen ?? '').isNotEmpty)
                  _chip(Text(widget.screen!)),
                if (widget.files.length > 1)
                  _chip(Text('+${widget.files.length - 1} more pictures')),
              ],
            ),
            const SizedBox(height: 10),
            MarkupBoard(controller: _mk, maxHeight: h * 0.46),
            _label('NOTE'),
            TextField(
              key: const ValueKey('bug-note'),
              controller: _note,
              minLines: 3,
              maxLines: 8,
              textCapitalization: TextCapitalization.sentences,
              style: const TextStyle(color: text, height: 1.4),
              onChanged: (_) => setState(() {}),
              decoration: InputDecoration(
                hintText: 'What\'s wrong? Add a #shortcut if it fits.',
                hintStyle: const TextStyle(color: sub),
                filled: true,
                fillColor: panel,
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(14),
                  borderSide: const BorderSide(color: line),
                ),
                enabledBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(14),
                  borderSide: const BorderSide(color: line),
                ),
                focusedBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(14),
                  borderSide: const BorderSide(color: hot, width: 1.5),
                ),
              ),
            ),
            const SizedBox(height: 10),
            ShortcutChips(note: _note, onChanged: () => setState(() {})),
            const SizedBox(height: 16),
            Row(
              children: [
                TextButton(
                  key: const ValueKey('bug-save'),
                  onPressed: _busy ? null : () => _finish(send: false),
                  child: const Text(
                    'Save without sending',
                    style: TextStyle(color: sub),
                  ),
                ),
                const Spacer(),
                if (widget.asFeature != null)
                  TextButton(
                    key: const ValueKey('bug-as-feature'),
                    onPressed: () {
                      Navigator.pop(context);
                      widget.asFeature!();
                    },
                    child: const Text(
                      'It\'s a feature idea',
                      style: TextStyle(color: sub),
                    ),
                  ),
              ],
            ),
            if (widget.asHint != null)
              Align(
                alignment: Alignment.centerRight,
                child: TextButton(
                  key: const ValueKey('bug-as-hint'),
                  onPressed: () {
                    Navigator.pop(context);
                    widget.asHint!();
                  },
                  child: const Text(
                    '✨ Ask for a game hint instead',
                    style: TextStyle(color: hot),
                  ),
                ),
              ),
            const Text(
              'Saved in Bug reports · Send copies it and opens the chat',
              textAlign: TextAlign.center,
              style: TextStyle(color: sub, fontSize: 12),
            ),
          ],
        ),
      ),
    );
  }

  Widget _chip(Widget child) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
    decoration: BoxDecoration(
      color: panel,
      borderRadius: BorderRadius.circular(99),
      border: Border.all(color: line),
    ),
    child: DefaultTextStyle.merge(
      style: const TextStyle(
        color: text,
        fontWeight: FontWeight.w700,
        fontSize: 12.5,
      ),
      child: child,
    ),
  );

  Widget _label(String t) => Padding(
    padding: const EdgeInsets.fromLTRB(2, 16, 0, 6),
    child: Text(
      t,
      style: const TextStyle(
        color: sub,
        fontSize: 12,
        letterSpacing: 0.7,
        fontWeight: FontWeight.w700,
      ),
    ),
  );
}

/// Build 323: your # shortcuts as chips under a note (bug report and
/// render pages). Tapping one types it; ＋ shortcut edits the list.
class ShortcutChips extends StatelessWidget {
  const ShortcutChips({
    super.key,
    required this.note,
    required this.onChanged,
    this.palette = MarkupPalette.bug,
    this.on = const Color(0xFF2F6BFF),
    this.ink = const Color(0xFF2F6BFF),
  });
  final TextEditingController note;
  final VoidCallback onChanged;
  final MarkupPalette palette;

  /// A used tag's fill, and the tags' text color.
  final Color on;
  final Color ink;

  void _insert(String tag) {
    final t = note.text;
    final add = '${t.isEmpty || t.endsWith(' ') ? '' : ' '}#$tag ';
    note.text = t + add;
    note.selection = TextSelection.collapsed(offset: note.text.length);
    onChanged();
  }

  @override
  Widget build(BuildContext context) {
    final p = palette;
    final shortcuts = bugShortcuts(StoreScope.of(context));
    return Wrap(
      spacing: 7,
      runSpacing: 7,
      children: [
        for (final s in shortcuts)
          Builder(
            builder: (context) {
              final used = usedShortcuts(note.text, [s]).isNotEmpty;
              return Tooltip(
                message: s.means,
                child: ActionChip(
                  key: ValueKey('bug-tag-${s.tag}'),
                  label: Text('#${s.tag}'),
                  labelStyle: TextStyle(
                    color: used ? p.onHot : ink,
                    fontFamily: p.font,
                    fontWeight: FontWeight.w700,
                  ),
                  // Build 334: `color` wins over the app's chip theme
                  // (it made these pale and hard to read).
                  color: WidgetStatePropertyAll(used ? on : p.chip),
                  side: p.outline == null
                      ? BorderSide.none
                      : BorderSide(color: used ? on : p.outline!),
                  shadowColor: used && p.glow && p.outline != null ? on : null,
                  elevation: used && p.glow && p.outline != null ? 3 : 0,
                  shape: const StadiumBorder(),
                  onPressed: used ? null : () => _insert(s.tag),
                ),
              );
            },
          ),
        ActionChip(
          key: const ValueKey('bug-shortcuts-edit'),
          label: const Text('＋ shortcut'),
          labelStyle: TextStyle(color: p.sub, fontFamily: p.font),
          color: const WidgetStatePropertyAll(Colors.transparent),
          side: BorderSide(color: p.outline ?? const Color(0xFF6D67A8)),
          shape: const StadiumBorder(),
          onPressed: () async {
            await openBugShortcuts(context);
            onChanged();
          },
        ),
      ],
    );
  }
}

/// Your # shortcuts: add, change, remove.
Future<void> openBugShortcuts(BuildContext context) => Navigator.of(context)
    .push(MaterialPageRoute<void>(builder: (_) => const BugShortcutsPage()));

class BugShortcutsPage extends StatefulWidget {
  const BugShortcutsPage({super.key});

  @override
  State<BugShortcutsPage> createState() => _BugShortcutsPageState();
}

class _BugShortcutsPageState extends State<BugShortcutsPage> {
  Future<void> _edit([BugShortcut? s]) async {
    final store = StoreScope.read(context);
    final tag = TextEditingController(text: s?.tag ?? '');
    final means = TextEditingController(text: s?.means ?? '');
    final ok = await showDialog<bool>(
      context: context,
      builder: (d) => AlertDialog(
        title: Text(s == null ? 'New shortcut' : 'Change #${s.tag}'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              key: const ValueKey('shortcut-tag'),
              controller: tag,
              decoration: const InputDecoration(
                labelText: 'Shortcut',
                prefixText: '#',
              ),
            ),
            TextField(
              key: const ValueKey('shortcut-means'),
              controller: means,
              minLines: 1,
              maxLines: 3,
              decoration: const InputDecoration(labelText: 'What it means'),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(d, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            key: const ValueKey('shortcut-save'),
            onPressed: () => Navigator.pop(d, true),
            child: const Text('Save'),
          ),
        ],
      ),
    );
    final t = cleanTag(tag.text), m = means.text.trim();
    tag.dispose();
    means.dispose();
    if (ok != true || t.isEmpty || m.isEmpty) return;
    final all = bugShortcuts(store)
      ..removeWhere((x) => x.tag == t || x.tag == s?.tag);
    final at = s == null
        ? -1
        : bugShortcuts(store).indexWhere((x) => x.tag == s.tag);
    all.insert(at < 0 || at > all.length ? all.length : at, BugShortcut(t, m));
    await saveBugShortcuts(store, all);
    if (mounted) setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final store = StoreScope.of(context);
    final all = bugShortcuts(store);
    return Scaffold(
      key: const ValueKey('bug-shortcuts'),
      appBar: AppBar(title: const Text('# Shortcuts')),
      floatingActionButton: FloatingActionButton.extended(
        key: const ValueKey('shortcut-add'),
        onPressed: _edit,
        icon: const Icon(Icons.add_rounded),
        label: const Text('Add a shortcut'),
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(12, 8, 12, 96),
        children: [
          const Padding(
            padding: EdgeInsets.fromLTRB(6, 0, 6, 10),
            child: Text(
              'Use these in bug report notes. Send spells out what each one '
              'means, so Claude always knows.',
            ),
          ),
          for (final s in all)
            Card(
              child: ListTile(
                key: ValueKey('shortcut-${s.tag}'),
                title: Text(
                  '#${s.tag}',
                  style: const TextStyle(fontWeight: FontWeight.w800),
                ),
                subtitle: Text(s.means),
                onTap: () => _edit(s),
                trailing: IconButton(
                  tooltip: 'Remove',
                  icon: const Icon(Icons.close_rounded),
                  onPressed: () async {
                    await saveBugShortcuts(store, [
                      for (final x in all)
                        if (x.tag != s.tag) x,
                    ]);
                    if (mounted) setState(() {});
                  },
                ),
              ),
            ),
        ],
      ),
    );
  }
}
