import 'package:material_ui/material_ui.dart';

import '../../core/tags.dart';
import '../store_scope.dart';
import 'tags_screen.dart';

/// A text field controller that colours #tags as you type.
class TagTextController extends TextEditingController {
  TagTextController({super.text});

  /// Colour of a tag; set by the field's owner (StoreScope.tagColor).
  int Function(String tag)? colorOf;

  @override
  TextSpan buildTextSpan({
    required BuildContext context,
    TextStyle? style,
    required bool withComposing,
  }) {
    if (!text.contains('#')) {
      return super.buildTextSpan(
        context: context,
        style: style,
        withComposing: withComposing,
      );
    }
    final primary = Theme.of(context).colorScheme.primary;
    return TextSpan(
      style: style,
      children: [
        for (final (piece, tag) in splitTags(text))
          TextSpan(
            text: piece,
            style: tag == null
                ? null
                : TextStyle(
                    color: colorOf == null ? primary : Color(colorOf!(tag)),
                    fontWeight: FontWeight.w600,
                  ),
          ),
      ],
    );
  }
}

/// [text] with its #tags coloured.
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

/// A small "# tag" pill in the tag's colour. Tap opens it (or [onTap]).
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
