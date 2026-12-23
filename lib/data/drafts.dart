import 'dart:convert';

import 'task_store.dart';

/// Unsent text you chose not to pick up (× on "Pick up where you left
/// off?"), kept so nothing typed is lost. Pref `drafts_box`, newest
/// first, at most [limit].
class SavedDraft {
  const SavedDraft({
    required this.id,
    required this.source,
    required this.parts,
    required this.at,
  });

  final String id;

  /// Where it was typed: the draft id's first word (quick, appt, habit,
  /// testrun…). See [draftSourceName].
  final String source;

  /// Field id → text (e.g. appt.title → "Dentist").
  final Map<String, String> parts;
  final DateTime at;

  /// The words, field by field.
  String get text => [
    for (final v in parts.values)
      if (v.trim().isNotEmpty) v.trim(),
  ].join('\n');

  Map<String, Object?> toJson() => {
    'id': id,
    's': source,
    'p': parts,
    'at': at.millisecondsSinceEpoch,
  };

  static SavedDraft? fromJson(Object? j) {
    if (j is! Map || j['id'] is! String || j['p'] is! Map) return null;
    return SavedDraft(
      id: j['id'] as String,
      source: (j['s'] ?? 'other').toString(),
      parts: {
        for (final e in (j['p'] as Map).entries) '${e.key}': '${e.value}',
      },
      at: DateTime.fromMillisecondsSinceEpoch((j['at'] as num?)?.toInt() ?? 0),
    );
  }
}

/// A draft id's source ("appt.title" → "appt").
String draftSource(String id) => id.split('.').first.split('_').first;

/// What a source is called in the Drafts box.
String draftSourceName(String s) => switch (s) {
  'quick' || 'task' => 'Tasks',
  'subtask' => 'Subtasks',
  'appt' => 'Appointments',
  'habit' => 'Habits',
  'plant' => 'Plants',
  'list' => 'Lists',
  'shopping' => 'Shopping',
  'parcel' => 'Packages',
  'testrun' || 'newidea' || 'case' => 'Test Run',
  _ => 'Other',
};

class DraftBox {
  DraftBox(this._store);
  final TaskStore _store;

  static const limit = 100;

  List<SavedDraft> get all {
    try {
      final j = jsonDecode(_store.pref('drafts_box') ?? '[]');
      return [
        if (j is List)
          for (final d in j) ?SavedDraft.fromJson(d),
      ];
    } catch (_) {
      return const [];
    }
  }

  Future<void> _write(List<SavedDraft> l) => _store.setPref(
    'drafts_box',
    jsonEncode([for (final d in l.take(limit)) d.toJson()]),
  );

  /// Keeps [parts] (empty ones dropped); nothing if all are empty.
  Future<void> add(Map<String, String> parts) async {
    final kept = {
      for (final e in parts.entries)
        if (e.value.trim().isNotEmpty) e.key: e.value,
    };
    if (kept.isEmpty) return;
    final now = _store.now;
    await _write([
      SavedDraft(
        id: '${now.microsecondsSinceEpoch}',
        source: draftSourceName(draftSource(kept.keys.first)) == 'Test Run'
            ? 'testrun'
            : draftSource(kept.keys.first),
        parts: kept,
        at: now,
      ),
      ...all,
    ]);
  }

  Future<void> remove(String id) => _write([
    for (final d in all)
      if (d.id != id) d,
  ]);

  /// Puts a removed draft back (Undo).
  Future<void> putBack(SavedDraft d) async {
    final l = [...all, d]..sort((a, b) => b.at.compareTo(a.at));
    await _write(l);
  }
}
