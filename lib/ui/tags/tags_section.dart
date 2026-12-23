import 'package:material_ui/material_ui.dart';

import '../../core/tags.dart';
import '../store_scope.dart';
import 'tags_screen.dart';

/// The Tags section of an entry (task, appointment, note, habit…): one
/// line of pills (this entry's tags first, then the most used), and a
/// "⋯ +n" pill that opens the rest, with search. Tapping a pill adds or
/// removes "#tag" in [controller]'s text; typing # still works there.
class TagsSection extends StatefulWidget {
  const TagsSection({
    super.key,
    required this.controller,
    this.onChanged,
    this.padding = EdgeInsets.zero,
    this.title = true,
    this.others = const [],
    this.fixed = const [],
  });

  /// Tags the entry has elsewhere (e.g. a note's body) that a pill can't
  /// take out: shown on; tapping one opens its page.
  final List<String> fixed;

  /// Other fields of the same entry (e.g. the title): their tags show as
  /// on too, and turning one off takes it out of them as well.
  final List<TextEditingController> others;

  /// The text the tags live in (usually the note).
  final TextEditingController controller;

  /// After a pill changed the text (save it).
  final VoidCallback? onChanged;
  final EdgeInsets padding;

  /// Show the small "Tags" heading.
  final bool title;

  @override
  State<TagsSection> createState() => _TagsSectionState();
}

const _pillText = TextStyle(fontSize: 13, fontWeight: FontWeight.w600);

class _TagsSectionState extends State<TagsSection> {
  @override
  void initState() {
    super.initState();
    widget.controller.addListener(_changed);
    for (final o in widget.others) {
      o.addListener(_changed);
    }
  }

  @override
  void didUpdateWidget(TagsSection old) {
    super.didUpdateWidget(old);
    if (old.controller != widget.controller) {
      old.controller.removeListener(_changed);
      widget.controller.addListener(_changed);
    }
  }

  @override
  void dispose() {
    widget.controller.removeListener(_changed);
    for (final o in widget.others) {
      o.removeListener(_changed);
    }
    super.dispose();
  }

  List<String> _onNow() => {
    for (final c in [widget.controller, ...widget.others]) ...tagsIn(c.text),
    ...widget.fixed,
  }.toList();

  List<String> _on = const [];

  void _changed() {
    final on = _onNow();
    if (on.join(',') != _on.join(',')) setState(() => _on = on);
  }

  void _toggle(String tag) {
    void set(TextEditingController c, String text) {
      if (text == c.text) return;
      c.value = TextEditingValue(
        text: text,
        selection: TextSelection.collapsed(offset: text.length),
      );
    }

    final inText = [
      for (final c in [widget.controller, ...widget.others]) ...tagsIn(c.text),
    ];
    if (widget.fixed.contains(tag) && !inText.contains(tag)) {
      Navigator.of(context).push(TagScreen.route(tag));
      return;
    }
    if (inText.contains(tag)) {
      for (final c in [widget.controller, ...widget.others]) {
        set(c, removeTag(c.text, tag));
      }
    } else {
      set(widget.controller, addTag(widget.controller.text, tag));
    }
    widget.onChanged?.call();
  }

  @override
  Widget build(BuildContext context) {
    final store = StoreScope.of(context);
    final scheme = Theme.of(context).colorScheme;
    _on = _onNow();
    // This entry's tags first, then the most used.
    final ranked = [for (final (t, _) in store.tags) t];
    final all = [
      ..._on,
      for (final t in ranked)
        if (!_on.contains(t)) t,
    ];
    return Padding(
      padding: widget.padding,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          if (widget.title)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Row(
                children: [
                  Icon(Icons.tag_rounded, size: 18, color: scheme.primary),
                  const SizedBox(width: 6),
                  Text('Tags', style: Theme.of(context).textTheme.titleMedium),
                ],
              ),
            ),
          LayoutBuilder(
            builder: (context, box) {
              final scale = MediaQuery.textScalerOf(context);
              final style = DefaultTextStyle.of(context).style.merge(_pillText);
              double width(String label) {
                final p = TextPainter(
                  text: TextSpan(text: label, style: style),
                  textDirection: TextDirection.ltr,
                  textScaler: scale,
                  maxLines: 1,
                )..layout();
                return p.width + 26 + 6; // padding + border + gap
              }

              // As many as fit on two lines, room kept for the ⋯ pill.
              final room = box.maxWidth;
              const lines = 2;
              final shown = <String>[];
              var line = 1;
              var used = 0.0;
              for (final (i, t) in all.indexed) {
                final w = width('#$t');
                final left = all.length - i - 1;
                final more = left > 0 ? width('+$left') + 20 : 0.0;
                if (used + w > room && line < lines) {
                  line++;
                  used = 0;
                }
                if (used + w + (line == lines ? more : 0) > room) break;
                shown.add(t);
                used += w;
              }
              final hidden = all.length - shown.length;
              return Wrap(
                spacing: 6,
                runSpacing: 6,
                children: [
                  for (final t in shown)
                    _TagPill(
                      tag: t,
                      on: _on.contains(t),
                      onTap: () => _toggle(t),
                    ),
                  if (hidden > 0 || all.isEmpty)
                    _MorePill(
                      label: all.isEmpty ? 'Add a tag' : '+$hidden',
                      dots: all.isNotEmpty,
                      onTap: () => _openAll(context),
                    ),
                ],
              );
            },
          ),
        ],
      ),
    );
  }

  Future<void> _openAll(BuildContext context) => showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (_) => _AllTags(on: _onNow, onToggle: _toggle),
  );
}

class _TagPill extends StatelessWidget {
  const _TagPill({required this.tag, required this.on, required this.onTap});
  final String tag;
  final bool on;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final color = Color(StoreScope.of(context).tagColor(tag));
    final scheme = Theme.of(context).colorScheme;
    return Semantics(
      button: true,
      selected: on,
      label: 'Tag $tag',
      child: Material(
        color: on ? color : color.withValues(alpha: 0.12),
        shape: StadiumBorder(
          side: BorderSide(color: color.withValues(alpha: on ? 1 : 0.35)),
        ),
        child: InkWell(
          customBorder: const StadiumBorder(),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            child: Text(
              '#$tag',
              style: _pillText.copyWith(
                color: on ? Colors.white : scheme.onSurface,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// The pill-shaped "⋯" (hot dog) that opens every tag.
class _MorePill extends StatelessWidget {
  const _MorePill({
    required this.label,
    required this.onTap,
    this.dots = false,
  });
  final String label;

  /// Starts with a ⋯ (the "hot dog"), for the rest of the tags.
  final bool dots;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Tooltip(
      message: 'All tags',
      child: Material(
        color: scheme.surfaceContainerHigh,
        shape: const StadiumBorder(),
        child: InkWell(
          customBorder: const StadiumBorder(),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  dots ? Icons.more_horiz_rounded : Icons.add_rounded,
                  size: 18,
                  color: scheme.onSurfaceVariant,
                ),
                const SizedBox(width: 4),
                Text(
                  label,
                  style: _pillText.copyWith(color: scheme.onSurfaceVariant),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Every tag, with search; tap to add or remove; type a new one.
class _AllTags extends StatefulWidget {
  const _AllTags({required this.on, required this.onToggle});
  final List<String> Function() on;
  final ValueChanged<String> onToggle;

  @override
  State<_AllTags> createState() => _AllTagsState();
}

class _AllTagsState extends State<_AllTags> {
  final _search = TextEditingController();
  String _q = '';

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final store = StoreScope.of(context);
    final scheme = Theme.of(context).colorScheme;
    final on = widget.on();
    final q = _q.toLowerCase().replaceAll('#', '').trim();
    final ranked = [
      for (final (t, n) in store.tags)
        if (q.isEmpty || t.contains(q)) (t, n),
    ];
    final canMake =
        q.isNotEmpty &&
        tagsIn('#$q').isNotEmpty &&
        !store.tags.any((e) => e.$1 == tagsIn('#$q').first);
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxHeight: MediaQuery.sizeOf(context).height * 0.75,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 0, 20, 12),
              child: TextField(
                controller: _search,
                onChanged: (v) => setState(() => _q = v),
                textInputAction: TextInputAction.done,
                onSubmitted: (_) {
                  if (canMake) {
                    widget.onToggle(tagsIn('#$q').first);
                    setState(() {
                      _search.clear();
                      _q = '';
                    });
                  }
                },
                decoration: const InputDecoration(
                  hintText: 'Search or make a tag',
                  prefixIcon: Icon(Icons.search_rounded),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.all(Radius.circular(28)),
                  ),
                  isDense: true,
                ),
              ),
            ),
            Flexible(
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
                child: Wrap(
                  spacing: 6,
                  runSpacing: 8,
                  children: [
                    if (canMake)
                      _MorePill(
                        label: 'New tag #${tagsIn('#$q').first}',
                        onTap: () {
                          widget.onToggle(tagsIn('#$q').first);
                          setState(() {
                            _search.clear();
                            _q = '';
                          });
                        },
                      ),
                    for (final (t, _) in ranked)
                      _TagPill(
                        tag: t,
                        on: on.contains(t),
                        onTap: () => setState(() => widget.onToggle(t)),
                      ),
                    if (ranked.isEmpty && !canMake)
                      Padding(
                        padding: const EdgeInsets.all(12),
                        child: Text(
                          q.isEmpty
                              ? 'No tags yet. Type one above.'
                              : 'No tag matches “$q”.',
                          style: TextStyle(color: scheme.onSurfaceVariant),
                        ),
                      ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
