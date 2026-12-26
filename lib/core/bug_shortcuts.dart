/// Build 320: the bug report page's shorthand. Each pen color can mean
/// something ("red = I hate this font"), and #shortcuts stand for things
/// you say often. Send spells both out, so any project's chat knows.
library;

import 'dart:convert';

import 'bug_marks.dart';

class BugShortcut {
  const BugShortcut(this.tag, this.means);

  /// Without the #, lowercase letters, digits and - only.
  final String tag;
  final String means;

  Map<String, Object?> toJson() => {'t': tag, 'm': means};
}

/// Yours to start with (you can change or add more).
const defaultShortcuts = [
  BugShortcut('render', 'make a mockup for me to review in the app first'),
  BugShortcut('font', "I don't like the font choice"),
  BugShortcut('color', "I don't like this color decision"),
  BugShortcut('broken', "doesn't work at all"),
  BugShortcut('disappointed', "works, but not how I intended"),
  BugShortcut(
    'collab',
    "I'm looking for ideas: show me what's possible for what I describe, "
        'using what you know about me and my projects',
  ),
  // Build 344: the user's new shorthand.
  BugShortcut(
    'brainstorm',
    'something I need to think out and flesh out with you: add it to my '
        "Brainstorm list, don't build it yet",
  ),
];

/// Quick picks for what a pen color means.
const meaningPicks = [
  'Redesign',
  'Hard to read',
  'Wrong color',
  'Too much wasted space',
  'Too small',
  "Doesn't work",
  'Remove this',
  'Move this',
  'Love this, keep it',
];

String cleanTag(String t) => t
    .trim()
    .replaceFirst(RegExp('^#+'), '')
    .toLowerCase()
    .replaceAll(RegExp(r'[^a-z0-9-]'), '');

List<BugShortcut> decodeShortcuts(String? raw) {
  if (raw == null || raw.isEmpty) return [...defaultShortcuts];
  try {
    final out = <BugShortcut>[];
    for (final e in jsonDecode(raw) as List) {
      if (e is! Map) continue;
      final t = cleanTag('${e['t'] ?? ''}');
      final m = '${e['m'] ?? ''}'.trim();
      if (t.isNotEmpty && m.isNotEmpty && !out.any((s) => s.tag == t)) {
        out.add(BugShortcut(t, m));
      }
    }
    return out;
  } on Object {
    return [...defaultShortcuts];
  }
}

String encodeShortcuts(List<BugShortcut> s) =>
    jsonEncode([for (final x in s) x.toJson()]);

/// Color (ARGB) → what it means, as saved.
Map<int, String> decodeMeanings(String? raw) {
  if (raw == null || raw.isEmpty) return {};
  try {
    return {
      for (final e in (jsonDecode(raw) as Map).entries)
        if (int.tryParse('${e.key}') case final k?)
          if ('${e.value}'.trim().isNotEmpty) k: '${e.value}'.trim(),
    };
  } on Object {
    return {};
  }
}

String encodeMeanings(Map<int, String> m) =>
    jsonEncode({for (final e in m.entries) '${e.key}': e.value});

/// The shortcuts used in [note] (each once, in order).
List<BugShortcut> usedShortcuts(String note, List<BugShortcut> all) {
  final seen = <String>{};
  final out = <BugShortcut>[];
  for (final m in RegExp(r'#([A-Za-z0-9-]+)').allMatches(note)) {
    final t = m.group(1)!.toLowerCase();
    if (!seen.add(t)) continue;
    for (final s in all) {
      if (s.tag == t) out.add(s);
    }
  }
  return out;
}

/// A color group of marks on the picture: [number] is shown on it.
typedef MarkGroup = ({int number, String name, String meaning, int count});

/// What Claude gets: your note, the marks by color with their meanings,
/// and what each #shortcut you used stands for.
String bugReportText({
  required String note,
  required List<MarkGroup> marks,
  required List<BugShortcut> shortcuts,
  List<TouchPoint> touches = const [],
  String device = '',
}) {
  final n = note.trim();
  return [
    if (n.isNotEmpty) n,
    ...markLines(
      note: n,
      marks: marks,
      shortcuts: shortcuts,
      touches: touches,
    ),
    // Build 378: which build and phone it happened on.
    if (device.trim().isNotEmpty) 'On: ${device.trim()}',
  ].join('\n');
}

/// Build 323: "Marks on the picture: …" and a "#tag = meaning" line for
/// each shortcut [note] uses (the note itself not included).
List<String> markLines({
  required String note,
  required List<MarkGroup> marks,
  required List<BugShortcut> shortcuts,
  List<TouchPoint> touches = const [],
}) {
  final lines = <String>[...touchLines(touches)];
  final n = note.trim();
  if (marks.isNotEmpty) {
    lines.add(
      'Marks on the picture: ${[for (final g in marks) '${g.number} ${g.name}${g.meaning.isEmpty ? '' : ' = ${g.meaning}'}${g.count > 1 ? ' (${g.count} marks)' : ''}'].join(' · ')}',
    );
  }
  for (final s in usedShortcuts(n, shortcuts)) {
    lines.add('#${s.tag} = ${s.means}');
  }
  return lines;
}
