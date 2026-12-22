import 'package:material_ui/material_ui.dart';

import '../../core/tags.dart';
import '../store_scope.dart';
import 'tags_screen.dart';

/// A text field controller that colors #tags as you type.
class TagTextController extends TextEditingController {
  TagTextController({super.text});

  /// Color of a tag; set by the field's owner (StoreScope.tagColor).
  int Function(String tag)? colorOf;

  /// Parts of the text to mark (smart add: dates, times, repeats found).
  List<(int, int)> highlights = const [];

  @override
  TextSpan buildTextSpan({
    required BuildContext context,
    TextStyle? style,
    required bool withComposing,
  }) {
    if (!text.contains('#') && highlights.isEmpty) {
      return super.buildTextSpan(
        context: context,
        style: style,
        withComposing: withComposing,
      );
    }
    final scheme = Theme.of(context).colorScheme;
    final mark = TextStyle(
      color: scheme.primary,
      backgroundColor: scheme.primary.withValues(alpha: 0.12),
    );
    final children = <TextSpan>[];
    var at = 0;
    for (final (piece, tag) in splitTags(text)) {
      final tagStyle = tag == null
          ? null
          : TextStyle(
              color: colorOf == null ? scheme.primary : Color(colorOf!(tag)),
              fontWeight: FontWeight.w600,
            );
      // Cut the piece where highlights start and end.
      final cuts = <int>{0, piece.length};
      for (final (a, b) in highlights) {
        for (final c in [a - at, b - at]) {
          if (c > 0 && c < piece.length) cuts.add(c);
        }
      }
      final sorted = cuts.toList()..sort();
      for (var i = 0; i + 1 < sorted.length; i++) {
        final from = at + sorted[i];
        final marked = highlights.any((h) => from >= h.$1 && from < h.$2);
        children.add(
          TextSpan(
            text: piece.substring(sorted[i], sorted[i + 1]),
            style: marked ? mark.merge(tagStyle) : tagStyle,
          ),
        );
      }
      at += piece.length;
    }
    return TextSpan(style: style, children: children);
  }
}

/// [text] with its #tags colored.
class TagText extends StatelessWidget {
  const TagText(
    this.text, {
    super.key,
    this.style,
    this.maxLines,
    this.overflow,
    this.textAlign,
  });

  final String text;
  final TextStyle? style;
  final int? maxLines;
  final TextOverflow? overflow;
  final TextAlign? textAlign;

  @override
  Widget build(BuildContext context) {
    if (!text.contains('#')) {
      return Text(
        text,
        style: style,
        maxLines: maxLines,
        overflow: overflow,
        textAlign: textAlign,
      );
    }
    final store = StoreScope.of(context);
    return Text.rich(
      TextSpan(
        children: [
          for (final (piece, tag) in splitTags(text))
            TextSpan(
              text: piece,
              style: tag == null
                  ? null
                  : TextStyle(
                      color: Color(store.tagColor(tag)),
                      fontWeight: FontWeight.w600,
                    ),
            ),
        ],
      ),
      style: style,
      maxLines: maxLines,
      overflow: overflow,
      textAlign: textAlign,
    );
  }
}

/// While a #word is being typed in [controller], a row of matching tags;
/// tapping one finishes the word. Hidden otherwise.
class TagSuggestions extends StatefulWidget {
  const TagSuggestions({
    super.key,
    required this.controller,
    this.padding = EdgeInsets.zero,
  });

  final TextEditingController controller;
  final EdgeInsets padding;

  @override
  State<TagSuggestions> createState() => _TagSuggestionsState();
}

class _TagSuggestionsState extends State<TagSuggestions> {
  String? _typing;

  @override
  void initState() {
    super.initState();
    widget.controller.addListener(_changed);
    final c = widget.controller;
    if (c is TagTextController) {
      c.colorOf = StoreScope.read(context).tagColor;
    }
  }

  @override
  void dispose() {
    widget.controller.removeListener(_changed);
    super.dispose();
  }

  void _changed() {
    final c = widget.controller;
    final sel = c.selection;
    final typing = sel.isValid && sel.isCollapsed
        ? tagBeingTyped(c.text, sel.baseOffset)
        : null;
    if (typing != _typing) setState(() => _typing = typing);
  }

  void _pick(String tag) {
    final c = widget.controller;
    final (text, cursor) = completeTag(c.text, c.selection.baseOffset, tag);
    c.value = TextEditingValue(
      text: text,
      selection: TextSelection.collapsed(offset: cursor),
    );
  }

  @override
  Widget build(BuildContext context) {
    final typing = _typing;
    if (typing == null) return const SizedBox.shrink();
    final store = StoreScope.of(context);
    final q = typing.toLowerCase();
    final tags = [
      for (final (t, _) in store.tags)
        if (t.startsWith(q) && t != q) t,
    ].take(12).toList();
    final scheme = Theme.of(context).colorScheme;
    return Padding(
      padding: widget.padding,
      child: SizedBox(
        height: 40,
        child: tags.isEmpty
            ? Align(
                alignment: Alignment.centerLeft,
                child: Text(
                  q.isEmpty
                      ? 'Type a word after # to make a tag'
                      : 'New tag #$q',
                  style: TextStyle(
                    fontSize: 13,
                    color: scheme.onSurfaceVariant,
                  ),
                ),
              )
            : ListView(
                scrollDirection: Axis.horizontal,
                children: [
                  for (final t in tags)
                    Padding(
                      padding: const EdgeInsets.only(right: 6),
                      child: TagChip(tag: t, onTap: () => _pick(t)),
                    ),
                ],
              ),
      ),
    );
  }
}

/// A small "# tag" pill in the tag's color. Tap opens it (or [onTap]).
class TagChip extends StatelessWidget {
  const TagChip({super.key, required this.tag, this.onTap, this.count});

  final String tag;
  final VoidCallback? onTap;
  final int? count;

  @override
  Widget build(BuildContext context) {
    final color = Color(StoreScope.of(context).tagColor(tag));
    final scheme = Theme.of(context).colorScheme;
    return Semantics(
      button: true,
      label: 'Tag $tag${count == null ? '' : ', $count'}',
      child: Material(
        color: color.withValues(alpha: 0.14),
        shape: const StadiumBorder(),
        child: InkWell(
          customBorder: const StadiumBorder(),
          onTap:
              onTap ?? () => Navigator.of(context).push(TagScreen.route(tag)),
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 36),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    '#',
                    style: TextStyle(
                      color: color,
                      fontWeight: FontWeight.w800,
                      fontSize: 14,
                    ),
                  ),
                  const SizedBox(width: 2),
                  Text(
                    tag,
                    style: TextStyle(
                      color: scheme.onSurface,
                      fontWeight: FontWeight.w600,
                      fontSize: 13,
                    ),
                  ),
                  if (count != null) ...[
                    const SizedBox(width: 6),
                    Text(
                      '$count',
                      style: TextStyle(
                        color: scheme.onSurfaceVariant,
                        fontSize: 12,
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
