/// #hashtags: typed anywhere (task titles and notes, habit names, log
/// notes, project notes), a word after # becomes a tag. Nothing is stored
/// apart from the text itself; tags are read from it. Case doesn't matter
/// (#Gym = #gym); at least one letter ("#1" and "Order #123" aren't tags).
library;

final _tag = RegExp(
  r'(?<![\p{L}\p{N}_#&/])#([\p{L}\p{N}][\p{L}\p{N}_-]{0,39})',
  unicode: true,
);
final _letter = RegExp(r'\p{L}', unicode: true);

/// The tag of a match, normalised, or null if it isn't one.
String? _tagOf(String word) {
  final w = word.replaceAll(RegExp(r'[-_]+$'), '');
  if (w.isEmpty || !_letter.hasMatch(w)) return null;
  return w.toLowerCase();
}

/// Tags in [text], lower case, in order of first use.
List<String> tagsIn(String text) {
  if (!text.contains('#')) return const [];
  final out = <String>[];
  for (final m in _tag.allMatches(text)) {
    final t = _tagOf(m.group(1)!);
    if (t != null && !out.contains(t)) out.add(t);
  }
  return out;
}

/// [text] cut into plain pieces and tags, for coloring:
/// `(piece, tag or null)`; the pieces join back to [text].
List<(String, String?)> splitTags(String text) {
  if (!text.contains('#')) return [(text, null)];
  final out = <(String, String?)>[];
  var at = 0;
  for (final m in _tag.allMatches(text)) {
    final word = m.group(1)!;
    final t = _tagOf(word);
    if (t == null) continue;
    // Trailing - or _ stay plain text.
    final end = m.start + 1 + t.length;
    if (m.start > at) out.add((text.substring(at, m.start), null));
    out.add((text.substring(m.start, end), t));
    at = end;
  }
  if (at < text.length) out.add((text.substring(at), null));
  return out;
}

/// The #word being typed at [cursor] (without '#'), for suggestions, or
/// null. "#gy|" → "gy"; "#|" → "".
String? tagBeingTyped(String text, int cursor) {
  if (cursor < 0 || cursor > text.length) return null;
  var i = cursor;
  while (i > 0) {
    final ch = text[i - 1];
    if (ch == '#') {
      final before = i - 2 >= 0 ? text[i - 2] : ' ';
      if (RegExp(r'[\p{L}\p{N}_#&/]', unicode: true).hasMatch(before)) {
        return null;
      }
      return text.substring(i, cursor);
    }
    if (!RegExp(r'[\p{L}\p{N}_-]', unicode: true).hasMatch(ch)) return null;
    i--;
  }
  return null;
}

/// Puts #[tag] in place of the word being typed at [cursor] (with a
/// space after). Returns the new text and cursor.
(String, int) completeTag(String text, int cursor, String tag) {
  var i = cursor;
  while (i > 0 && text[i - 1] != '#') {
    i--;
  }
  final start = i > 0 ? i - 1 : cursor;
  var end = cursor;
  while (end < text.length &&
      RegExp(r'[\p{L}\p{N}_-]', unicode: true).hasMatch(text[end])) {
    end++;
  }
  final after = text.substring(end);
  final insert = '#$tag${after.startsWith(' ') ? '' : ' '}';
  final out = text.substring(0, start) + insert + after;
  return (out, start + insert.length + (after.startsWith(' ') ? 1 : 0));
}

/// Tags with how often each is used, most used first (then A–Z).
List<(String, int)> rankTags(Iterable<String> texts) {
  final counts = <String, int>{};
  for (final t in texts) {
    for (final tag in tagsIn(t)) {
      counts[tag] = (counts[tag] ?? 0) + 1;
    }
  }
  final out = [for (final e in counts.entries) (e.key, e.value)];
  out.sort(
    (a, b) => a.$2 != b.$2 ? b.$2.compareTo(a.$2) : a.$1.compareTo(b.$1),
  );
  return out;
}

/// [text] with #[tag] added at the end (unchanged if it's there already).
String addTag(String text, String tag) {
  final t = tag.toLowerCase();
  if (tagsIn(text).contains(t)) return text;
  final trimmed = text.trimRight();
  if (trimmed.isEmpty) return '#$t';
  // Tags already on the last line: keep them together on it.
  final lastLine = trimmed.split('\n').last.trim();
  final onlyTags =
      lastLine.isNotEmpty &&
      lastLine
          .split(RegExp(r'\s+'))
          .every(
            (w) => _tagOf(w.startsWith('#') ? w.substring(1) : '') != null,
          );
  return '$trimmed${onlyTags ? ' ' : '\n'}#$t';
}

/// [text] without #[tag] (any case), tidying the spaces it leaves.
String removeTag(String text, String tag) {
  final t = tag.toLowerCase();
  final out = text.replaceAllMapped(_tag, (m) {
    final word = _tagOf(m.group(1)!);
    // Only the exact tag (#gym, not #gymnastics); keep a trailing -/_.
    if (word != t) return m.group(0)!;
    return m.group(0)!.substring(1 + t.length);
  });
  if (out == text) return text;
  return out
      .replaceAll(RegExp(r'[ \t]+\n'), '\n')
      .replaceAll(RegExp(r'\n[ \t]+#'), '\n#')
      .replaceFirst(RegExp(r'^[ \t]+'), '')
      .replaceAll(RegExp(r'[ \t]{2,}'), ' ')
      .replaceAll(RegExp(r'\n{3,}'), '\n\n')
      .trimRight();
}
