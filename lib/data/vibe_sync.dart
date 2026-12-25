import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';

import '../core/build_history.dart';
import '../core/build_progress.dart';
import '../core/models.dart';
import '../core/update_info.dart';
import '../core/testrun.dart';
import '../core/trash.dart';
import '../core/vibe.dart';
import '../platform/file_vault.dart';
import '../platform/notifications.dart';
import 'notify_links.dart';
import 'build_bells.dart';
import 'project_extras.dart';
import 'task_store.dart';
import '../platform/ai_key.dart';

/// A GET: (status code, body bytes). Status 0 = couldn't reach it.
typedef VibeGet = Future<(int, List<int>)> Function(Uri uri);

/// This app's own repo: its "tested" build is the one installed.
const ownRepo = 'jndafney-hash/calm-tasks';

/// Keeps vibe code projects in step with GitHub (public data only; no
/// login, nothing about you is sent, just the repo names you see on
/// GitHub). Runs when Today opens or you pull to refresh, at most every
/// 15 minutes. Unsigned GitHub API calls are limited (60 an hour), so
/// each sync makes one call for your repos plus two per repo pushed in
/// the last 30 days; the rest are plain file downloads.
///
/// Prefs: `vibe.user`, `vibe.off`, `vibe.links` {repo: listId},
/// `vibe.ignored` [repo], `vibe.folder`, `vibe.snap.<id>`,
/// `vibe.tested.<id>`, `vibe.session.<id>`, `vibe.logo_tried.<id>`,
/// `vibe.at`.
class VibeSync {
  VibeSync(this.store, {VibeGet? get, this.build = appBuild})
    : _get = get ?? _httpGet;

  final TaskStore store;
  final VibeGet _get;
  final int build;

  static final _forStore = Expando<VibeSync>();
  static VibeSync of(TaskStore store) => _forStore[store] ??= VibeSync(store);

  @visibleForTesting
  static void use(TaskStore store, VibeSync s) => _forStore[store] = s;

  /// Tests: no network (a test turns it on with its own [VibeGet]).
  static bool enabled = !Platform.environment.containsKey('FLUTTER_TEST');

  /// The GitHub account whose public repos become projects.
  String get user => (store.pref('vibe.user') ?? '').trim().isEmpty
      ? ownRepo.split('/').first
      : store.pref('vibe.user')!.trim();
  Future<void> setUser(String u) => store.setPref('vibe.user', u.trim());

  bool get on => store.pref('vibe.off') != '1';
  Future<void> setOn(bool v) => store.setPref('vibe.off', v ? '' : '1');

  DateTime? get lastSync => DateTime.tryParse(store.pref('vibe.at') ?? '');

  Map<String, int> get links {
    try {
      final j = jsonDecode(store.pref('vibe.links') ?? '{}');
      return {
        if (j is Map)
          for (final e in j.entries)
            if (e.value is num) '${e.key}': (e.value as num).toInt(),
      };
    } catch (_) {
      return {};
    }
  }

  Set<String> get ignored {
    try {
      final j = jsonDecode(store.pref('vibe.ignored') ?? '[]');
      return {if (j is List) ...j.map((e) => '$e')};
    } catch (_) {
      return {};
    }
  }

  Future<void> _saveLinks(Map<String, int> l) =>
      store.setPref('vibe.links', jsonEncode(l));
  Future<void> _saveIgnored(Set<String> s) =>
      store.setPref('vibe.ignored', jsonEncode(s.toList()..sort()));

  /// The repo a project follows, if any.
  String? repoOf(int listId) {
    for (final e in links.entries) {
      if (e.value == listId) return e.key;
    }
    return null;
  }

  /// Link (or with null, unlink and stop adding) a project's repo.
  Future<void> link(int listId, String? repo) async {
    final l = links..removeWhere((_, v) => v == listId);
    final ig = ignored;
    final old = repoOf(listId);
    if (old != null && repo == null) ig.add(old);
    if (repo != null && repo.contains('/')) {
      l[repo.trim()] = listId;
      ig.remove(repo.trim());
    }
    await _saveLinks(l);
    await _saveIgnored(ig);
    if (repo == null) await store.setPref('vibe.snap.$listId', '');
  }

  /// Parsed once per saved value (it's read on every redraw).
  VibeSnapshot? snapshotOf(int listId) {
    final raw = store.pref('vibe.snap.$listId');
    final hit = _snaps[listId];
    if (hit != null && identical(hit.$1, raw)) return hit.$2;
    final s = VibeSnapshot.parse(raw);
    _snaps[listId] = (raw, s);
    return s;
  }

  final _snaps = <int, (String?, VibeSnapshot?)>{};

  /// The newest build you tried (or, for this app, have installed).
  int testedOf(int listId) {
    final t = int.tryParse(store.pref('vibe.tested.$listId') ?? '') ?? 0;
    // Calm Tasks too (build 221): a build counts as tried once you say
    // how it went, same as any project, not just because it's installed.
    return t;
  }

  Future<void> markTested(int listId, int build) async {
    await store.setPref('vibe.tested.$listId', '$build');
    await writeWidget();
  }

  /// Builds whose test you dismissed (build 239), pref
  /// `vibe.dismissed.<id>`: shown as Dismissed in the changelog.
  Set<int> dismissedOf(int listId) => {
    for (final s in (store.pref('vibe.dismissed.$listId') ?? '').split(','))
      ?int.tryParse(s),
  };

  /// Gets rid of a build's "ready to test" box: counts it as tried (so
  /// the project goes back to its normal status) and puts it in the
  /// Trash can, which can bring it back. Returns the build you were on
  /// before, for Undo.
  Future<int> dismissBuild(int listId, int build) async {
    final before = testedOf(listId);
    await markTested(listId, build);
    await store.setPref(
      'vibe.dismissed.$listId',
      ({...dismissedOf(listId), build}.toList()..sort()).join(','),
    );
    await store.putInTrash(
      TrashItem(
        key: 'buildtest:$listId:$build',
        kind: 'buildtest',
        section: TrashSection.testRun,
        title: 'Build $build test',
        detail: store.index.list(listId)?.name ?? '',
        at: store.now,
        data: {'list': listId, 'build': build, 'before': before},
      ),
    );
    return before;
  }

  /// Undo / Restore: the ready box comes back.
  Future<void> undismissBuild(int listId, int build, int before) async {
    if (testedOf(listId) == build) {
      await store.setPref('vibe.tested.$listId', before > 0 ? '$before' : '');
      await writeWidget();
    }
    await store.setPref(
      'vibe.dismissed.$listId',
      (dismissedOf(listId)..remove(build)).join(','),
    );
    await store.dropTrash('buildtest:$listId:$build');
  }

  /// Builds that came out, newest first: (project, build, when). Pref
  /// `vibe.shipped`, last 200. Shown in the day summary.
  List<(int, int, DateTime)> get shipped {
    try {
      final j = jsonDecode(store.pref('vibe.shipped') ?? '[]');
      return [
        if (j is List)
          for (final e in j)
            if (e is Map &&
                e['p'] is num &&
                e['b'] is num &&
                DateTime.tryParse('${e['at']}') != null)
              (
                (e['p'] as num).toInt(),
                (e['b'] as num).toInt(),
                DateTime.parse('${e['at']}'),
              ),
      ];
    } catch (_) {
      return const [];
    }
  }

  Future<void> _noteShipped(int id, int build) => store.setPref(
    'vibe.shipped',
    jsonEncode([
      {'p': id, 'b': build, 'at': store.now.toIso8601String()},
      for (final (p, b, at) in shipped.take(199))
        {'p': p, 'b': b, 'at': at.toIso8601String()},
    ]),
  );

  // Per-project ideas, sent to Claude like Test Run batches.

  Set<String> _sentIds(int id) {
    try {
      final j = jsonDecode(store.pref('vibe.sentids.$id') ?? '[]');
      return {if (j is List) ...j.map((e) => '$e')};
    } catch (_) {
      return {};
    }
  }

  /// The project's ideas not sent to Claude yet.
  List<ProjectEntry> unsentIdeas(int id) {
    final sent = _sentIds(id);
    return [
      for (final e in ProjectExtras(store, id).entries('ideas'))
        if (!sent.contains(e.id)) e,
    ];
  }

  /// Sends, newest first: (when, how many ideas).
  List<(DateTime, int)> sendsOf(int id) {
    try {
      final j = jsonDecode(store.pref('vibe.sends.$id') ?? '[]');
      return [
        if (j is List)
          for (final e in j)
            if (e is Map && DateTime.tryParse('${e['at']}') != null)
              (DateTime.parse('${e['at']}'), (e['n'] as num?)?.toInt() ?? 0),
      ];
    } catch (_) {
      return const [];
    }
  }

  /// The message for Claude: the ideas as you wrote them, numbered.
  String ideasReport(int id) {
    final l = store.index.list(id);
    final tested = testedOf(id);
    final b = StringBuffer(
      '${l?.name ?? 'Project'}'
      '${tested > 0 ? " (I'm on build $tested)" : ''}\n',
    );
    final repo = repoOf(id);
    if (repo != null) b.writeln('Repo: $repo');
    b.writeln('\nNew ideas:');
    for (final (i, e) in unsentIdeas(id).indexed) {
      b.writeln('\n${i + 1}. ${e.text.trim()}');
      if (e.detail.trim().isNotEmpty) b.writeln('   ${e.detail.trim()}');
      if (e.files.isNotEmpty) {
        b.writeln(
          '   Files: ${e.files.map((f) => f.split('/').last).join(', ')}',
        );
      }
      b.writeln('   ref vibe:$id:${e.id}');
    }
    return b.toString().trimRight();
  }

  /// Notes the unsent ideas as sent (and when, for the Sent log).
  Future<void> markIdeasSent(int id) async {
    final ideas = unsentIdeas(id);
    if (ideas.isEmpty) return;
    await store.setPref(
      'vibe.sentids.$id',
      jsonEncode([..._sentIds(id), ...ideas.map((e) => e.id)]),
    );
    await store.setPref(
      'vibe.sends.$id',
      jsonEncode([
        {'at': store.now.toIso8601String(), 'n': ideas.length},
        for (final (at, n) in sendsOf(id).take(49))
          {'at': at.toIso8601String(), 'n': n},
      ]),
    );
  }

  /// The home screen widget's rows (pref `vibe_widget`): stuck first.
  Future<void> writeWidget() async {
    final rows = <(int, Map<String, Object?>)>[];
    for (final e in links.entries) {
      final l = store.index.list(e.value);
      if (l == null || l.archived) continue;
      final h = ProjectExtras(store, l.id).status;
      final v = stateOf(l.id);
      final rank = switch (h.status) {
        ProjectStatus.red => 0,
        ProjectStatus.yellow => 1,
        ProjectStatus.green => 2,
      };
      rows.add((
        rank,
        {
          'id': l.id,
          'n': l.name,
          's': h.status.name,
          't': h.reason.isNotEmpty
              ? h.reason
              : (v != null && v.text.isNotEmpty)
              ? v.text
              : 'Moving',
        },
      ));
    }
    rows.sort((a, b) => a.$1.compareTo(b.$1));
    await store.setPref(
      'vibe_widget',
      jsonEncode([for (final r in rows.take(4)) r.$2]),
    );
  }

  /// A notification once per new question from Claude (pref
  /// `vibe.asked.<id>` = the question it was about).
  Future<void> noticeQuestions({
    Future<bool> Function(String, String)? notify,
  }) async {
    for (final id in links.values) {
      final l = store.index.list(id);
      if (l == null || l.archived) continue;
      final st = stateOf(id);
      final wants = AppNotify.of(store, id);
      final repo = repoOf(id);
      // Build 334: the notification opens the exact place it's about.
      Future<bool> post(String title, String text, [String? open]) =>
          notify != null
          ? notify(title, text)
          : Notifications.post(title, text, open: repo == null ? null : open);
      // Ready to test / failed (build 263, per app's settings): once per
      // build.
      for (final (kind, on, pref, title) in [
        (VibeKind.ready, wants.ready, 'vibe.readynote.$id', 'is ready to test'),
        (VibeKind.failed, wants.failed, 'vibe.failnote.$id', 'failed'),
      ]) {
        if (st?.kind != kind || st!.build <= 0) continue;
        final seen = store.pref(pref);
        if (seen == '${st.build}') continue;
        await store.setQuietPref(pref, '${st.build}');
        // The first look after updating only notes where things are.
        if (!on || seen == null) continue;
        unawaited(
          post(
            '${kind == VibeKind.failed ? '❌' : '🧪'} ${l.name} ${st.build} $title',
            kind == VibeKind.failed
                ? 'Open Calm Tasks to tell Claude.'
                : 'Test it when you have a minute.',
            repo == null
                ? null
                : kind == VibeKind.failed
                ? vibeFailLink(repo, st.build)
                : vibeTestLink(repo, st.build),
          ).then<void>((_) {}, onError: (_) {}),
        );
      }
      final k = 'vibe.asked.$id';
      if (st?.kind != VibeKind.question) {
        if (store.pref(k) != null) await store.setQuietPref(k, '');
        continue;
      }
      if (store.pref(k) == st!.text) continue;
      await store.setQuietPref(k, st.text);
      if (!wants.question) continue;
      // Not awaited: a sync never waits on the notification service.
      // No notifications here: the blue hand on Today still shows.
      unawaited(
        post(
          '${l.name} needs you',
          'Claude asked: ${st.text}',
          repo == null ? null : vibeQuestionLink(repo),
        ).then<void>((_) {}, onError: (_) {}),
      );
    }
    // Build bells (build 263): builds you rang, and each app's automatic
    // ones (newest planned build, every build), notify when they finish.
    await placeAutoBells(store, [
      for (final e in links.entries)
        if (store.index.list(e.value) case final l? when !l.archived)
          (e.value, e.key, l.name, snapshotOf(e.value)),
    ]);
    await ringBells(store, _snapForRepo);
  }

  VibeSnapshot? _snapForRepo(String repo) =>
      links[repo] == null ? null : snapshotOf(links[repo]!);

  /// What the project needs now; null if it isn't a vibe project.
  VibeState? stateOf(int listId) {
    var s = snapshotOf(listId);
    if (s == null || repoOf(listId) == null) return null;
    // Build 318: a question you went to answer stops showing (Claude may
    // take a while to update its note); a new question shows again.
    final n = s.note;
    if (n != null &&
        n.asks &&
        n.question.trim() == (store.pref('vibe.answered.$listId') ?? '')) {
      s = VibeSnapshot(
        repo: s.repo,
        note: VibeNote(
          state: 'working',
          build: n.build,
          session: n.session,
          updated: n.updated,
          coming: n.coming,
          renders: n.renders,
        ),
        runs: s.runs,
        release: s.release,
        at: s.at,
        commitDays: s.commitDays,
      );
    }
    final w = waitingRenders(listId);
    return vibeState(
      s,
      tested: testedOf(listId),
      now: store.now,
      renders: w.length,
      renderTitle: w.isEmpty ? '' : w.first.title,
    );
  }

  /// You went to answer Claude's question (Answer in Claude).
  Future<void> markAnswered(int listId) async {
    final q = snapshotOf(listId)?.note;
    if (q == null || !q.asks) return;
    await store.setPref('vibe.answered.$listId', q.question.trim());
    await _noteDecision(listId, q.question.trim());
    await writeWidget();
  }

  /// Build 349: questions you went to answer, newest first (with the
  /// answered renders, the Decisions view). Pref `vibe.decisions`, 100.
  List<({int listId, String question, DateTime at})> get questionDecisions {
    try {
      final l = jsonDecode(store.pref('vibe.decisions') ?? '[]');
      return [
        if (l is List)
          for (final e in l)
            if (e is Map && e['l'] is int && e['q'] is String && e['t'] is int)
              (
                listId: e['l'] as int,
                question: e['q'] as String,
                at: DateTime.fromMillisecondsSinceEpoch(e['t'] as int),
              ),
      ];
    } on Object {
      return const [];
    }
  }

  Future<void> _noteDecision(int listId, String q) async {
    final had = questionDecisions;
    if (had.isNotEmpty &&
        had.first.listId == listId &&
        had.first.question == q) {
      return;
    }
    await store.setPref(
      'vibe.decisions',
      jsonEncode([
        {'l': listId, 'q': q, 't': store.now.millisecondsSinceEpoch},
        for (final d in had.take(99))
          {'l': d.listId, 'q': d.question, 't': d.at.millisecondsSinceEpoch},
      ]),
    );
  }

  // ---- Build 318: renders to review ----

  /// Every render this project listed (newest first), with your answers.
  /// Pref `vibe.renders.<id>`; parsed once per saved value.
  List<VibeRender> rendersOf(int listId) {
    final raw = store.pref('vibe.renders.$listId');
    final hit = _renders[listId];
    if (hit != null && identical(hit.$1, raw)) return hit.$2;
    final r = decodeRenders(raw);
    _renders[listId] = (raw, r);
    return r;
  }

  final _renders = <int, (String?, List<VibeRender>)>{};

  List<VibeRender> waitingRenders(int listId) => [
    for (final r in rendersOf(listId))
      if (r.waiting) r,
  ];

  /// Your answer, kept with the render (it then shows under Answered).
  Future<void> answerRender(
    int listId,
    String id, {
    int pick = -1,
    String notes = '',
    String good = '',
    String bad = '',
    List<int> mix = const [],
    bool none = false,
  }) => _saveRenders(listId, [
    for (final r in rendersOf(listId))
      r.id == id
          ? r.copyWith(
              pick: pick,
              notes: notes.trim(),
              good: good.trim(),
              bad: bad.trim(),
              mix: mix,
              none: none,
              answered: store.now,
              reopened: false,
            )
          : r,
  ]);

  /// Build 328: "Republish" an answered render: back under Waiting.
  Future<void> reopenRender(int listId, String id) => _saveRenders(listId, [
    for (final r in rendersOf(listId)) r.id == id ? r.reopen() : r,
  ]);

  Future<void> _saveRenders(int listId, List<VibeRender> rs) async {
    final raw = encodeRenders(rs);
    if (raw == store.pref('vibe.renders.$listId')) return;
    await store.setPref('vibe.renders.$listId', raw);
    await writeWidget();
  }

  /// Takes the renders the status notes list now ([read]: branch → its
  /// note, every branch read this round). New ones: picture saved and a
  /// notification. Nothing read (offline): nothing changes.
  Future<void> _takeRenders(int listId, List<(String, VibeNote)> read) async {
    if (read.isEmpty) return;
    final fresh = <VibeRender>[];
    // Newest note first, so its copy of a render wins.
    final notes = [...read]
      ..sort(
        (a, b) => (b.$2.updated ?? DateTime(0)).compareTo(
          a.$2.updated ?? DateTime(0),
        ),
      );
    for (final (branch, n) in notes) {
      for (final r in n.renders) {
        if (fresh.any((f) => f.id == r.id)) continue;
        fresh.add(r.copyWith(branch: branch));
      }
    }
    final first = store.pref('vibe.renders.$listId') == null;
    final (all, added) = mergeRenders(rendersOf(listId), fresh);
    await _saveRenders(listId, all);
    for (final r in added) {
      unawaited(renderFile(listId, r.id));
    }
    final l = store.index.list(listId);
    if (first || added.isEmpty || l == null) return;
    if (!AppNotify.of(store, listId).question) return;
    final r = added.first;
    unawaited(
      Notifications.post(
        '🖼️ ${l.name}: ${added.length == 1 ? 'a render' : '${added.length} renders'} to review',
        r.options.length > 1
            ? '${r.title} · ${r.options.length} options to pick from'
            : r.title,
        open: switch (repoOf(listId)) {
          final repo? => vibeRenderLink(repo, r.id),
          null => null,
        },
      ).then<void>((_) {}, onError: (_) {}),
    );
  }

  final _fetching = <String, Future<String?>>{};

  /// The render's picture on this phone, fetched once (null if it can't
  /// be had right now).
  Future<String?> renderFile(int listId, String id) {
    final key = '$listId/$id';
    return _fetching[key] ??= () async {
      try {
        final r = rendersOf(listId).where((x) => x.id == id).firstOrNull;
        final repo = repoOf(listId);
        if (r == null || repo == null) return null;
        if (r.file.isNotEmpty && await File(r.file).exists()) return r.file;
        final uri = r.imageUri(repo);
        if (uri == null) return null;
        final (c, b) = await _get(uri);
        if (c != 200 || !_isPicture(b)) return null;
        final path = await saveRender(id, r.image.split('.').last, b);
        if (path == null) return null;
        await _saveRenders(listId, [
          for (final x in rendersOf(listId))
            x.id == id ? x.copyWith(file: path) : x,
        ]);
        return path;
      } finally {
        _fetching.remove(key);
      }
    }();
  }

  /// Saves a render's picture; tests replace it.
  Future<String?> Function(String id, String ext, List<int> bytes) saveRender =
      _saveRenderFile;

  static Future<String?> _saveRenderFile(
    String id,
    String ext,
    List<int> bytes,
  ) async {
    try {
      return await FileVault().storeBytes('renders', '$id.$ext', bytes);
    } catch (_) {
      return null;
    }
  }

  /// PNG, JPEG or WebP.
  static bool _isPicture(List<int> b) =>
      _isPng(b) ||
      (b.length > 3 && b[0] == 0xFF && b[1] == 0xD8) ||
      (b.length > 12 &&
          b[0] == 0x52 &&
          b[1] == 0x49 &&
          b[8] == 0x57 &&
          b[9] == 0x45);

  /// The Claude chat to continue: your saved link, else the newest one
  /// Claude put in the status file.
  String sessionOf(int listId) {
    final mine = store.pref('vibe.session.$listId') ?? '';
    if (mine.isNotEmpty) return mine;
    return snapshotOf(listId)?.note?.session ?? '';
  }

  Future<void> setSession(int listId, String url) =>
      store.setPref('vibe.session.$listId', url.trim());

  Future<void>? _running;

  /// Brings everything up to date. [force]: even if it ran lately.
  Future<void> sync({bool force = false}) {
    if (!enabled || !on) return Future.value();
    final last = lastSync;
    if (!force &&
        last != null &&
        store.now.difference(last) < const Duration(minutes: 15)) {
      return Future.value();
    }
    return _running ??= _sync().whenComplete(() => _running = null);
  }

  Future<void> _sync() async {
    await loadKey();
    await store.setPref('vibe.at', store.now.toIso8601String());
    final (code, body) = await _get(
      Uri.parse(
        'https://api.github.com/users/${Uri.encodeComponent(user)}/repos'
        '?per_page=100&sort=pushed',
      ),
    );
    if (code != 200) return;
    final repos = parseRepos(utf8.decode(body, allowMalformed: true));
    final l = links;
    final ig = ignored;
    // Deleted projects: don't bring them back.
    for (final e in l.entries.toList()) {
      if (store.index.list(e.value) == null) {
        l.remove(e.key);
        ig.add(e.key);
      }
    }
    // This app's own repo goes on your "Calm" project, so it gets the
    // same panel as your other apps (build 213; it had been matched by
    // exact name only, and "Calm" isn't "Calm Tasks").
    if (store.pref('vibe.own.linked') != '1' &&
        repos.any((r) => r.fullName == ownRepo)) {
      final mine = _sameName('calm-tasks');
      if (mine != null && l[ownRepo] != mine) {
        l.removeWhere((_, v) => v == mine);
        l[ownRepo] = mine;
        ig.remove(ownRepo);
      }
      if (mine != null) await store.setQuietPref('vibe.own.linked', '1');
    }
    for (final r in repos) {
      if (l.containsKey(r.fullName) || ig.contains(r.fullName)) continue;
      l[r.fullName] = await _projectFor(r);
    }
    await _saveLinks(l);
    await _saveIgnored(ig);
    final since = store.now.subtract(const Duration(days: 30));
    for (final r in repos) {
      final id = l[r.fullName];
      if (id == null) continue;
      await _logo(id, r);
      final old = snapshotOf(id);
      final fresh = r.pushed == null || r.pushed!.isAfter(since) || old == null;
      if (!fresh) continue;
      await _refresh(id, r);
    }
    await writeWidget();
    await noticeQuestions();
  }

  /// Just the CI runs (one request), for the live build bar. False if
  /// GitHub couldn't be reached.
  Future<bool> refreshRuns(int listId) async {
    if (!enabled) return false;
    final repo = repoOf(listId);
    final old = snapshotOf(listId);
    if (repo == null || old == null) return false;
    final (c, b) = await _get(
      Uri.parse('https://api.github.com/repos/$repo/actions/runs?per_page=30'),
    );
    if (c != 200) return false;
    final runs = parseRuns(utf8.decode(b, allowMalformed: true));
    if (runs.isEmpty) return false;
    await store.setQuietPref(runsAtKey(listId), store.now.toIso8601String());
    final snap = VibeSnapshot(
      repo: old.repo,
      note: old.note,
      runs: runs,
      release: old.release,
      at: old.at,
      commitDays: old.commitDays,
    );
    await store.setPref('vibe.snap.$listId', jsonEncode(snap.toJson()));
    await _remember(listId, runs);
    return true;
  }

  /// Build 372: when this project's CI runs were last read from GitHub.
  static String runsAtKey(int id) => 'vibe.runsAt.$id';
  DateTime? runsAt(int id) =>
      DateTime.tryParse(store.pref(runsAtKey(id)) ?? '');

  Timer? _live;
  int _ticks = 0;

  /// Live mode (build 229): while the app is on screen, projects with
  /// something going on (working, building, a question, a build to test,
  /// a failure) are checked every 30 s; the rest every 5 minutes. Status
  /// notes and runs are asked with ETags, so unchanged answers are free.
  void startLive() {
    if (!enabled || !on || _live != null) return;
    _live = Timer.periodic(const Duration(seconds: 30), (_) => liveTick());
  }

  void stopLive() {
    _live?.cancel();
    _live = null;
  }

  bool get live => _live != null;

  /// Something's going on: worth checking every 30 s.
  bool isBusy(int id) {
    final st = stateOf(id);
    if (st == null) return false;
    if (st.kind != VibeKind.quiet) return true;
    final u = snapshotOf(id)?.note?.updated;
    return u != null && store.now.difference(u) < const Duration(hours: 3);
  }

  Future<void>? _ticking;

  /// One round of live checks.
  Future<void> liveTick() => _ticking ??= () async {
    try {
      await loadKey();
      _ticks++;
      for (final id in links.values) {
        final l = store.index.list(id);
        if (l == null || l.archived) continue;
        // Running low on GitHub calls this hour: every 5 minutes only.
        final low = (rateLeft ?? 60) < (githubKey == null ? 15 : 200);
        if ((isBusy(id) && !low) || _ticks % 10 == 0) await liveCheck(id);
      }
      await noticeQuestions();
    } finally {
      _ticking = null;
    }
  }();

  /// Quick check of one project: its runs and status notes (ETag'd API
  /// calls), and the release every few rounds. A new release does the
  /// full refresh (cases, changelog, logo).
  Future<void> liveCheck(int id) async {
    final repo = repoOf(id);
    final old = snapshotOf(id);
    if (repo == null || old == null) return;
    final (rc, rb) = await _get(
      Uri.parse('https://api.github.com/repos/$repo/actions/runs?per_page=30'),
    );
    final runs = rc == 200
        ? parseRuns(utf8.decode(rb, allowMalformed: true))
        : old.runs;
    if (rc == 200) {
      await store.setQuietPref(runsAtKey(id), store.now.toIso8601String());
    }
    final branches = {
      ...(store.pref('vibe.branches.$id') ?? '')
          .split(',')
          .where((b) => b.isNotEmpty),
      if (runs.isNotEmpty && runs.first.branch.isNotEmpty) runs.first.branch,
    };
    final notes = <VibeNote?>[];
    final read = <(String, VibeNote)>[];
    // Build 243: out of (or low on) GitHub API calls, or the API said
    // no: read the files straight off GitHub's file host, which has no
    // hourly limit, so the status never gets stuck.
    // Build 372: always from the file host now, so GitHub's hourly API
    // calls are kept for the build runs (the part that went stale).
    for (final b in branches) {
      final (c, body) = await _get(
        Uri.parse(
          'https://raw.githubusercontent.com/$repo/$b/.calm/status.json'
          '?v=${store.now.millisecondsSinceEpoch ~/ 60000}',
        ),
      );
      if (c == 200) {
        final n = VibeNote.parse(utf8.decode(body, allowMalformed: true));
        notes.add(n);
        if (n != null) read.add((b, n));
      }
    }
    await _takeRenders(id, read);
    // A build finishing (or every few rounds): has a release come out?
    final finished = runs.any(
      (r) =>
          r.isMain &&
          r.done &&
          !old.runs.any((o) => o.number == r.number && o.done),
    );
    var newRelease = old.release;
    if (finished || _ticks % 4 == 0) {
      var release = 0;
      for (final path in [
        'releases/download/latest/version.json',
        'releases/latest/download/version.json',
      ]) {
        final (c, body) = await _get(
          Uri.parse('https://github.com/$repo/$path'),
        );
        if (c == 200) {
          release = releaseBuild(utf8.decode(body, allowMalformed: true));
          if (release > 0) break;
        }
      }
      if (release > old.release) {
        // The full refresh needs the API; if that's out, still keep the
        // new build number (build 243: it used to be dropped, so the
        // card stayed on an old build).
        if (await refreshProject(id)) return;
        newRelease = release;
      }
    }
    final snap = VibeSnapshot(
      repo: old.repo,
      note: newestNote([...notes, old.note]),
      runs: runs,
      release: newRelease,
      at: store.now,
      commitDays: old.commitDays,
    );
    final raw = jsonEncode(snap.toJson());
    if (raw != store.pref('vibe.snap.$id')) {
      await store.setPref('vibe.snap.$id', raw);
      await writeWidget();
    }
    await _remember(id, runs);
  }

  /// Refresh just this project now: its builds, status note, build to
  /// test, Test Run cases and description (the project page's refresh).
  /// False if GitHub couldn't be reached.
  Future<bool> refreshProject(int listId) async {
    final repo = repoOf(listId);
    if (repo == null) return false;
    final (code, body) = await _get(
      Uri.parse('https://api.github.com/repos/$repo'),
    );
    if (code != 200) return false;
    final r = parseRepos('[${utf8.decode(body, allowMalformed: true)}]')
        .firstOrNull;
    if (r == null) return false;
    await _refresh(listId, r);
    if (r.description.trim().isNotEmpty &&
        (store.pref('proj.summary.$listId') ?? '').trim().isEmpty) {
      await store.setPref('proj.summary.$listId', r.description.trim());
    }
    await writeWidget();
    await noticeQuestions();
    return true;
  }

  /// A project of yours with the same name, else a new one in Vibe code.
  /// A project named like the repo: the same name, else one whose name
  /// starts the repo's ("Calm" for calm-tasks). Unarchived ones first.
  int? _sameName(String repoName) {
    final key = nameKey(repoName);
    final projects = [
      for (final p in store.index.lists)
        if (p.isProject) p,
    ]..sort((a, b) => (a.archived ? 1 : 0) - (b.archived ? 1 : 0));
    for (final p in projects) {
      if (nameKey(p.name) == key) return p.id;
    }
    for (final p in projects) {
      final k = nameKey(p.name);
      if (k.length >= 4 && key.startsWith(k)) return p.id;
    }
    return null;
  }

  Future<int> _projectFor(VibeRepo r) async {
    final same = _sameName(r.name);
    if (same != null) return same;
    final folder = await _folder();
    final made = await store.addList(
      repoTitle(r.name),
      parentId: folder,
      kind: ListKind.project,
    );
    if (r.description.trim().isNotEmpty) {
      await store.setPref('proj.summary.${made.id}', r.description.trim());
    }
    return made.id;
  }

  Future<int> _folder() async {
    final id = int.tryParse(store.pref('vibe.folder') ?? '');
    if (id != null && store.index.list(id) != null) return id;
    final f = await store.addList(
      'Vibe code',
      color: 0xFF7E57C2,
      kind: ListKind.folder,
    );
    await store.setPref('vibe.folder', '${f.id}');
    return f.id;
  }

  Future<void> _refresh(int id, VibeRepo r) async {
    final (rc, rb) = await _get(
      Uri.parse(
        'https://api.github.com/repos/${r.fullName}/actions/runs?per_page=30',
      ),
    );
    final runs = rc == 200
        ? parseRuns(utf8.decode(rb, allowMalformed: true))
        : (snapshotOf(id)?.runs ?? const <RunInfo>[]);
    // The status file: on the default branch, the newest run's branch
    // and the branch pushed last (Claude works on its own branch).
    final (ac, ab) = await _get(
      Uri.parse(
        'https://api.github.com/repos/${r.fullName}/activity?per_page=5',
      ),
    );
    final pushed = ac == 200
        ? parseActivityRefs(utf8.decode(ab, allowMalformed: true))
        : const <String>[];
    final branches = {
      r.branch,
      if (runs.isNotEmpty && runs.first.branch.isNotEmpty) runs.first.branch,
      ...pushed.take(2),
    };
    await store.setQuietPref('vibe.branches.$id', branches.join(','));
    final notes = <VibeNote?>[];
    final read = <(String, VibeNote)>[];
    for (final b in branches) {
      final (c, body) = await _get(
        Uri.parse(
          'https://raw.githubusercontent.com/${r.fullName}/$b/.calm/status.json',
        ),
      );
      if (c != 200) continue;
      final n = VibeNote.parse(utf8.decode(body, allowMalformed: true));
      notes.add(n);
      if (n != null) read.add((b, n));
    }
    await _takeRenders(id, read);
    // Its Test Run: changelog and cases the project publishes (this app
    // ships its own).
    if (r.fullName == ownRepo) {
      // This app: the newest cases, so a build that's ready to test
      // shows what's in it before you update.
      final (tc, tb) = await _get(
        Uri.parse(
          'https://raw.githubusercontent.com/${r.fullName}/${r.branch}/'
          'assets/testrun/cases.json',
        ),
      );
      if (tc == 200) {
        final raw = utf8.decode(tb, allowMalformed: true);
        final had = store.pref('testrun_cases_latest') ?? '';
        if (parseCases(raw).isNotEmpty &&
            (had.isEmpty || casesAtLeastAsNew(raw, had))) {
          await store.setQuietPref('testrun_cases_latest', raw);
        }
      }
    } else {
      final (tc, tb) = await _get(
        Uri.parse(
          'https://raw.githubusercontent.com/${r.fullName}/${r.branch}/'
          '.calm/testrun.json',
        ),
      );
      if (tc == 200) {
        final raw = utf8.decode(tb, allowMalformed: true);
        if (parseCases(raw).isNotEmpty) {
          await store.setPref('vibe.testrun.$id', raw);
        }
      }
      // A public changelog (e.g. TrailerSaver's changelog.json).
      final (cc, cb) = await _get(
        Uri.parse(
          'https://raw.githubusercontent.com/${r.fullName}/${r.branch}/'
          'changelog.json',
        ),
      );
      if (cc == 200) {
        final raw = utf8.decode(cb, allowMalformed: true);
        if (parseChangelog(raw).isNotEmpty) {
          await store.setQuietPref('vibe.changelog.$id', raw);
        }
      }
    }
    var release = 0;
    for (final path in [
      'releases/download/latest/version.json',
      'releases/latest/download/version.json',
    ]) {
      final (c, body) = await _get(
        Uri.parse('https://github.com/${r.fullName}/$path'),
      );
      if (c == 200) {
        release = releaseBuild(utf8.decode(body, allowMalformed: true));
        if (release > 0) break;
      }
    }
    final days = <String>{
      for (final x in runs)
        if (x.started != null)
          x.started!.toLocal().toIso8601String().substring(0, 10),
    }.toList()..sort();
    // Keep the days of work from earlier syncs too (about 4 months).
    final old = snapshotOf(id);
    final cutoff = store.now
        .subtract(const Duration(days: 120))
        .toIso8601String()
        .substring(0, 10);
    final allDays = {
      ...?old?.commitDays,
      ...days,
    }.where((d) => d.compareTo(cutoff) >= 0).toList()..sort();
    if (old != null && release > old.release && old.release > 0) {
      await _noteShipped(id, release);
    }
    final snap = VibeSnapshot(
      repo: r.fullName,
      note: newestNote(notes) ?? old?.note,
      runs: runs,
      release: release,
      at: store.now,
      commitDays: allDays,
    );
    await store.setPref('vibe.snap.$id', jsonEncode(snap.toJson()));
    await _remember(id, runs);
  }

  /// Build 342: every finished main build (the snapshot keeps only the
  /// last 12 runs), for History.
  List<BuildRecord> historyOf(int listId) =>
      decodeBuildRecords(store.prefJson('vibe.history.$listId'));

  Future<void> _remember(int listId, List<RunInfo> runs) async {
    final next = mergeBuildRecords(historyOf(listId), runs);
    await store.setQuietPref(
      'vibe.history.$listId',
      jsonEncode([for (final r in next) r.toJson()]),
    );
  }

  /// Build 342: a run's steps (one request, kept 60 s; a finished run's
  /// for the session). Null if GitHub couldn't be reached.
  Future<List<JobStep>?> runSteps(int listId, int runId) async {
    final repo = repoOf(listId);
    if (!enabled || repo == null || runId <= 0) return null;
    final hit = _steps[runId];
    if (hit != null &&
        (hit.$3 ||
            store.now.difference(hit.$1) < const Duration(seconds: 60))) {
      return hit.$2;
    }
    final (c, b) = await _get(
      Uri.parse('https://api.github.com/repos/$repo/actions/runs/$runId/jobs'),
    );
    if (c != 200) return hit?.$2;
    final steps = parseSteps(utf8.decode(b, allowMalformed: true));
    final done = steps.isNotEmpty && steps.every((x) => x.done);
    _steps[runId] = (store.now, steps, done);
    return steps;
  }

  final _steps = <int, (DateTime, List<JobStep>, bool)>{};

  /// The app's icon from the repo, once, unless you set or removed one.
  Future<void> _logo(int id, VibeRepo r) async {
    if (store.pref('logo.$id') != null) return;
    if (store.pref('vibe.logo_tried.$id') == '1') return;
    await store.setPref('vibe.logo_tried.$id', '1');
    for (final p in iconPaths) {
      final (c, bytes) = await _get(
        Uri.parse(
          'https://raw.githubusercontent.com/${r.fullName}/${r.branch}/$p',
        ),
      );
      if (c == 200 && _isPng(bytes)) {
        final path = await saveLogo(id, bytes);
        if (path != null) {
          await store.setPref('logo.$id', path);
          await store.setQuietPref('logo.seed.$id', '');
        }
        return;
      }
    }
  }

  /// Fetches the repo's icon again (you changed it on GitHub): replaces
  /// the logo when one is found, keeps the old one otherwise. False if
  /// the project follows no repo or no icon was found.
  Future<bool> refetchLogo(int listId) async {
    final full = repoOf(listId);
    if (full == null) return false;
    var branch = 'main';
    final (c, b) = await _get(Uri.parse('https://api.github.com/repos/$full'));
    if (c == 200) {
      final m = RegExp(r'"default_branch"\s*:\s*"([^"]+)"')
          .firstMatch(utf8.decode(b, allowMalformed: true));
      if (m != null) branch = m.group(1)!;
    }
    // Past GitHub's few-minute cache of the old picture.
    final bust = store.now.millisecondsSinceEpoch;
    for (final p in iconPaths) {
      final (code, bytes) = await _get(
        Uri.parse('https://raw.githubusercontent.com/$full/$branch/$p?v=$bust'),
      );
      if (code == 200 && _isPng(bytes)) {
        final path = await saveLogo(listId, bytes);
        if (path == null) return false;
        final old = store.pref('logo.$listId');
        await store.setPref('logo.$listId', path);
        await store.setQuietPref('logo.seed.$listId', '');
        await store.setPref('vibe.logo_tried.$listId', '1');
        if (old != null && old.isNotEmpty && old != path) {
          try {
            await File(old).delete();
          } catch (_) {}
        }
        return true;
      }
    }
    return false;
  }

  /// Saves the logo file; tests replace it.
  Future<String?> Function(int id, List<int> bytes) saveLogo = _saveLogoFile;

  static Future<String?> _saveLogoFile(int id, List<int> bytes) async {
    try {
      // Same folder as logos you pick.
      return await FileVault().storeBytes('logos', 'logo.png', bytes);
    } catch (_) {
      return null;
    }
  }

  static bool _isPng(List<int> b) =>
      b.length > 8 && b[0] == 0x89 && b[1] == 0x50 && b[2] == 0x4E;

  /// Answers GitHub sent with an ETag: asked again with If-None-Match, an
  /// unchanged answer is a 304, which doesn't count against the 60-an-hour
  /// limit (build 229, live mode).
  static final _etags = <String, (String, List<int>)>{};

  /// GitHub's calls left this hour (from its last answer); null = unknown.
  static int? rateLeft;

  /// Build 372: the unsealed GitHub key while the app runs (never saved
  /// in the clear, never logged).
  static String? githubKey;

  /// Build 372: unseals the optional GitHub key once.
  Future<void> loadKey() async {
    if (githubKey != null || !SealedKey.github.has(store)) return;
    githubKey = await SealedKey.github.read(store);
  }

  static Future<(int, List<int>)> _httpGet(Uri uri) async {
    final client = HttpClient()..connectionTimeout = const Duration(seconds: 8);
    final key = uri.toString();
    final had = uri.host == 'api.github.com' ? _etags[key] : null;
    try {
      final req = await client.getUrl(uri);
      req.headers
        ..set('Accept', 'application/vnd.github+json')
        ..set('User-Agent', 'CalmTasks');
      if (had != null) req.headers.set('If-None-Match', had.$1);
      // Build 372: your optional GitHub key, only ever to api.github.com.
      final t = githubKey;
      if (t != null && t.isNotEmpty && uri.host == 'api.github.com') {
        req.headers.set('Authorization', 'Bearer $t');
      }
      final res = await req.close().timeout(const Duration(seconds: 15));
      if (res.statusCode == 304 && had != null) {
        await res.drain<void>();
        return (200, had.$2);
      }
      final bytes = <int>[];
      await for (final chunk in res.timeout(const Duration(seconds: 20))) {
        bytes.addAll(chunk);
        if (bytes.length > 2 * 1024 * 1024) break;
      }
      final left = int.tryParse(
        res.headers.value('x-ratelimit-remaining') ?? '',
      );
      if (left != null && uri.host == 'api.github.com') rateLeft = left;
      final tag = res.headers.value('etag');
      if (res.statusCode == 200 &&
          tag != null &&
          uri.host == 'api.github.com' &&
          bytes.length < 512 * 1024) {
        if (_etags.length > 200) _etags.remove(_etags.keys.first);
        _etags[key] = (tag, bytes);
      }
      return (res.statusCode, bytes);
    } catch (e) {
      debugPrint('vibe: $e');
      return (0, const <int>[]);
    } finally {
      client.close();
    }
  }
}
