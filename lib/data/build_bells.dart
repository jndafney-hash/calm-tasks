import 'dart:async';
import 'dart:convert';

import '../core/build_progress.dart';
import '../core/vibe.dart';
import '../platform/notifications.dart';
import 'notify_links.dart';
import 'task_store.dart';

/// Build bells (build 263): ring the 🔔 on a build and your phone gets a
/// notification when it finishes. The app checks while it syncs; Android
/// also checks in the background (BuildBell.kt) about every 15 minutes.
class BuildBell {
  const BuildBell(this.repo, this.build, this.name, {this.auto = ''});
  final String repo;
  final int build;
  final String name;

  /// Set by the app's own settings: 'last' (the newest planned build) or
  /// 'each' (every build). Empty = you rang it.
  final String auto;

  Map<String, Object?> toJson() => {
    'r': repo,
    'b': build,
    'n': name,
    if (auto.isNotEmpty) 'a': auto,
  };

  static BuildBell? fromJson(Object? j) {
    if (j is! Map) return null;
    final r = j['r'], b = j['b'];
    if (r is! String || !r.contains('/') || b is! num) return null;
    return BuildBell(
      r,
      b.toInt(),
      (j['n'] as String?) ?? r,
      auto: (j['a'] as String?) ?? '',
    );
  }

  /// Same id the Android side uses, so a build never notifies twice.
  int get notifyId {
    var h = 0;
    for (final c in repo.codeUnits) {
      h = (h * 31 + c) & 0xFFFFFFFF;
    }
    final signed = h >= 0x80000000 ? h - 0x100000000 : h;
    return 7300000 + ((signed * 31 + build) & 0xFFFF);
  }
}

const _key = 'vibe.bells';
const _muteKey = 'vibe.bells.off';

Set<String> _muted(TaskStore store) {
  try {
    final j = jsonDecode(store.pref(_muteKey) ?? '[]');
    return {if (j is List) ...j.whereType<String>()};
  } catch (_) {
    return {};
  }
}

List<BuildBell> bellsOf(TaskStore store) {
  try {
    final j = jsonDecode(store.pref(_key) ?? '[]');
    return [
      if (j is List)
        for (final e in j) ?BuildBell.fromJson(e),
    ];
  } catch (_) {
    return const [];
  }
}

bool hasBell(TaskStore store, String repo, int build) =>
    bellsOf(store).any((b) => b.repo == repo && b.build == build);

/// What an app notifies you about (build 263), per app.
class AppNotify {
  const AppNotify({
    this.last = true,
    this.each = false,
    this.ready = false,
    this.question = true,
    this.failed = true,
  });

  /// The newest planned build is done: everything you asked for is in.
  final bool last;
  final bool each;
  final bool ready;
  final bool question;
  final bool failed;

  static AppNotify of(TaskStore store, int listId) {
    try {
      final j = jsonDecode(store.pref('vibe.notify.$listId') ?? '{}');
      if (j is! Map) return const AppNotify();
      bool g(String k, bool d) => j[k] is bool ? j[k] as bool : d;
      return AppNotify(
        last: g('last', true),
        each: g('each', false),
        ready: g('ready', false),
        question: g('question', true),
        failed: g('failed', true),
      );
    } catch (_) {
      return const AppNotify();
    }
  }

  AppNotify copyWith({
    bool? last,
    bool? each,
    bool? ready,
    bool? question,
    bool? failed,
  }) => AppNotify(
    last: last ?? this.last,
    each: each ?? this.each,
    ready: ready ?? this.ready,
    question: question ?? this.question,
    failed: failed ?? this.failed,
  );

  Future<void> save(TaskStore store, int listId) => store.setPref(
    'vibe.notify.$listId',
    jsonEncode({
      'last': last,
      'each': each,
      'ready': ready,
      'question': question,
      'failed': failed,
    }),
  );
}

/// Keeps the automatic bells in line with each app's settings and plan:
/// one on the newest planned (or building) build when "last" is on, one on
/// every build on its way when "each" is on. Done ones ring as usual.
Future<void> placeAutoBells(
  TaskStore store,
  Iterable<(int, String, String, VibeSnapshot?)> apps,
) async {
  final all = bellsOf(store);
  final keep = [
    for (final b in all)
      if (b.auto.isEmpty) b,
  ];
  final ringing = {for (final b in all) (b.repo, b.build, b.auto)};
  final next = <BuildBell>[...keep];
  final muted = _muted(store);
  bool allowed(String repo, int b) =>
      !muted.contains('$repo#$b') &&
      !keep.any((k) => k.repo == repo && k.build == b);
  for (final (id, repo, name, snap) in apps) {
    if (snap == null) continue;
    final n = AppNotify.of(store, id);
    final waiting = <int>{
      for (final c in comingBuilds(snap)) c.build,
      for (final r in snap.runs)
        if (r.isMain && !r.done) r.number,
    };
    if (waiting.isEmpty) {
      // Keep a bell that's waiting on its build to show as done.
      for (final b in all) {
        if (b.repo == repo && b.auto.isNotEmpty) next.add(b);
      }
      continue;
    }
    final newest = waiting.reduce((a, b) => a > b ? a : b);
    if (n.last && allowed(repo, newest)) {
      next.add(BuildBell(repo, newest, name, auto: 'last'));
    }
    if (n.each) {
      for (final r in snap.runs) {
        if (r.isMain &&
            !r.done &&
            r.number != newest &&
            allowed(repo, r.number)) {
          next.add(BuildBell(repo, r.number, name, auto: 'each'));
        }
      }
    }
  }
  final now = {for (final b in next) (b.repo, b.build, b.auto)};
  if (now.length == ringing.length && now.containsAll(ringing)) return;
  await _save(store, next);
}

Future<void> _save(TaskStore store, List<BuildBell> bells) async {
  final json = jsonEncode([for (final b in bells) b.toJson()]);
  await store.setPref(_key, json);
  unawaited(Notifications.setBells(json));
}

/// Turns the bell for [build] on or off; true if it's on now.
Future<bool> toggleBell(
  TaskStore store,
  String repo,
  int build,
  String name,
) async {
  final all = bellsOf(store);
  final on = all.any((b) => b.repo == repo && b.build == build);
  final muted = _muted(store);
  if (on) {
    // Turning off one the settings rang: it stays off for that build.
    if (all.any((b) => b.repo == repo && b.build == build && b.auto != '')) {
      muted.add('$repo#$build');
      await store.setPref(_muteKey, jsonEncode(muted.toList()));
    }
    all.removeWhere((b) => b.repo == repo && b.build == build);
  } else {
    if (muted.remove('$repo#$build')) {
      await store.setPref(_muteKey, jsonEncode(muted.toList()));
    }
    all.add(BuildBell(repo, build, name));
    unawaited(Notifications.request().then<void>((_) {}, onError: (_) {}));
  }
  await _save(store, all);
  return !on;
}

/// After a sync: bells whose build finished notify and go. Bells the
/// background check already rang (gone from its list) just go.
Future<void> ringBells(
  TaskStore store,
  VibeSnapshot? Function(String repo) snapOf, {
  Future<bool> Function(String, String, int)? notify,
}) async {
  final all = bellsOf(store);
  if (all.isEmpty) return;
  final native = await Notifications.bells();
  final left = <BuildBell>[];
  var changed = false;
  for (final b in all) {
    if (native != null &&
        !native.any((n) => n.repo == b.repo && n.build == b.build)) {
      changed = true; // Rung in the background already.
      continue;
    }
    final runs = snapOf(b.repo)?.runs ?? const <RunInfo>[];
    final run = runs
        .where((r) => r.number == b.build && r.done && r.isMain)
        .firstOrNull;
    if (run == null) {
      left.add(b);
      continue;
    }
    changed = true;
    final ok = run.conclusion == 'success';
    final link = ok
        ? vibeBuildLink(b.repo, b.build)
        : vibeFailLink(b.repo, b.build);
    unawaited(
      (notify ?? (t, x, id) => _post(t, x, id, link))(
        ok
            ? b.auto == 'last'
                  ? '✅ ${b.name} ${b.build} is done: all planned builds are in'
                  : '✅ ${b.name} ${b.build} is done'
            : '❌ ${b.name} ${b.build} failed',
        ok
            ? "Update or test it when you're ready."
            : 'Open Calm Tasks to tell Claude.',
        b.notifyId,
      ).then<void>((_) {}, onError: (_) {}),
    );
  }
  if (changed) await _save(store, left);
}

Future<bool> _post(String title, String text, int id, String link) =>
    Notifications.post(title, text, id: id, open: link);
