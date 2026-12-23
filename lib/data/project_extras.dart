import 'dart:convert';

import '../core/blocks.dart';
import '../core/dates.dart';
import 'task_store.dart';

/// A link or finding saved while researching (a how-to, a part, a
/// review). [url] is optional.
class ResearchItem {
  const ResearchItem({
    required this.id,
    required this.title,
    this.url = '',
    this.note = '',
    this.done = false,
  });

  final String id;
  final String title;
  final String url;
  final String note;

  /// Read / looked into.
  final bool done;

  ResearchItem copyWith({bool? done}) => ResearchItem(
    id: id,
    title: title,
    url: url,
    note: note,
    done: done ?? this.done,
  );

  Map<String, Object?> toJson() => {
    'id': id,
    't': title,
    if (url.isNotEmpty) 'u': url,
    if (note.isNotEmpty) 'n': note,
    if (done) 'd': true,
  };

  static ResearchItem? fromJson(Object? j) => j is Map && j['id'] is String
      ? ResearchItem(
          id: j['id'] as String,
          title: '${j['t'] ?? ''}',
          url: '${j['u'] ?? ''}',
          note: '${j['n'] ?? ''}',
          done: j['d'] == true,
        )
      : null;
}

/// A cost: planned, or [paid].
class Expense {
  const Expense({
    required this.id,
    required this.label,
    required this.amount,
    this.paid = false,
  });

  final String id;
  final String label;
  final double amount;
  final bool paid;

  Expense copyWith({bool? paid}) =>
      Expense(id: id, label: label, amount: amount, paid: paid ?? this.paid);

  Map<String, Object?> toJson() => {
    'id': id,
    'l': label,
    'a': amount,
    if (paid) 'p': true,
  };

  static Expense? fromJson(Object? j) => j is Map && j['id'] is String
      ? Expense(
          id: j['id'] as String,
          label: '${j['l'] ?? ''}',
          amount: (j['a'] as num?)?.toDouble() ?? 0,
          paid: j['p'] == true,
        )
      : null;
}

/// A dated progress note ("Primed the body", "First 5K run").
class LogEntry {
  const LogEntry({required this.id, required this.at, required this.text});

  final String id;
  final DateTime at;
  final String text;

  Map<String, Object?> toJson() => {
    'id': id,
    'at': at.millisecondsSinceEpoch,
    't': text,
  };

  static LogEntry? fromJson(Object? j) => j is Map && j['id'] is String
      ? LogEntry(
          id: j['id'] as String,
          at: DateTime.fromMillisecondsSinceEpoch(
            (j['at'] as num?)?.toInt() ?? 0,
          ),
          text: '${j['t'] ?? ''}',
        )
      : null;
}

/// Totals for the Budget section.
({double planned, double paid, double? cap}) budgetTotals(
  List<Expense> l,
  double? cap,
) {
  var planned = 0.0, paid = 0.0;
  for (final e in l) {
    planned += e.amount;
    if (e.paid) paid += e.amount;
  }
  return (planned: planned, paid: paid, cap: cap);
}

/// "$1,234.50" / "$12".
String money(double v) {
  final neg = v < 0;
  final cents = (v.abs() * 100).round();
  final whole = cents ~/ 100;
  final s = whole.toString().replaceAllMapped(
    RegExp(r'\B(?=(\d{3})+(?!\d))'),
    (_) => ',',
  );
  final c = cents % 100;
  return '${neg ? '-' : ''}\$$s${c == 0 ? '' : '.${c.toString().padLeft(2, '0')}'}';
}

/// One line in a simple project list: an idea, a contact, a measurement.
class ProjectEntry {
  const ProjectEntry({required this.id, required this.text, this.detail = ''});

  final String id;

  /// The idea / name / what was measured.
  final String text;

  /// More about it / phone, email or link / the value.
  final String detail;

  Map<String, Object?> toJson() => {
    'id': id,
    't': text,
    if (detail.isNotEmpty) 'd': detail,
  };

  static ProjectEntry? fromJson(Object? j) => j is Map && j['id'] is String
      ? ProjectEntry(
          id: j['id'] as String,
          text: '${j['t'] ?? ''}',
          detail: '${j['d'] ?? ''}',
        )
      : null;
}

/// A question, milestone or decision (`isItemKind`). [note] is the answer,
/// notes, or why.
class ProjectItem {
  const ProjectItem({
    required this.id,
    required this.title,
    this.note = '',
    this.done = false,
    this.day,
  });

  final String id;
  final String title;
  final String note;

  /// Answered or reached.
  final bool done;

  /// Milestones: the date to reach it by.
  final DateTime? day;

  ProjectItem toggled() =>
      ProjectItem(id: id, title: title, note: note, done: !done, day: day);

  Map<String, Object?> toJson() => {
    'id': id,
    't': title,
    if (note.isNotEmpty) 'n': note,
    if (done) 'd': true,
    if (day != null) 'w': dateKey(day!),
  };

  static ProjectItem? fromJson(Object? j) => j is Map && j['id'] is String
      ? ProjectItem(
          id: j['id'] as String,
          title: '${j['t'] ?? ''}',
          note: '${j['n'] ?? ''}',
          done: j['d'] == true,
          day: j['w'] is String ? parseDateKey(j['w'] as String) : null,
        )
      : null;
}

/// A project's sections (prefs `proj.<kind>.<id>`, plus
/// `proj.budgetcap.<id>`).
class ProjectExtras {
  ProjectExtras(this._store, this.listId);
  final TaskStore _store;
  final int listId;

  List<T> _read<T>(String key, T? Function(Object?) parse) {
    try {
      final j = jsonDecode(_store.pref(key) ?? '[]');
      return [
        if (j is List)
          for (final x in j) ?parse(x),
      ];
    } catch (_) {
      return [];
    }
  }

  Future<void> _write(String key, List<Object?> l) =>
      _store.setPref(key, jsonEncode(l));

  String _newId() => '${_store.now.microsecondsSinceEpoch}';

  // Simple lists: ideas, contacts, specs ([kind] = BlockKind name).
  String _eKey(String kind) => 'proj.$kind.$listId';

  List<ProjectEntry> entries(String kind) =>
      _read(_eKey(kind), ProjectEntry.fromJson);

  Future<void> addEntry(String kind, String text, {String detail = ''}) =>
      _write(_eKey(kind), [
        ...entries(kind).map((e) => e.toJson()),
        ProjectEntry(
          id: _newId(),
          text: text.trim(),
          detail: detail.trim(),
        ).toJson(),
      ]);

  Future<void> updateEntry(
    String kind,
    String id, {
    required String text,
    String detail = '',
  }) => _write(_eKey(kind), [
    for (final e in entries(kind))
      (e.id == id
              ? ProjectEntry(id: id, text: text.trim(), detail: detail.trim())
              : e)
          .toJson(),
  ]);

  Future<void> removeEntry(String kind, String id) => _write(_eKey(kind), [
    for (final e in entries(kind))
      if (e.id != id) e.toJson(),
  ]);

  // Questions, milestones, decisions (isItemKind)
  String _iKey(BlockKind k) => 'proj.${k.name}.$listId';

  /// Open ones first; milestones by date (undated last).
  List<ProjectItem> items(BlockKind k) {
    final all = _read(_iKey(k), ProjectItem.fromJson);
    if (k == BlockKind.milestones) {
      final order = {for (final (n, i) in all.indexed) i.id: n};
      int when(ProjectItem i) => i.day?.millisecondsSinceEpoch ?? 1 << 52;
      all.sort((a, b) {
        final d = when(a).compareTo(when(b));
        return d != 0 ? d : order[a.id]!.compareTo(order[b.id]!);
      });
    }
    return [
      for (final i in all)
        if (!i.done) i,
      for (final i in all)
        if (i.done) i,
    ];
  }

  Future<void> _writeItems(BlockKind k, Iterable<ProjectItem> l) =>
      _write(_iKey(k), [for (final i in l) i.toJson()]);

  /// What's still open; decisions are never ticked off.
  int openItems(BlockKind k) => items(k).where((i) => !i.done).length;

  /// Nothing to save (no title): null.
  Future<ProjectItem?> addItem(
    BlockKind k,
    String title, {
    String note = '',
    DateTime? day,
  }) async {
    if (title.trim().isEmpty) return null;
    final before = items(k);
    var id = _store.now.microsecondsSinceEpoch;
    while (before.any((i) => i.id == '$id')) {
      id++;
    }
    final item = ProjectItem(
      id: '$id',
      title: title.trim(),
      note: note.trim(),
      day: day,
    );
    await _writeItems(k, [...before, item]);
    return item;
  }

  Future<void> updateItem(BlockKind k, ProjectItem item) =>
      _writeItems(k, [for (final i in items(k)) i.id == item.id ? item : i]);

  Future<void> toggleItem(BlockKind k, String id) =>
      _writeItems(k, [for (final i in items(k)) i.id == id ? i.toggled() : i]);

  Future<void> removeItem(BlockKind k, String id) =>
      _writeItems(k, items(k).where((i) => i.id != id));

  /// Undo for [removeItem].
  Future<void> putBack(BlockKind k, ProjectItem item) =>
      _writeItems(k, [...items(k), item]);

  // Research
  String get _rKey => 'proj.research.$listId';
  List<ResearchItem> get research => _read(_rKey, ResearchItem.fromJson);

  Future<void> addResearch(String title, {String url = '', String note = ''}) =>
      _write(_rKey, [
        ...research.map((r) => r.toJson()),
        ResearchItem(
          id: _newId(),
          title: title.trim().isEmpty ? url.trim() : title.trim(),
          url: url.trim(),
          note: note.trim(),
        ).toJson(),
      ]);

  Future<void> toggleResearch(String id) => _write(_rKey, [
    for (final r in research)
      (r.id == id ? r.copyWith(done: !r.done) : r).toJson(),
  ]);

  /// Edits an item; writing what you found ticks it off.
  Future<void> updateResearch(
    String id, {
    required String title,
    String url = '',
    String note = '',
  }) => _write(_rKey, [
    for (final r in research)
      (r.id == id
              ? ResearchItem(
                  id: r.id,
                  title: title.trim(),
                  url: url.trim(),
                  note: note.trim(),
                  done: r.done || (note.trim().isNotEmpty && r.note.isEmpty),
                )
              : r)
          .toJson(),
  ]);

  Future<void> removeResearch(String id) => _write(_rKey, [
    for (final r in research)
      if (r.id != id) r.toJson(),
  ]);

  // Budget
  String get _bKey => 'proj.budget.$listId';
  List<Expense> get expenses => _read(_bKey, Expense.fromJson);

  double? get cap =>
      double.tryParse(_store.pref('proj.budgetcap.$listId') ?? '');

  Future<void> setCap(double? v) =>
      _store.setPref('proj.budgetcap.$listId', v == null ? '' : '$v');

  Future<void> addExpense(String label, double amount) => _write(_bKey, [
    ...expenses.map((e) => e.toJson()),
    Expense(id: _newId(), label: label.trim(), amount: amount).toJson(),
  ]);

  Future<void> togglePaid(String id) => _write(_bKey, [
    for (final e in expenses)
      (e.id == id ? e.copyWith(paid: !e.paid) : e).toJson(),
  ]);

  Future<void> removeExpense(String id) => _write(_bKey, [
    for (final e in expenses)
      if (e.id != id) e.toJson(),
  ]);

  // Progress log (newest first)
  String get _lKey => 'proj.log.$listId';
  List<LogEntry> get log =>
      _read(_lKey, LogEntry.fromJson)..sort((a, b) => b.at.compareTo(a.at));

  Future<void> addLog(String text) => _write(_lKey, [
    LogEntry(id: _newId(), at: _store.now, text: text.trim()).toJson(),
    ...log.map((e) => e.toJson()),
  ]);

  Future<void> removeLog(String id) => _write(_lKey, [
    for (final e in log)
      if (e.id != id) e.toJson(),
  ]);
}
