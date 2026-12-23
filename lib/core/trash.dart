import 'dart:convert';

/// Where a trashed thing came from (the Trash can groups and colors by it).
enum TrashSection {
  tasks('Tasks'),
  appointments('Appointments'),
  projects('Projects'),
  notes('Notes'),
  habits('Habits'),
  shopping('Shopping'),
  packages('Packages'),
  plants('Plants'),
  testRun('Test Run');

  const TrashSection(this.label);
  final String label;

  static TrashSection? byName(String? n) =>
      values.where((v) => v.name == n).firstOrNull;
}

/// Deleted items older than this are removed for good.
const trashDays = 30;

/// One deleted thing, with everything needed to put it back: [data] holds
/// its rows (a task with its subtasks, fields and files; a project with
/// its tasks and notes…), [files] the photos and files kept on disk until
/// it is deleted for good.
class TrashItem {
  const TrashItem({
    required this.key,
    required this.kind,
    required this.section,
    required this.title,
    required this.at,
    this.detail = '',
    this.data = const {},
    this.files = const [],
  });

  /// `task:12`, `list:4`, `note:9`, `habit:3`, `plant:<id>`…
  final String key;

  /// task, list, note, habit, plant, shop, parcel
  final String kind;
  final TrashSection section;
  final String title;
  final String detail;
  final DateTime at;
  final Map<String, Object?> data;
  final List<String> files;

  Map<String, Object?> toJson() => {
    'k': key,
    'kind': kind,
    's': section.name,
    't': title,
    if (detail.isNotEmpty) 'd': detail,
    'at': at.millisecondsSinceEpoch,
    'data': data,
    if (files.isNotEmpty) 'f': files,
  };

  static TrashItem? fromJson(Object? j) {
    if (j is! Map) return null;
    final key = j['k'], kind = j['kind'], at = j['at'];
    final section = TrashSection.byName(j['s'] as String?);
    if (key is! String || kind is! String || at is! int || section == null) {
      return null;
    }
    final data = j['data'];
    final files = j['f'];
    return TrashItem(
      key: key,
      kind: kind,
      section: section,
      title: j['t'] is String ? j['t'] as String : '',
      detail: j['d'] is String ? j['d'] as String : '',
      at: DateTime.fromMillisecondsSinceEpoch(at),
      data: data is Map ? Map<String, Object?>.from(data) : const {},
      files: files is List ? [for (final f in files) '$f'] : const [],
    );
  }
}

List<TrashItem> parseTrash(String? raw) {
  if (raw == null || raw.isEmpty) return [];
  try {
    final j = jsonDecode(raw);
    if (j is! List) return [];
    return [for (final e in j) ?TrashItem.fromJson(e)];
  } on FormatException {
    return [];
  }
}

String encodeTrash(List<TrashItem> items) =>
    jsonEncode([for (final i in items) i.toJson()]);

/// Items deleted more than [trashDays] days before [now].
List<TrashItem> expiredTrash(List<TrashItem> items, DateTime now) {
  final cut = now.subtract(const Duration(days: trashDays));
  return [
    for (final i in items)
      if (i.at.isBefore(cut)) i,
  ];
}

/// Whole days left before [item] is removed for good.
int trashDaysLeft(TrashItem item, DateTime now) {
  final left =
      trashDays - now.difference(item.at).inHours ~/ Duration.hoursPerDay;
  return left < 0 ? 0 : left;
}

/// Search: every word must appear in the title, detail or section.
bool trashMatches(String query, String title, String detail, String section) {
  final words = query.toLowerCase().split(RegExp(r'\s+'));
  final hay = '$title\n$detail\n$section'.toLowerCase();
  return words.every((w) => w.isEmpty || hay.contains(w));
}
