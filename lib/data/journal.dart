import 'dart:convert';

import 'package:flutter/foundation.dart';

import '../core/dates.dart';
import '../core/journal.dart';
import '../core/models.dart';
import 'task_store.dart';

/// The day journal (pref `journal`: date → entry). Each day's summary is
/// made from what happened; your mood and note are kept when it's
/// remade.
class JournalStore extends ChangeNotifier {
  JournalStore(this._store) {
    _store.addListener(_reload);
    _reload();
  }

  static final _forStore = Expando<JournalStore>();
  static JournalStore of(TaskStore store) =>
      _forStore[store] ??= JournalStore(store);

  final TaskStore _store;
  String? _raw;
  Map<String, DayEntry> _byDay = const {};

  void _reload() {
    final raw = _store.pref('journal');
    if (raw == _raw) return;
    _raw = raw;
    final out = <String, DayEntry>{};
    try {
      final j = raw == null || raw.isEmpty ? null : jsonDecode(raw);
      if (j is Map) {
        for (final v in j.values) {
          final e = DayEntry.fromJson(v);
          if (e != null) out[dateKey(e.day)] = e;
        }
      }
    } on FormatException {
      // Start fresh.
    }
    _byDay = out;
    notifyListeners();
  }

  /// Newest first; only days with something in them.
  List<DayEntry> get entries => [
    for (final e in _byDay.values)
      if (!e.isEmpty) e,
  ]..sort((a, b) => b.day.compareTo(a.day));

  DayEntry? entry(DateTime day) => _byDay[dateKey(day)];

  /// How the day looks now (kept mood and note included).
  DayEntry build(
    DateTime day, {
    required bool Function(TaskItem) isAppointment,
    required bool Function(TaskItem) inProject,
    required int firstWeekday,
  }) {
    final h = _store.habits;
    final due = h.dueList(day, firstWeekday: firstWeekday);
    final made = summarizeDay(
      day: day,
      tasks: _store.index.tasks,
      isAppointment: isAppointment,
      inProject: inProject,
      habitsDone: [
        for (final x in due)
          if (h.doneOn(x, day)) x.name,
      ],
      habitsDue: due.length,
    );
    final was = entry(day);
    return was == null ? made : made.withYou(mood: was.mood, note: was.note);
  }

  Future<void> save(DayEntry e) async {
    final m = {for (final x in _byDay.values) dateKey(x.day): x.toJson()};
    m[dateKey(e.day)] = e.toJson();
    await _store.setPref('journal', jsonEncode(m));
  }
}
