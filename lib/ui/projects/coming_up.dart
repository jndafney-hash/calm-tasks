import 'package:material_ui/material_ui.dart';

import '../../core/vibe.dart';
import '../../data/vibe_sync.dart';
import '../store_scope.dart';

/// "Coming up": the next builds and what's in each (Claude's plan from
/// `.calm/status.json` `coming`), folded, searchable. The same box on the
/// project card, the project page and Test Run (build 225).
class ComingUp extends StatefulWidget {
  const ComingUp({super.key, required this.listId});
  final int listId;

  @override
  State<ComingUp> createState() => _ComingUpState();
}

(String, Color, Color) stageLook(String stage) => switch (stage) {
  'building' => ('Building', const Color(0xFFE3EFDC), const Color(0xFF4A7A3D)),
  'queued' => ('Queued', const Color(0xFFEEF0F2), const Color(0xFF66707A)),
  'testing' => ('Testing', const Color(0xFFFDF0D5), const Color(0xFF9A6A12)),
  _ => ('Planned', const Color(0xFFEFE9FB), const Color(0xFF6A4BB5)),
};

class _ComingUpState extends State<ComingUp> {
  bool _open = false;
  String _q = '';
  final _shown = <int>{};
  final _hidden = <int>{};

  @override
  Widget build(BuildContext context) {
    final store = StoreScope.of(context);
    final snap = VibeSync.of(store).snapshotOf(widget.listId);
    if (snap == null) return const SizedBox.shrink();
    final all = comingBuilds(snap);
    if (all.isEmpty) return const SizedBox.shrink();
    final scheme = Theme.of(context).colorScheme;
    final q = _q.trim().toLowerCase();
    final builds = [
      for (final b in all)
        if (q.isEmpty) b else if (_matches(b, q).isNotEmpty) b,
    ];
    final id = widget.listId;
    return Container(
      key: ValueKey('coming-$id'),
      margin: const EdgeInsets.only(top: 8, bottom: 4),
      decoration: BoxDecoration(
        color: scheme.surface,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: scheme.outlineVariant.withValues(alpha: 0.6)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          InkWell(
            key: ValueKey('coming-toggle-$id'),
            borderRadius: BorderRadius.circular(18),
            onTap: () => setState(() => _open = !_open),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(12, 10, 8, 10),
              child: Row(
                children: [
                  const Icon(Icons.event_note_rounded, size: 18),
                  const SizedBox(width: 8),
                  const Expanded(
                    child: Text(
                      'Coming up',
                      style: TextStyle(
                        fontWeight: FontWeight.w800,
                        fontSize: 14.5,
                      ),
                    ),
                  ),
                  Text(
                    q.isNotEmpty && _open
                        ? '${builds.length} '
                              '${builds.length == 1 ? 'match' : 'matches'}'
                        : '${all.length} '
                              '${all.length == 1 ? 'build' : 'builds'}',
                    style: TextStyle(
                      color: scheme.primary,
                      fontWeight: FontWeight.w600,
                      fontSize: 12.5,
                    ),
                  ),
                  AnimatedRotation(
                    turns: _open ? 0.5 : 0,
                    duration: const Duration(milliseconds: 220),
                    child: Icon(
                      Icons.keyboard_arrow_down_rounded,
                      color: scheme.primary,
                    ),
                  ),
                ],
              ),
            ),
          ),
          AnimatedSize(
            duration: const Duration(milliseconds: 240),
            curve: Curves.easeOutCubic,
            alignment: Alignment.topCenter,
            child: !_open
                ? const SizedBox(width: double.infinity)
                : Padding(
                    padding: const EdgeInsets.fromLTRB(12, 0, 12, 8),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        TextField(
                          key: ValueKey('coming-search-$id'),
                          onChanged: (v) => setState(() => _q = v),
                          decoration: InputDecoration(
                            isDense: true,
                            hintText: 'Search coming features',
                            prefixIcon: const Icon(
                              Icons.search_rounded,
                              size: 20,
                            ),
                            border: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(12),
                            ),
                          ),
                        ),
                        const SizedBox(height: 4),
                        if (builds.isEmpty)
                          Padding(
                            padding: const EdgeInsets.all(10),
                            child: Text(
                              'Nothing coming matches "$_q".',
                              style: TextStyle(color: scheme.onSurfaceVariant),
                            ),
                          ),
                        for (final b in builds) _build(context, b, q),
                      ],
                    ),
                  ),
          ),
        ],
      ),
    );
  }

  List<String> _matches(ComingBuild b, String q) => [
    for (final i in b.items)
      if (i.toLowerCase().contains(q) || 'build ${b.build}'.contains(q)) i,
  ];

  Widget _build(BuildContext context, ComingBuild b, String q) {
    final scheme = Theme.of(context).colorScheme;
    final (label, bg, fg) = stageLook(b.stage);
    // Searching opens what matches; otherwise the one building is open.
    final open = q.isNotEmpty
        ? !_hidden.contains(b.build)
        : _shown.contains(b.build) ||
              (b.stage == 'building' && !_hidden.contains(b.build));
    final items = q.isEmpty ? b.items : _matches(b, q);
    return Container(
      key: ValueKey('coming-build-${b.build}'),
      decoration: BoxDecoration(
        border: Border(
          top: BorderSide(color: scheme.outlineVariant.withValues(alpha: 0.4)),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          InkWell(
            onTap: () => setState(() {
              if (open) {
                _shown.remove(b.build);
                _hidden.add(b.build);
              } else {
                _hidden.remove(b.build);
                _shown.add(b.build);
              }
            }),
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 9),
              child: Row(
                children: [
                  Icon(
                    open
                        ? Icons.arrow_drop_down_rounded
                        : Icons.arrow_right_rounded,
                    color: scheme.onSurfaceVariant,
                  ),
                  Text(
                    'Build ${b.build}',
                    style: const TextStyle(
                      fontWeight: FontWeight.w800,
                      fontSize: 14,
                    ),
                  ),
                  const SizedBox(width: 8),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 2,
                    ),
                    decoration: BoxDecoration(
                      color: bg,
                      borderRadius: BorderRadius.circular(99),
                    ),
                    child: Text(
                      label,
                      style: TextStyle(
                        color: fg,
                        fontWeight: FontWeight.w700,
                        fontSize: 11.5,
                      ),
                    ),
                  ),
                  const Spacer(),
                  if (b.eta.isNotEmpty)
                    Text(
                      b.eta,
                      style: TextStyle(
                        color: scheme.onSurfaceVariant,
                        fontWeight: FontWeight.w600,
                        fontSize: 12.5,
                      ),
                    ),
                ],
              ),
            ),
          ),
          if (open)
            Padding(
              padding: const EdgeInsets.fromLTRB(28, 0, 4, 8),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  for (final i in items)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 3),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text('•  '),
                          Expanded(child: _marked(context, i, q)),
                        ],
                      ),
                    ),
                ],
              ),
            ),
        ],
      ),
    );
  }

  /// The item with the search words highlighted.
  Widget _marked(BuildContext context, String s, String q) {
    final base = TextStyle(
      fontSize: 13.5,
      height: 1.35,
      color: Theme.of(context).colorScheme.onSurface,
    );
    if (q.isEmpty) return Text(s, style: base);
    final spans = <TextSpan>[];
    final low = s.toLowerCase();
    var at = 0;
    while (true) {
      final i = low.indexOf(q, at);
      if (i < 0) break;
      if (i > at) spans.add(TextSpan(text: s.substring(at, i)));
      spans.add(
        TextSpan(
          text: s.substring(i, i + q.length),
          style: const TextStyle(backgroundColor: Color(0xFFFFF1B8)),
        ),
      );
      at = i + q.length;
    }
    spans.add(TextSpan(text: s.substring(at)));
    return Text.rich(TextSpan(style: base, children: spans));
  }
}
