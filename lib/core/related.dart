/// Links between entries: an appointment and the task you made from it,
/// a project and an appointment… Each link is two refs (`task:12`,
/// `list:4`) and works both ways.
library;

import 'dart:convert';

String taskRef(int id) => 'task:$id';
String listRef(int id) => 'list:$id';
String noteRef(int id) => 'note:$id';

/// Shopping items have text ids.
String shopRef(String id) => 'shop:$id';
String? shopIdOf(String ref) =>
    ref.startsWith('shop:') ? ref.substring(5) : null;

/// (kind, id) from a ref; null if it isn't one.
(String, int)? parseRef(String ref) {
  final i = ref.indexOf(':');
  if (i < 0) return null;
  final id = int.tryParse(ref.substring(i + 1));
  return id == null ? null : (ref.substring(0, i), id);
}

List<(String, String)> parseLinks(String? raw) {
  if (raw == null || raw.isEmpty) return [];
  try {
    return [
      for (final e in jsonDecode(raw) as List)
        if (e is List && e.length == 2 && e[0] is String && e[1] is String)
          (e[0] as String, e[1] as String),
    ];
  } catch (_) {
    return [];
  }
}

String encodeLinks(List<(String, String)> l) => jsonEncode([
  for (final (a, b) in l) [a, b],
]);

/// What [ref] is linked to, in the order the links were made.
List<String> linkedTo(List<(String, String)> links, String ref) => [
  for (final (a, b) in links)
    if (a == ref) b else if (b == ref) a,
];

List<(String, String)> withLink(
  List<(String, String)> links,
  String a,
  String b,
) {
  if (a == b || linkedTo(links, a).contains(b)) return links;
  return [...links, (a, b)];
}

List<(String, String)> withoutLink(
  List<(String, String)> links,
  String a,
  String b,
) => [
  for (final l in links)
    if (!((l.$1 == a && l.$2 == b) || (l.$1 == b && l.$2 == a))) l,
];
