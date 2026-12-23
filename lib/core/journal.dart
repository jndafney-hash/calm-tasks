/// Daily summaries that make a journal: what you got done each day, plus
/// your mood and a few words. Pure Dart.
library;

import 'dates.dart';
import 'models.dart';

class DayEntry {
  const DayEntry({
    required this.day,
    this.tasksDone = const [],
    this.projectsDone = const [],
    this.appointments = const [],
    this.habitsDone = const [],
    this.habitsDue = 0,
    this.tasksLeft = 0,
    this.mood = '',
    this.note = '',
  });

  final DateTime day;
  final List<String> tasksDone;
  final List<String> projectsDone;
  final List<String> appointments;
  final List<String> habitsDone;
  final int habitsDue;
  final int tasksLeft;

  /// An emoji you picked ('' = none) and your own words.
  final String mood;
  final String note;

  int get doneCount => tasksDone.length + projectsDone.length;

  bool get isEmpty =>
      doneCount == 0 &&
      appointments.isEmpty &&
      habitsDone.isEmpty &&
      mood.isEmpty &&
      note.trim().isEmpty;

  DayEntry withYou({String? mood, String? note}) => DayEntry(
    day: day,
    tasksDone: tasksDone,
    projectsDone: projectsDone,
    appointments: appointments,
    habitsDone: habitsDone,
    habitsDue: habitsDue,
    tasksLeft: tasksLeft,
    mood: mood ?? this.mood,
    note: note ?? this.note,
  );

  Map<String, Object?> toJson() => {
    'd': dateKey(day),
    if (tasksDone.isNotEmpty) 't': tasksDone,
    if (projectsDone.isNotEmpty) 'p': projectsDone,
    if (appointments.isNotEmpty) 'a': appointments,
    if (habitsDone.isNotEmpty) 'h': habitsDone,
    if (habitsDue > 0) 'hd': habitsDue,
    if (tasksLeft > 0) 'l': tasksLeft,
    if (mood.isNotEmpty) 'm': mood,
    if (note.isNotEmpty) 'n': note,
  };

  static DayEntry? fromJson(Object? j) {
    if (j is! Map) return null;
    final d = parseDateKey(j['d'] as String? ?? '');
    if (d == null) return null;
    List<String> strs(Object? x) => [
      if (x is List)
        for (final s in x)
          if (s is String) s,
    ];
    return DayEntry(
      day: d,
      tasksDone: strs(j['t']),
      projectsDone: strs(j['p']),
      appointments: strs(j['a']),
      habitsDone: strs(j['h']),
      habitsDue: (j['hd'] as num?)?.toInt() ?? 0,
      tasksLeft: (j['l'] as num?)?.toInt() ?? 0,
      mood: j['m'] as String? ?? '',
      note: j['n'] as String? ?? '',
    );
  }
}

/// What happened on [day]: tasks finished that day (projects apart),
/// that day's appointments, habits done, and what's still open.
DayEntry summarizeDay({
  required DateTime day,
  required Iterable<TaskItem> tasks,
  required bool Function(TaskItem) isAppointment,
  required bool Function(TaskItem) inProject,
  required List<String> habitsDone,
  required int habitsDue,
}) {
  final d = dayOf(day);
  bool on(DateTime? x) => x != null && daysBetween(dayOf(x), d) == 0;
  final done = <String>[], proj = <String>[], appts = <String>[];
  var left = 0;
  for (final t in tasks) {
    if (isAppointment(t)) {
      if (on(t.due)) appts.add(t.title);
      continue;
    }
    if (on(t.completedAt)) {
      (inProject(t) ? proj : done).add(t.title);
    } else if (!t.isDone && on(t.due)) {
      left++;
    }
  }
  return DayEntry(
    day: d,
    tasksDone: done,
    projectsDone: proj,
    appointments: appts,
    habitsDone: habitsDone,
    habitsDue: habitsDue,
    tasksLeft: left,
  );
}

/// A short, cheerful title for the day.
String dayHeadline(DayEntry e) {
  final n = e.doneCount;
  final allHabits = e.habitsDue > 0 && e.habitsDone.length >= e.habitsDue;
  if (n == 0 && e.habitsDone.isEmpty && e.appointments.isEmpty) {
    return 'A quiet day 🌙';
  }
  if (n >= 8) return 'What a day! 🚀';
  if (allHabits && n >= 3) return 'Crushed it 💪';
  if (allHabits) return 'Every habit done 🌱';
  if (n >= 4) return 'A productive day ✨';
  if (e.appointments.isNotEmpty && n == 0) return 'Out and about 📅';
  return 'Steady progress 🌤️';
}

/// "5 tasks · 2 project steps · 3/4 habits · 1 appointment".
String dayStats(DayEntry e) {
  String n(int c, String one, [String? many]) =>
      '$c ${c == 1 ? one : (many ?? '${one}s')}';
  return [
    if (e.tasksDone.isNotEmpty) n(e.tasksDone.length, 'task'),
    if (e.projectsDone.isNotEmpty) n(e.projectsDone.length, 'project step'),
    if (e.habitsDue > 0) '${e.habitsDone.length}/${e.habitsDue} habits',
    if (e.appointments.isNotEmpty) n(e.appointments.length, 'appointment'),
  ].join(' · ');
}
