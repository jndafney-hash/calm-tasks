import 'dart:convert';

import 'package:material_ui/material_ui.dart';

import '../../core/vibe_palette.dart';
import '../../data/task_store.dart';
import '../../platform/ai_key.dart';
import '../../platform/web_json.dart';
import '../store_scope.dart';
import 'vibe_hobby.dart' show VibeStylePicker;
import 'vibe_look.dart';

/// Build 344: asks Claude (the user's own key, ✨ settings) for 3 themes
/// from the typed words. Only the words (and, for "More like this", the
/// picked theme's colors) are sent, only to api.anthropic.com; only
/// colors come back, and they're made readable before showing.
class PaletteMaker {
  static WebJson http = webJson;

  /// The options, or a problem to show.
  static Future<(List<VibePalette>, String?)> make(
    TaskStore s,
    String words, {
    VibePalette? like,
  }) async {
    if (words.trim().isEmpty) {
      return (const <VibePalette>[], 'Type a vibe first.');
    }
    final key = await AiKey.read(s);
    if (key == null || key.isEmpty) {
      return (
        const <VibePalette>[],
        'Add your Anthropic key first (✨ settings).',
      );
    }
    final (status, j) = await http(
      'POST',
      Uri.parse('https://api.anthropic.com/v1/messages'),
      headers: {
        'x-api-key': key,
        'anthropic-version': '2026-10-21',
        'anthropic-beta': 'server-side-fallback-2026-07-01',
      },
      body: jsonEncode(paletteRequest(words, like: like)),
      timeout: const Duration(seconds: 90),
    );
    if (status == 0) {
      return (
        const <VibePalette>[],
        'No connection. Try again when you\'re online.',
      );
    }
    if (status == 401 || status == 403) {
      return (
        const <VibePalette>[],
        'Your Anthropic key didn\'t work (✨ settings).',
      );
    }
    if (status != 200) {
      return (
        const <VibePalette>[],
        'Claude couldn\'t make themes right now ($status).',
      );
    }
    final got = parsePaletteReply(j);
    if (got.isEmpty) {
      return (
        const <VibePalette>[],
        'Claude couldn\'t make themes from that. Try other words.',
      );
    }
    return (got, null);
  }
}

/// Themes you made with ✨ (newest first, up to 6), kept for next time.
String _mineKey(int hobbyId) => 'vibe.palettes.mine.$hobbyId';

List<VibePalette> myPalettes(TaskStore store, int hobbyId) {
  final j = store.prefJson(_mineKey(hobbyId));
  if (j is! List) return const [];
  return [for (final e in j) ?VibePalette.fromJson(e)];
}

Future<void> applyPalette(
  TaskStore store,
  int hobbyId,
  VibePalette? p, {
  bool mine = false,
}) async {
  if (mine && p != null) {
    final list = [
      p,
      for (final o in myPalettes(store, hobbyId))
        if (o.name != p.name) o,
    ].take(6).toList();
    await store.setQuietPref(_mineKey(hobbyId), jsonEncode(list));
  }
  await store.setPref(vibePaletteKey(hobbyId), p == null ? '' : jsonEncode(p));
}

Future<void> showVibeThemes(BuildContext context, int hobbyId) =>
    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      builder: (_) => VibeThemesSheet(hobbyId: hobbyId),
    );

String paletteKeyName(String name) =>
    name.toLowerCase().replaceAll(RegExp(r'[^a-z0-9]+'), '-');

class VibeThemesSheet extends StatefulWidget {
  const VibeThemesSheet({super.key, required this.hobbyId});
  final int hobbyId;

  @override
  State<VibeThemesSheet> createState() => _VibeThemesSheetState();
}

class _VibeThemesSheetState extends State<VibeThemesSheet> {
  final _words = TextEditingController();
  List<VibePalette> _made = const [];
  String? _problem;
  bool _busy = false;

  @override
  void dispose() {
    _words.dispose();
    super.dispose();
  }

  Future<void> _make({VibePalette? like}) async {
    setState(() {
      _busy = true;
      _problem = null;
    });
    final (got, problem) = await PaletteMaker.make(
      StoreScope.read(context),
      _words.text,
      like: like,
    );
    if (!mounted) return;
    setState(() {
      _busy = false;
      _problem = problem;
      if (got.isNotEmpty) _made = got;
    });
  }

  @override
  Widget build(BuildContext context) {
    final store = StoreScope.of(context);
    final id = widget.hobbyId;
    final look = vibeLookOf(store, id);
    final now = vibePaletteOf(store, id);
    final text = Theme.of(context).textTheme;
    final mine = myPalettes(store, id);
    return SafeArea(
      child: SizedBox(
        height: MediaQuery.sizeOf(context).height * 0.85,
        child: ListView(
          key: const ValueKey('vibe-themes-sheet'),
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
          children: [
            Text('🎨 Themes', style: text.titleLarge),
            const SizedBox(height: 2),
            Text(
              'Repaints the Today card, this page and every app page. '
              'The layout keeps its fonts and motion.',
              style: text.bodySmall,
            ),
            const SizedBox(height: 14),
            Text('Layout', style: text.titleSmall),
            const SizedBox(height: 6),
            VibeStylePicker(listId: id, look: look),
            const SizedBox(height: 16),
            Text('Colors', style: text.titleSmall),
            const SizedBox(height: 6),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                _Swatch(
                  key: const ValueKey('vibe-theme-none'),
                  name: 'Layout\'s own',
                  look: VibeLook(look.style),
                  on: now == null,
                  onTap: () => applyPalette(store, id, null),
                ),
                for (final p in [...vibePresets, ...mine])
                  _Swatch(
                    key: ValueKey('vibe-theme-${paletteKeyName(p.name)}'),
                    name: p.name,
                    look: VibeLook(look.style, p),
                    on: now == p,
                    onTap: () => applyPalette(store, id, p),
                  ),
              ],
            ),
            const SizedBox(height: 20),
            Text('Describe a vibe', style: text.titleSmall),
            const SizedBox(height: 6),
            TextField(
              key: const ValueKey('vibe-theme-words'),
              controller: _words,
              textInputAction: TextInputAction.done,
              onSubmitted: (_) => _busy ? null : _make(),
              decoration: const InputDecoration(
                hintText: 'cyberpunk, retro tech, ocean at night…',
                border: OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 8),
            FilledButton.icon(
              key: const ValueKey('vibe-theme-make'),
              onPressed: _busy ? null : () => _make(),
              icon: _busy
                  ? const SizedBox(
                      width: 16,
                      height: 16,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Text('✨'),
              label: Text(_busy ? 'Making 3 options…' : 'Make 3 options'),
            ),
            if (_problem != null)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Text(
                  _problem!,
                  key: const ValueKey('vibe-theme-problem'),
                  style: TextStyle(color: Theme.of(context).colorScheme.error),
                ),
              ),
            for (final (i, p) in _made.indexed)
              Padding(
                padding: const EdgeInsets.only(top: 12),
                child: _Preview(
                  key: ValueKey('vibe-theme-made-$i'),
                  look: VibeLook(look.style, p),
                  palette: p,
                  onApply: () async {
                    await applyPalette(store, id, p, mine: true);
                    if (context.mounted) Navigator.of(context).pop();
                  },
                  onMore: _busy ? null : () => _make(like: p),
                  index: i,
                ),
              ),
          ],
        ),
      ),
    );
  }
}

/// A small theme chip: its gradient, a ring and its name.
class _Swatch extends StatelessWidget {
  const _Swatch({
    super.key,
    required this.name,
    required this.look,
    required this.on,
    required this.onTap,
  });
  final String name;
  final VibeLook look;
  final bool on;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => AnimatedScale(
    scale: on ? 1 : 0.96,
    duration: const Duration(milliseconds: 320),
    curve: Curves.easeOutBack,
    child: InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(14),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 240),
        curve: Curves.easeOutCubic,
        width: 104,
        padding: const EdgeInsets.fromLTRB(10, 10, 10, 9),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(14),
          gradient: LinearGradient(colors: [look.top, look.bottom]),
          border: Border.all(
            color: on ? look.ink : Colors.white.withValues(alpha: 0.1),
            width: on ? 1.5 : 1,
          ),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(children: [_Dot(look.ink), _Dot(look.ink2), _Dot(look.text)]),
            const SizedBox(height: 8),
            Text(
              name,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontFamily: look.headFont,
                fontWeight: FontWeight.w800,
                fontSize: 12,
                color: look.ink,
              ),
            ),
          ],
        ),
      ),
    ),
  );
}

class _Dot extends StatelessWidget {
  const _Dot(this.c);
  final Color c;
  @override
  Widget build(BuildContext context) => Container(
    width: 10,
    height: 10,
    margin: const EdgeInsets.only(right: 4),
    decoration: BoxDecoration(color: c, shape: BoxShape.circle),
  );
}

/// A live preview of a made theme: a mini Vibe card in its colors.
class _Preview extends StatelessWidget {
  const _Preview({
    super.key,
    required this.look,
    required this.palette,
    required this.onApply,
    required this.onMore,
    required this.index,
  });
  final VibeLook look;
  final VibePalette palette;
  final VoidCallback onApply;
  final VoidCallback? onMore;
  final int index;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.all(12),
    decoration: BoxDecoration(
      borderRadius: BorderRadius.circular(16),
      gradient: LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: [look.top, look.bottom],
      ),
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          look.title('Vibe code'),
          style: TextStyle(
            fontFamily: look.headFont,
            fontWeight: FontWeight.w800,
            fontSize: 15,
            color: look.ink,
          ),
        ),
        Text(
          '// ${palette.name}${palette.blurb.isEmpty ? '' : ' · ${palette.blurb}'}',
          style: TextStyle(
            fontFamily: look.statusFont,
            fontSize: 11,
            color: look.sub,
          ),
        ),
        const SizedBox(height: 8),
        Row(
          children: [
            for (final (c, v) in [
              (look.ink, 1.0),
              (look.ink2, 0.6),
              (look.ink, 0.3),
            ])
              Padding(
                padding: const EdgeInsets.only(right: 10),
                child: SizedBox(
                  width: 28,
                  height: 28,
                  child: CircularProgressIndicator(
                    value: v,
                    strokeWidth: 2.5,
                    color: c,
                    backgroundColor: look.sub.withValues(alpha: 0.2),
                  ),
                ),
              ),
            Expanded(
              child: Text(
                'Body text reads like this.',
                style: TextStyle(fontSize: 12.5, color: look.text),
              ),
            ),
          ],
        ),
        const SizedBox(height: 10),
        Row(
          children: [
            Expanded(
              child: FilledButton(
                key: ValueKey('vibe-theme-apply-$index'),
                style: FilledButton.styleFrom(
                  backgroundColor: look.ink,
                  foregroundColor: look.top,
                ),
                onPressed: onApply,
                child: const Text('Apply to Vibe Code'),
              ),
            ),
            const SizedBox(width: 8),
            OutlinedButton(
              key: ValueKey('vibe-theme-more-$index'),
              style: OutlinedButton.styleFrom(
                foregroundColor: look.ink,
                side: BorderSide(color: look.ink.withValues(alpha: 0.5)),
              ),
              onPressed: onMore,
              child: const Text('More like this'),
            ),
          ],
        ),
      ],
    ),
  );
}
