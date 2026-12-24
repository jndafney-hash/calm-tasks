import 'dart:convert';

import '../core/build_progress.dart';
import '../core/testrun.dart';
import 'task_store.dart';
import 'test_run.dart';
import 'vibe_sync.dart';

/// Something every app you build should have ("Updates in app").
class AppStandard {
  const AppStandard(this.id, this.name, this.blurb, {this.auto = ''});
  final String id;
  final String name;
  final String blurb;

  /// What GitHub can show by itself: 'release', 'cases', 'changelog',
  /// 'status' ('' = only you can say).
  final String auto;

  Map<String, Object?> toJson() => {
    'id': id,
    'n': name,
    if (blurb.isNotEmpty) 'b': blurb,
    if (auto.isNotEmpty) 'a': auto,
  };

  static AppStandard? fromJson(Object? j) {
    if (j is! Map || j['id'] is! String || j['n'] is! String) return null;
    return AppStandard(
      j['id'] as String,
      j['n'] as String,
      '${j['b'] ?? ''}',
      auto: '${j['a'] ?? ''}',
    );
  }
}

const defaultStandards = [
  AppStandard(
    'updates',
    'Updates in app',
    'The app finds new builds and updates itself.',
    auto: 'release',
  ),
  AppStandard(
    'cases',
    'Test Run cases',
    'Each build ships test cases for Calm Tasks’ Test Run.',
    auto: 'cases',
  ),
  AppStandard(
    'changelog',
    'Public changelog',
    'Every build’s changes in plain words on GitHub.',
    auto: 'changelog',
  ),
  AppStandard(
    'status',
    'Status note',
    'Tells Calm Tasks when Claude is working or has a question.',
    auto: 'status',
  ),
  AppStandard(
    'problems',
    'Problem log',
    'A log you can open and copy when something goes wrong.',
  ),
  AppStandard(
    'backup',
    'Settings backup',
    'Your settings and data can be saved and brought back.',
  ),
  AppStandard('dark', 'Dark mode', 'Looks right in light and dark.'),
];

/// Green: done and works as intended. Yellow: there, not right yet.
/// Red: not set up.
enum StandardState { green, yellow, red }

class StandardMark {
  const StandardMark(this.state, {this.note = '', this.auto = false});
  final StandardState state;
  final String note;

  /// Guessed from GitHub, not set by you.
  final bool auto;
}

/// Your app standards (pref `standards.list`) and how each project does
/// (pref `standards.<listId>`: {id: {s, n}}).
class AppStandards {
  AppStandards(this.store);
  final TaskStore store;

  List<AppStandard> get list {
    final raw = store.pref('standards.list') ?? '';
    if (raw.isEmpty) return defaultStandards;
    try {
      final j = jsonDecode(raw);
      if (j is List) return [for (final e in j) ?AppStandard.fromJson(e)];
    } catch (_) {}
    return defaultStandards;
  }

  Future<void> _saveList(List<AppStandard> l) => store.setPref(
    'standards.list',
    jsonEncode([for (final s in l) s.toJson()]),
  );

  Future<AppStandard> add(String name, {String blurb = ''}) async {
    final s = AppStandard(
      's${store.now.millisecondsSinceEpoch}',
      name.trim(),
      blurb.trim(),
    );
    await _saveList([...list, s]);
    return s;
  }

  Future<void> remove(String id) => _saveList([
    for (final s in list)
      if (s.id != id) s,
  ]);

  Future<void> rename(String id, String name) => _saveList([
    for (final s in list)
      s.id == id ? AppStandard(s.id, name.trim(), s.blurb, auto: s.auto) : s,
  ]);

  Future<void> move(String id, int by) async {
    final l = [...list];
    final i = l.indexWhere((s) => s.id == id);
    final j = i + by;
    if (i < 0 || j < 0 || j >= l.length) return;
    l.insert(j, l.removeAt(i));
    await _saveList(l);
  }

  Map<String, Object?> _marks(int listId) {
    try {
      final j = jsonDecode(store.pref('standards.$listId') ?? '');
      if (j is Map<String, Object?>) return {...j};
    } catch (_) {}
    return {};
  }

  /// What GitHub shows for [s] in [listId] (null = can't tell).
  bool? _seen(int listId, AppStandard s) {
    final sync = VibeSync.of(store);
    final snap = sync.snapshotOf(listId);
    final own = sync.repoOf(listId) == ownRepo;
    return switch (s.auto) {
      'release' => own || (snap?.release ?? 0) > 0,
      'cases' =>
        own || (store.pref('vibe.testrun.$listId') ?? '').trim().isNotEmpty,
      'changelog' =>
        own ||
            parseChangelog(store.pref('vibe.changelog.$listId') ?? '')
                .isNotEmpty,
      'status' => snap?.note != null,
      _ => null,
    };
  }

  StandardMark markOf(int listId, AppStandard s) {
    final m = _marks(listId)[s.id];
    if (m is Map && m['s'] is String) {
      final st = StandardState.values
          .where((x) => x.name == m['s'])
          .firstOrNull;
      if (st != null) return StandardMark(st, note: '${m['n'] ?? ''}');
    }
    // Not set by you: found on GitHub = yellow until you check it.
    return StandardMark(
      _seen(listId, s) == true ? StandardState.yellow : StandardState.red,
      auto: true,
    );
  }

  Future<void> setMark(
    int listId,
    String id,
    StandardState s, {
    String note = '',
  }) async {
    final m = _marks(listId);
    m[id] = {'s': s.name, if (note.trim().isNotEmpty) 'n': note.trim()};
    await store.setPref('standards.$listId', jsonEncode(m));
  }

  /// How many of [listId]'s standards are green.
  int greenIn(int listId) => [
    for (final s in list)
      if (markOf(listId, s).state == StandardState.green) s,
  ].length;

  /// The projects that follow a GitHub repo, by name.
  List<int> get projects {
    final ids = VibeSync.of(store).links.values
        .toSet()
        .where((id) => store.index.list(id) != null);
    return ids.toList()..sort(
      (a, b) => store.index.list(a)!.name.compareTo(store.index.list(b)!.name),
    );
  }
}

/// "TrailerSaver" → "TS", "steam-drm-check" → "SDC", "Calm Tasks" → "CT".
String projectInitials(String name) {
  final parts = name
      .replaceAllMapped(RegExp(r'([a-z])([A-Z])'), (m) => '${m[1]} ${m[2]}')
      .split(RegExp(r'[\s_\-]+'))
      .where((p) => p.isNotEmpty)
      .toList();
  if (parts.isEmpty) return '?';
  if (parts.length == 1) {
    final p = parts.single;
    return p.substring(0, p.length < 2 ? p.length : 2).toUpperCase();
  }
  return parts.take(3).map((p) => p[0].toUpperCase()).join();
}

/// One build for the strip: its number, how it went, how long it took.
class BuildDot {
  const BuildDot(this.build, this.took, {this.verdict, this.failed = false});
  final int build;
  final Duration? took;
  final Verdict? verdict;
  final bool failed;
}

/// The project's recent main builds, oldest first (at most [max]).
List<BuildDot> buildDots(TaskStore store, int listId, {int max = 16}) {
  final snap = VibeSync.of(store).snapshotOf(listId);
  final run = TestRun.forProject(store, listId);
  final own = VibeSync.of(store).repoOf(listId) == ownRepo;
  final verdicts = own ? TestRun.of(store).buildVerdicts : run.buildVerdicts;
  final runs = [
    for (final r in snap?.runs ?? const <RunInfo>[])
      if (r.isMain && r.done) r,
  ]..sort((a, b) => a.number.compareTo(b.number));
  final last = runs.length > max ? runs.sublist(runs.length - max) : runs;
  return [
    for (final r in last)
      BuildDot(
        r.number,
        r.took,
        verdict: verdicts[r.number]?.verdict,
        failed: !r.ok,
      ),
  ];
}

/// When the project's newest main build finished.
DateTime? buildDotsLast(TaskStore store, int listId) {
  final runs = [
    for (final r
        in VibeSync.of(store).snapshotOf(listId)?.runs ?? const <RunInfo>[])
      if (r.isMain && r.done) r,
  ]..sort((a, b) => b.number.compareTo(a.number));
  final r = runs.firstOrNull;
  return (r?.updated ?? r?.started)?.toLocal();
}
