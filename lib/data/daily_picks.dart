import 'dart:convert';

import '../core/daily_lines.dart';
import 'task_store.dart';

/// The Today card's joke and quote: today's picks, your ratings and what
/// came up lately (prefs `daily.rate`, `daily.recent.<j|q>`,
/// `daily.pick.<j|q>` = "day|id|shuffles").
class DailyPicks {
  DailyPicks(this.store);
  final TaskStore store;

  static List<DailyLine> linesOf(String kind) =>
      kind == 'q' ? dailyQuotes : dadJokes;

  Map<String, int> get ratings {
    try {
      final j = jsonDecode(store.pref('daily.rate') ?? '{}');
      return {
        if (j is Map)
          for (final e in j.entries)
            if (e.value is num) '${e.key}': (e.value as num).toInt(),
      };
    } catch (_) {
      return {};
    }
  }

  List<String> _recent(String kind) {
    try {
      final j = jsonDecode(store.pref('daily.recent.$kind') ?? '[]');
      return [if (j is List) ...j.map((e) => '$e')];
    } catch (_) {
      return [];
    }
  }

  String get _day => store.now.toIso8601String().substring(0, 10);

  /// Today's joke ('j') or quote ('q'); picked once a day.
  DailyLine today(String kind) {
    final all = linesOf(kind);
    final saved = (store.pref('daily.pick.$kind') ?? '').split('|');
    if (saved.length == 3 && saved[0] == _day) {
      final hit = all.where((l) => l.id == saved[1]).firstOrNull;
      if (hit != null && (ratings[hit.id] ?? 0) >= 0) return hit;
    }
    return _pick(
      kind,
      saved.length == 3 && saved[0] == _day ? int.tryParse(saved[2]) ?? 0 : 0,
    );
  }

  DailyLine _pick(String kind, int shuffles) {
    final d = store.now;
    final seed =
        DateTime.utc(d.year, d.month, d.day).millisecondsSinceEpoch ~/
            86400000 *
            31 +
        shuffles * 977 +
        (kind == 'q' ? 7 : 0);
    final line = pickLine(
      linesOf(kind),
      ratings: ratings,
      recent: _recent(kind),
      seed: seed,
    );
    // Saved after this build (not while it's drawing).
    Future<void>.microtask(() async {
      await store.setQuietPref(
        'daily.pick.$kind',
        '$_day|${line.id}|$shuffles',
      );
      final keep = kind == 'q' ? 30 : 60;
      final r = [line.id, ..._recent(kind).where((x) => x != line.id)];
      await store.setQuietPref(
        'daily.recent.$kind',
        jsonEncode(r.take(keep).toList()),
      );
    });
    return line;
  }

  /// Another one now (the shuffle button, or after a thumbs down).
  Future<void> another(String kind) async {
    final saved = (store.pref('daily.pick.$kind') ?? '').split('|');
    final n = saved.length == 3 && saved[0] == _day
        ? (int.tryParse(saved[2]) ?? 0) + 1
        : 1;
    final line = _pick(kind, n);
    await store.setPref('daily.pick.$kind', '$_day|${line.id}|$n');
  }

  /// +1, -1, or 0 to clear.
  Future<void> rate(String id, int value) async {
    final r = ratings;
    if (value == 0) {
      r.remove(id);
    } else {
      r[id] = value;
    }
    await store.setPref('daily.rate', jsonEncode(r));
  }

  List<DailyLine> liked(String kind) => [
    for (final l in linesOf(kind))
      if ((ratings[l.id] ?? 0) > 0) l,
  ];
}
