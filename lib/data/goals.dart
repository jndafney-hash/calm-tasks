import 'dart:convert';

import 'package:flutter/foundation.dart';

import '../core/dates.dart';
import '../core/goals.dart';
import 'task_store.dart';

/// Habit goals, kept in pref `habit_goals` (JSON list). The old goals
/// (folders marked `goal.<id>` in Projects) become Habits goals of the
/// same name once; the folder stays, with its projects and tasks, as a
/// plain area, so nothing is lost.
class GoalStore extends ChangeNotifier {
  GoalStore(this._store) {
    _store.addListener(_reload);
    _reload();
  }

  static final _forStore = Expando<GoalStore>();
  static GoalStore of(TaskStore store) => _forStore[store] ??= GoalStore(store);

  final TaskStore _store;
  String? _raw;
  List<HabitGoal> goals = const [];
  bool _migrating = false;

  void _reload() {
    if (_store.pref('goals_moved') != '1' && !_migrating) {
      _migrating = true;
      Future.microtask(_migrate);
    }
    final raw = _store.pref('habit_goals');
    if (raw == _raw) return;
    _raw = raw;
    goals = parseGoals(raw);
    notifyListeners();
  }

  static List<HabitGoal> parseGoals(String? raw) {
    if (raw == null || raw.isEmpty) return const [];
    try {
      final j = jsonDecode(raw);
      return [
        if (j is List)
          for (final x in j) ?HabitGoal.fromJson(x),
      ];
    } on FormatException {
      return const [];
    }
  }

  Future<void> _migrate() async {
    final old = [
      for (final l in _store.index.lists)
        if (_store.pref('goal.${l.id}') == '1') l,
    ];
    final now = dayOf(_store.now);
    final add = [
      for (final l in old)
        if (!goals.any((g) => g.id == 'g${l.id}'))
          HabitGoal(id: 'g${l.id}', name: l.name, created: now),
    ];
    if (add.isNotEmpty) await _save([...goals, ...add]);
    for (final l in old) {
      await _store.setPref('goal.${l.id}', '');
    }
    await _store.setPref('goals_moved', '1');
    _migrating = false;
  }

  HabitGoal? goal(String id) {
    for (final g in goals) {
      if (g.id == id) return g;
    }
    return null;
  }

  List<HabitGoal> get active => [
    for (final g in goals)
      if (!g.done) g,
  ];

  Future<void> _save(List<HabitGoal> l) async {
    goals = l;
    _raw = jsonEncode([for (final g in l) g.toJson()]);
    notifyListeners();
    await _store.setPref('habit_goals', _raw!);
  }

  Future<HabitGoal> add(HabitGoal g) async {
    final made = HabitGoal(
      id: 'g${_store.now.microsecondsSinceEpoch}',
      name: g.name,
      unit: g.unit,
      start: g.start,
      target: g.target,
      due: g.due,
      categoryIds: g.categoryIds,
      habitIds: g.habitIds,
      checkIns: g.checkIns,
      milestones: g.milestones,
      created: dayOf(_store.now),
      every: g.every,
      inspiration: g.inspiration,
    );
    await _save([...goals, made]);
    return made;
  }

  Future<void> update(HabitGoal g) =>
      _save([for (final x in goals) x.id == g.id ? g : x]);

  /// Moves a goal on the board to where [toId] is (held and dropped).
  Future<void> move(String id, String toId) async {
    if (id == toId) return;
    final l = [...goals];
    final from = l.indexWhere((g) => g.id == id);
    final to = l.indexWhere((g) => g.id == toId);
    if (from < 0 || to < 0) return;
    l.insert(to, l.removeAt(from));
    await _save(l);
  }

  Future<void> remove(String id) => _save([
    for (final x in goals)
      if (x.id != id) x,
  ]);

  /// Today's reading (replaces one already made today).
  Future<void> checkIn(String id, double value, {DateTime? day}) async {
    final g = goal(id);
    if (g == null) return;
    final d = dayOf(day ?? _store.now);
    final l = [
      for (final c in g.checkIns)
        if (dateKey(c.day) != dateKey(d)) c,
      CheckIn(d, value),
    ]..sort((a, b) => a.day.compareTo(b.day));
    await update(g.copyWith(checkIns: l));
  }

  Future<void> removeCheckIn(String id, DateTime day) async {
    final g = goal(id);
    if (g == null) return;
    await update(
      g.copyWith(
        checkIns: [
          for (final c in g.checkIns)
            if (dateKey(c.day) != dateKey(day)) c,
        ],
      ),
    );
  }

  /// A check-in: note, files, and (if given) a reading for the trend.
  Future<void> addLog(
    String id, {
    String note = '',
    List<String> files = const [],
    double? value,
  }) async {
    final g = goal(id);
    if (g == null) return;
    final log = GoalLog(
      at: _store.now,
      note: note.trim(),
      files: files,
      value: value,
    );
    await update(g.copyWith(logs: [...g.logs, log]));
    if (value != null) await checkIn(id, value);
  }

  Future<void> removeLog(String id, DateTime at) async {
    final g = goal(id);
    if (g == null) return;
    await update(
      g.copyWith(
        logs: [
          for (final l in g.logs)
            if (l.at != at) l,
        ],
      ),
    );
  }

  /// Goals with a check-in due on [day] (today or overdue).
  List<HabitGoal> checkInsDue(DateTime day) => [
    for (final g in active)
      if (g.checkInDue(day)) g,
  ];
}
