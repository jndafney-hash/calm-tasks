import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import '../core/build_progress.dart';
import '../core/habits.dart';
import '../core/models.dart';
import '../core/notes.dart';
import '../core/tags.dart';
import '../core/testrun.dart';
import '../core/trash.dart';
import '../core/update_info.dart';
import '../core/vibe.dart';
import 'task_store.dart';

/// The case log (Settings › Test run). Prefs: `testrun_results` (case id
/// → result), `testrun_ideas` (typed suggestions), `testrun_sent`
/// (suggestion key → when sent).
/// Source for other projects' ideas: they have no Calm Tasks pages
/// (build 253).
const naSource = 'N/A';

class TestRun extends ChangeNotifier {
  TestRun(
    this._store, {
    Future<String> Function()? loadCases,
    Future<String> Function()? fetchCases,
    int? build,
    this.projectId,
    this.appName = 'Calm Tasks',
    this.changesFallback,
  }) : _fetch = fetchCases ?? _fetchLatest,
       _build = build ?? appBuild,
       ns = projectId == null ? '' : 'p$projectId.' {
    _store.addListener(notifyListeners);
    (loadCases ?? _loadBundled)()
        .then((raw) {
          _shipped = raw;
          notifyListeners();
        })
        .catchError((Object _) {});
  }

  /// The newest list of cases, as published with each release.
  static const latestUrl =
      'https://raw.githubusercontent.com/jndafney-hash/calm-tasks/main/'
      'assets/testrun/cases.json';

  static Future<String> _fetchLatest() async {
    final client = HttpClient()
      ..connectionTimeout = const Duration(seconds: 10);
    try {
      final req = await client.getUrl(Uri.parse(latestUrl));
      final res = await req.close().timeout(const Duration(seconds: 15));
      if (res.statusCode != 200) throw HttpException('${res.statusCode}');
      return await res.transform(utf8.decoder).join();
    } finally {
      client.close();
    }
  }

  final Future<String> Function() _fetch;

  /// The installed build; cases for later builds wait for the update.
  final int _build;

  /// The cases the app ships with. Decoded here: past 50 KB,
  /// loadString hands it to another isolate.
  static Future<String> _loadBundled() async {
    final data = await rootBundle.load('assets/testrun/cases.json');
    return utf8.decode(
      data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes),
    );
  }

  String _shipped = '';
  String? _latestSeen, _shippedSeen;
  var _useLatest = false;
  String? _parsedFrom;
  List<TestCase> _all = const [];

  /// Every shipped case: the refreshed list if it's newer than the one
  /// the app came with (pref `testrun_cases_latest`).
  List<TestCase> get _allShipped {
    final latest = _pref('testrun_cases_latest') ?? '';
    if (latest != _latestSeen || _shipped != _shippedSeen) {
      _latestSeen = latest;
      _shippedSeen = _shipped;
      _useLatest = latest.isNotEmpty && casesAtLeastAsNew(latest, _shipped);
    }
    final raw = _useLatest ? latest : _shipped;
    if (raw != _parsedFrom) {
      _parsedFrom = raw;
      _all = parseCases(raw);
    }
    return _all;
  }

  bool _ready(TestCase c) => _build == 0 || c.build <= _build;

  List<TestCase> get _bundled => [
    for (final c in _allShipped)
      if (_ready(c)) c,
  ];

  /// Cases for changes that arrive with the next update.
  int get comingWithUpdate => _allShipped.where((c) => !_ready(c)).length;

  /// When Refresh last brought a list.
  DateTime? get refreshedAt =>
      DateTime.tryParse(_pref('testrun_cases_at') ?? '');

  /// Fetches the newest cases: old ones drop off, new ones appear.
  /// (new, retired) counts, or null if it couldn't be reached.
  Future<(int, int)?> refreshCases() async {
    final before = {for (final c in _bundled) c.id};
    final String raw;
    try {
      raw = await _fetch();
    } catch (_) {
      return null;
    }
    if (parseCases(raw).isEmpty) return null;
    await _setPref('testrun_cases_at', _store.now.toIso8601String());
    if (casesAtLeastAsNew(raw, _shipped)) {
      await _setPref('testrun_cases_latest', raw);
    }
    final after = {for (final c in _bundled) c.id};
    return (after.difference(before).length, before.difference(after).length);
  }

  static final _forStore = Expando<TestRun>();

  /// Calm Tasks' own Test Run.
  static TestRun of(TaskStore store) => _forStore[store] ??= TestRun(store);

  static final _projects = Expando<Map<int, TestRun>>();

  /// Makes a project's Test Run (tests replace it).
  static TestRun Function(TaskStore store, int listId) makeProject =
      (store, id) => TestRun(
        store,
        projectId: id,
        appName: store.index.list(id)?.name ?? 'Project',
        build: 0,
        loadCases: () async => store.pref('vibe.testrun.$id') ?? '',
        fetchCases: () async => store.pref('vibe.testrun.$id') ?? '',
        changesFallback: (build) {
          final log = parseChangelog(store.pref('vibe.changelog.$id') ?? '');
          if (log[build] case final l? when l.isNotEmpty) return l;
          final s = VibeSnapshot.parse(store.pref('vibe.snap.$id'));
          final r = s?.runs.where((r) => r.number == build).firstOrNull;
          return r == null ? const [] : changesFromTitle(r.title);
        },
      );

  /// A Vibe code project's Test Run: its own ideas, results and the
  /// cases its repo publishes (`.calm/testrun.json`).
  static TestRun forProject(TaskStore store, int listId) =>
      (_projects[store] ??= {})[listId] ??= makeProject(store, listId);

  /// The one Test Run's pages show (pref `testrun.project`: a project
  /// id, empty = Calm Tasks).
  static TestRun shown(TaskStore store) {
    final id = int.tryParse(store.pref('testrun.project') ?? '');
    if (id == null || store.index.list(id) == null) return of(store);
    return forProject(store, id);
  }

  static Future<void> setActive(TaskStore store, int? listId) =>
      store.setPref('testrun.project', listId == null ? '' : '$listId');

  /// Null = Calm Tasks.
  final int? projectId;

  /// What reports call it ("Calm Tasks", "Trailersaver").
  final String appName;

  /// Pref namespace: '' for Calm Tasks, `p<id>.` for a project.
  final String ns;

  String _k(String key) => key.startsWith('testrun_') ? '$ns$key' : key;
  String? _pref(String key) => _store.pref(_k(key));
  Future<void> _setPref(String key, String value) =>
      _store.setPref(_k(key), value);
  Future<void> _setQuiet(String key, String value) =>
      _store.setQuietPref(_k(key), value);

  /// The build you're on: the app's own, or the newest a project
  /// published (what you'd be testing).
  int get currentBuild => projectId == null ? _build : _projectBuild;
  int get _projectBuild {
    var b = 0;
    for (final c in _allShipped) {
      if (c.build > b) b = c.build;
    }
    return b;
  }

  /// Tests: the TestRun [of] gives for [store].
  @visibleForTesting
  static void use(TaskStore store, TestRun run) => _forStore[store] = run;

  final TaskStore _store;

  /// Your verdicts on whole builds (pref `testrun_builds`).
  Map<int, BuildVerdict> get buildVerdicts {
    final out = <int, BuildVerdict>{};
    for (final e in _map('testrun_builds').entries) {
      final b = int.tryParse(e.key);
      final v = BuildVerdict.fromJson(e.value);
      if (b != null && v != null) out[b] = v;
    }
    return out;
  }

  BuildVerdict? buildVerdict(int build) => buildVerdicts[build];

  /// Builds whose "How did it go" you deleted (build 245, pref
  /// `testrun_deleted_builds`): the changelog lists them under Deleted.
  Set<int> get deletedBuilds => {
    for (final s in (_pref('testrun_deleted_builds') ?? '').split(','))
      ?int.tryParse(s),
  };

  String get _trashKeyBase => 'buildreport:${projectId ?? 'calm'}:';

  /// Deletes a build's report: to the Trash can (Restore brings it back),
  /// its verdict kept there. Returns it, for Undo.
  Future<BuildVerdict?> deleteBuildReport(int build) async {
    final v = buildVerdict(build);
    await _setPref(
      'testrun_deleted_builds',
      ({...deletedBuilds, build}.toList()..sort()).join(','),
    );
    if (v != null) await setBuildVerdict(build, null);
    await _store.putInTrash(
      TrashItem(
        key: '$_trashKeyBase$build',
        kind: 'buildreport',
        section: TrashSection.testRun,
        title: '$appName build $build test',
        at: _store.now,
        data: {'project': projectId, 'build': build, 'v': v?.toJson()},
      ),
    );
    notifyListeners();
    return v;
  }

  /// Undo / Restore of [deleteBuildReport].
  Future<void> restoreBuildReport(int build, BuildVerdict? v) async {
    await _setPref(
      'testrun_deleted_builds',
      (deletedBuilds..remove(build)).join(','),
    );
    if (v != null) await setBuildVerdict(build, v);
    await _store.dropTrash('$_trashKeyBase$build');
    notifyListeners();
  }

  Future<void> setBuildVerdict(int build, BuildVerdict? v) async {
    final m = _map('testrun_builds');
    if (v == null) {
      m.remove('$build');
    } else {
      m['$build'] = v.toJson();
    }
    await _setPref('testrun_builds', jsonEncode(m));
    notifyListeners();
  }

  /// A build's changelog: the titles of the cases it shipped (else, for
  /// a project, what its commit said).
  List<String> changesIn(int build) {
    final l = [
      for (final c in _allShipped)
        if (c.build == build) c.title,
    ];
    if (l.isNotEmpty || changesFallback == null) return l;
    return changesFallback!(build);
  }

  /// Projects without cases for a build: changes from its commit.
  final List<String> Function(int build)? changesFallback;

  /// Your own cases first, then the ones each build ships with.
  List<TestCase> get cases => [...mine, ..._bundled];

  /// Cases you wrote (pref `testrun_my_cases`).
  List<TestCase> get mine =>
      parseCases(_pref('testrun_my_cases') ?? '', mine: true);

  Future<void> _saveMine(List<TestCase> l) => _setPref(
    'testrun_my_cases',
    jsonEncode({
      'cases': [for (final c in l) c.toJson()],
    }),
  );

  /// Adds or replaces (same id) one of your cases.
  Future<TestCase> saveCase({
    String? id,
    required String area,
    required String title,
    required String what,
    required String expect,
    ItemMeta? meta,
  }) async {
    final c = TestCase(
      id: id ?? 'my-${_store.now.microsecondsSinceEpoch}',
      build: 0,
      area: area.trim().isEmpty ? 'My cases' : area.trim(),
      title: title.trim(),
      what: what.trim(),
      expect: expect.trim(),
      mine: true,
    );
    final l = mine;
    final i = l.indexWhere((x) => x.id == c.id);
    if (i >= 0) {
      l[i] = c;
    } else {
      l.insert(0, c);
    }
    await _saveMine(l);
    if (meta != null) await setMeta(c.id, meta);
    return c;
  }

  Future<void> deleteCase(String id) async {
    await _saveMine([
      for (final c in mine)
        if (c.id != id) c,
    ]);
    await setResult(id, const CaseResult());
  }

  /// Text typed but not yet added (kept when you leave the screen).
  String draft(String key) => _pref('testrun_draft_$key') ?? '';

  /// Unsent text: saved without redrawing anything (it's read on open).
  Future<void> setDraft(String key, String v) =>
      _setQuiet('testrun_draft_$key', v);

  Map<String, Object?> _map(String key) {
    final raw = _pref(key);
    if (raw == null || raw.isEmpty) return {};
    try {
      final j = jsonDecode(raw);
      return j is Map<String, Object?> ? j : {};
    } on FormatException {
      return {};
    }
  }

  /// Queue numbers you gave ideas and cases (key or case id → 1, 2…;
  /// 1 = first). Pref `testrun_queue`.
  Map<String, int> get queue => {
    for (final e in _map('testrun_queue').entries)
      if (e.value is int) e.key: e.value! as int,
  };

  Future<void> setQueue(String key, int? n) async {
    final m = _map('testrun_queue');
    if (n == null || n < 1) {
      m.remove(key);
    } else {
      m[key] = n;
    }
    await _setPref('testrun_queue', jsonEncode(m));
  }

  /// How both tabs are ordered (pref `testrun_sort`).
  TestRunSort get sort => TestRunSort.values.firstWhere(
    (v) => v.name == _pref('testrun_sort'),
    orElse: () => TestRunSort.priority,
  );

  Future<void> setSort(TestRunSort v) => _setPref('testrun_sort', v.name);

  /// Testing tab: which answers to show (pref `testrun_show`).
  CaseFilter get show => CaseFilter.values.firstWhere(
    (v) => v.name == _pref('testrun_show'),
    orElse: () => CaseFilter.toTest,
  );

  Future<void> setShow(CaseFilter v) => _setPref('testrun_show', v.name);

  // ----------------------------------------- priority, section, tags

  ItemMeta meta(String key) => ItemMeta.fromJson(_map('testrun_meta')[key]);

  Future<void> setMeta(String key, ItemMeta m, {bool log = true}) async {
    final all = _map('testrun_meta');
    // Build 347: an idea's changes go in its Discussion log.
    if (isIdeaKey(key) && log) {
      final was = ItemMeta.fromJson(all[key]);
      final changes = [
        if (was.level != m.level)
          'Priority: ${ideaLevelName(was.level ?? 5)} → '
              '${ideaLevelName(m.level ?? 5)}',
        if (was.section != m.section && m.section != null)
          'Where in the app: ${m.section}',
        if (was.tags.join(' ') != m.tags.join(' '))
          m.tags.isEmpty
              ? 'Tags removed'
              : 'Tags: ${m.tags.map((t) => '#$t').join(' ')}',
      ];
      for (final c in changes) {
        await logIdea(key, 'changed', c);
      }
      if (was.level != m.level && inBatch(key)) {
        all[key] = m.toJson();
        await _setPref('testrun_meta', jsonEncode(all));
        await _placeInBatch(key);
        return;
      }
    }
    if (m.isEmpty) {
      all.remove(key);
    } else {
      all[key] = m.toJson();
    }
    await _setPref('testrun_meta', jsonEncode(all));
  }

  int priorityOf(TestCase c) => meta(c.id).priority ?? c.priority;
  String sectionOfCase(TestCase c) => meta(c.id).section ?? c.section;

  /// Build 347: an idea's priority, Urgent, High, Medium or Low (the
  /// default: every priority from before this system starts at Low).
  int ideaPriority(Suggestion s) => meta(s.key).level ?? 5;

  int levelOf(String key) => meta(key).level ?? 5;

  Future<void> setIdeaLevel(String key, int level) =>
      setMeta(key, meta(key).withLevel(level));

  /// When an idea came in (first come, first served): typed ideas carry
  /// it in their key; others count as oldest, in list order.
  int ideaSince(String key) => key.startsWith('idea:')
      ? int.tryParse(key.substring('idea:'.length)) ?? 0
      : 0;

  /// Ideas in build order: High, then Medium, then None; within each,
  /// the order they came in.
  List<Suggestion> ideaOrder(List<Suggestion> items) {
    final pos = {for (final (i, x) in items.indexed) x.key: i};
    return [...items]..sort((a, b) {
      final p = priorityRank(ideaPriority(a))
          .compareTo(priorityRank(ideaPriority(b)));
      if (p != 0) return p;
      final t = ideaSince(a.key).compareTo(ideaSince(b.key));
      return t != 0 ? t : pos[a.key]!.compareTo(pos[b.key]!);
    });
  }

  // ----------------------------------------------- Discussion log (347)

  /// Everything that happened to an idea, oldest first (pref `idea_log`).
  List<IdeaLogEntry> logOf(String key) {
    // Read-only, so decoded once per change (the Ideas tab asks for
    // every idea's log on each build).
    final raw = _pref('idea_log') ?? '';
    if (raw != _logRaw) {
      _logRaw = raw;
      _logMap = _map('idea_log');
    }
    final l = _logMap[key];
    return [
      if (l is List)
        for (final e in l) ?IdeaLogEntry.fromJson(e),
    ];
  }

  String? _logRaw;
  Map<String, Object?> _logMap = const {};

  Future<void> logIdea(String key, String kind, String text) async {
    final t = text.trim();
    if (t.isEmpty) return;
    final m = _map('idea_log');
    final l = [
      if (m[key] case final List old) ...old,
      IdeaLogEntry(_store.now, kind, t).toJson(),
    ];
    m[key] = l.length > 200 ? l.sublist(l.length - 200) : l;
    await _setPref('idea_log', jsonEncode(m));
  }

  /// Takes one line out of an idea's log (its index, oldest = 0).
  Future<void> removeLogEntry(String key, int index) async {
    final m = _map('idea_log');
    if (m[key] case final List l when index >= 0 && index < l.length) {
      m[key] = [...l]..removeAt(index);
      await _setPref('idea_log', jsonEncode(m));
    }
  }

  /// Idea → Discussion → Planned → Finished. Finished: a build's test
  /// came from it; Planned: in the cart, saved for a build, or sent;
  /// Discussion: anything talked about in its log.
  IdeaStage stageOf(Suggestion s) {
    if (finishedIn(s) != null) return IdeaStage.finished;
    // Build 351: a Problem stays in Discussion until you pick an idea.
    if (s.brief.kind == 'problem') return IdeaStage.discussion;
    if (s.sentAt != null || isPlanned(s.key)) return IdeaStage.planned;
    if (logOf(s.key).any((e) => e.kind == 'note')) {
      return IdeaStage.discussion;
    }
    return IdeaStage.idea;
  }

  /// The build an idea shipped in (its newest test case), if any.
  int? finishedIn(Suggestion s) {
    final all = cases;
    final key = (
      all.length,
      _parsedFrom,
      _pref('testrun_my_cases'),
      _pref('testrun_links'),
    );
    if (_finKey != key) {
      // One pass over the cases for every idea, kept until they change.
      final byId = {for (final c in all) c.id: c};
      final idx = <String, int>{};
      void note(String idea, TestCase c) {
        if (c.build > 0 && c.build > (idx[idea] ?? 0)) idx[idea] = c.build;
      }

      for (final c in all) {
        if (c.idea case final i?) note(i, c);
      }
      for (final e in _links.entries) {
        for (final id in e.value) {
          if (byId[id] case final c?) note(e.key, c);
        }
      }
      _finKey = key;
      _finIdx = idx;
    }
    return _finIdx[s.key];
  }

  Object? _finKey;
  Map<String, int> _finIdx = const {};

  // ------------------------------------------- your order in each color

  /// Keys in the order you dragged them (pref `testrun_rank`). Inside a
  /// color, items go by this; ones you never moved follow, as listed.
  List<String> get _rank => (_pref('testrun_rank') ?? '')
      .split('\n')
      .where((k) => k.isNotEmpty)
      .toList();

  /// [items] split by color (1…4), each in your order.
  Map<int, List<T>> byColor<T>(
    List<T> items, {
    required String Function(T) key,
    required int Function(T) priority,
  }) {
    final r = {for (final (i, k) in _rank.indexed) k: i};
    final pos = {for (final (i, x) in items.indexed) key(x): i};
    final out = <int, List<T>>{};
    for (final x in items) {
      (out[priority(x)] ??= []).add(x);
    }
    for (final l in out.values) {
      l.sort((a, b) {
        final ra = r[key(a)], rb = r[key(b)];
        if (ra != null && rb != null) return ra.compareTo(rb);
        if ((ra == null) != (rb == null)) return ra != null ? -1 : 1;
        return pos[key(a)]!.compareTo(pos[key(b)]!);
      });
    }
    return Map.fromEntries(
      out.entries.toList()
        ..sort((a, b) => priorityRank(a.key).compareTo(priorityRank(b.key))),
    );
  }

  /// One queue, top first: the order you dragged things into; anything
  /// you never moved goes after, most important color first.
  List<T> inQueue<T>(
    List<T> items, {
    required String Function(T) key,
    required int Function(T) priority,
  }) {
    final r = {for (final (i, k) in _rank.indexed) k: i};
    final pos = {for (final (i, x) in items.indexed) key(x): i};
    return [...items]..sort((a, b) {
      final ra = r[key(a)], rb = r[key(b)];
      if (ra != null && rb != null) return ra.compareTo(rb);
      if ((ra == null) != (rb == null)) return ra != null ? -1 : 1;
      final p = priorityRank(priority(a)).compareTo(priorityRank(priority(b)));
      return p != 0 ? p : pos[key(a)]!.compareTo(pos[key(b)]!);
    });
  }

  /// Puts [key] at [place] (1 = first) among [queueKeys] (in queue order).
  Future<void> moveToPlace(String key, int place, List<String> queueKeys) {
    final l = [...queueKeys]..remove(key);
    l.insert((place - 1).clamp(0, l.length), key);
    return setOrder(l);
  }

  /// Sections you made yourself (pref `testrun_sections`), after the
  /// app's own.
  List<String> get customSections => (_pref('testrun_sections') ?? '')
      .split('\n')
      .where((s) => s.trim().isNotEmpty)
      .toList();

  List<String> get allSections => {...appSections, ...customSections}.toList();

  Future<void> addSection(String name) {
    final n = name.trim();
    if (n.isEmpty || allSections.contains(n)) return Future.value();
    return _setPref('testrun_sections', [...customSections, n].join('\n'));
  }

  /// After dragging within [shown] (a filtered part of [all], both in
  /// queue order): the whole queue, with [shown]'s places refilled in
  /// their new order.
  Future<void> moveInQueue(List<String> all, List<String> shown) {
    final set = shown.toSet();
    final it = shown.iterator;
    final out = [
      for (final k in all)
        if (set.contains(k) && it.moveNext()) it.current else k,
    ];
    return setOrder(out);
  }

  /// One color's items after a drag, top first.
  Future<void> setOrder(List<String> keys) {
    final rest = _rank.where((k) => !keys.contains(k));
    return _setPref('testrun_rank', [...rest, ...keys].join('\n'));
  }

  // ------------------------------------------- build batch (the cart)

  /// Ideas and cases going to Claude together for the next build, in the
  /// order added (pref `testrun_batch`, idea keys and case ids).
  List<String> get batch => (_pref('testrun_batch') ?? '')
      .split('\n')
      .where((k) => k.isNotEmpty)
      .toList();

  bool inBatch(String key) => batch.contains(key);

  Future<void> setInBatch(String key, bool on) async {
    final b = batch..remove(key);
    if (on) b.add(key);
    await _setPref('testrun_batch', b.join('\n'));
    if (on && plannedFor(key) != null) await planFor(key, null);
  }

  // ------------------------------------------- later builds

  /// Ideas and cases saved for a later build (pref `testrun_planned`,
  /// key → build number). They join the cart once that build is next.
  Map<String, int> get planned {
    try {
      final j = jsonDecode(_pref('testrun_planned') ?? '');
      return {
        if (j is Map)
          for (final e in j.entries)
            if (e.value is int) '${e.key}': e.value as int,
      };
    } catch (_) {
      return {};
    }
  }

  int? plannedFor(String key) => planned[key];

  /// Saves [key] for [build] (out of the cart); null takes it out.
  Future<void> planFor(String key, int? build) async {
    final m = planned..remove(key);
    if (build != null) m[key] = build;
    await _setPref('testrun_planned', jsonEncode(m));
    if (build != null && isIdeaKey(key)) {
      await logIdea(key, 'planned', 'Planned for build $build');
    }
    if (build != null && inBatch(key)) {
      final b = batch..remove(key);
      await _setPref('testrun_batch', b.join('\n'));
    }
  }

  /// Moves what was saved for [next] (or earlier) into the cart.
  Future<void> promoteDue(int next) async {
    if (next <= 0) return;
    final m = planned;
    final due = [
      for (final e in m.entries)
        if (e.value <= next) e.key,
    ];
    if (due.isEmpty) return;
    for (final k in due) {
      m.remove(k);
    }
    await _setPref('testrun_planned', jsonEncode(m));
    await addToBatch(due);
  }

  /// Saved for later, by build (soonest first): unsent ideas and cases.
  Map<int, ({List<Suggestion> ideas, List<TestCase> cases})> get later {
    final m = planned;
    final out = <int, ({List<Suggestion> ideas, List<TestCase> cases})>{};
    for (final b in {...m.values}.toList()..sort()) {
      out[b] = (
        ideas: [
          for (final s in suggestions)
            if (m[s.key] == b && s.sentAt == null && !isTrashed(s.key)) s,
        ],
        cases: [
          for (final c in cases)
            if (m[c.id] == b && !isSent(c) && !isTrashed(c.id)) c,
        ],
      );
    }
    out.removeWhere((_, v) => v.ideas.isEmpty && v.cases.isEmpty);
    return out;
  }

  /// Decided: in the cart, or saved for a later build.
  bool isPlanned(String key) => inBatch(key) || plannedFor(key) != null;

  Future<void> dropFromBatch(Iterable<String> keys) async {
    final k = keys.toSet();
    final was = batch;
    await _setPref(
      'testrun_batch',
      was.where((x) => !k.contains(x)).join('\n'),
    );
    for (final x in k) {
      if (isIdeaKey(x) && was.contains(x)) {
        await logIdea(x, 'changed', 'Taken out of the next build');
      }
    }
  }

  /// Build 336: the cart in a new order (Queue tab drags).
  Future<void> setBatchOrder(List<String> keys) {
    final rest = batch.where((k) => !keys.contains(k));
    return _setPref('testrun_batch', [...keys, ...rest].join('\n'));
  }

  /// Build 347: what's added goes in by priority (High before Medium
  /// before None), after what's already there in its color: first come,
  /// first served. Your drags in Planned still move things anywhere.
  Future<void> addToBatch(Iterable<String> keys) async {
    final b = batch;
    final added = <String>[];
    for (final k in keys) {
      if (b.contains(k)) continue;
      b.insert(_slot(b, k), k);
      added.add(k);
    }
    await _setPref('testrun_batch', b.join('\n'));
    for (final k in added) {
      if (isIdeaKey(k)) {
        await logIdea(k, 'planned', 'Planned for the next build');
      }
    }
  }

  /// Puts [key] (already in the cart) back where its priority belongs.
  Future<void> _placeInBatch(String key) async {
    final b = batch..remove(key);
    b.insert(_slot(b, key), key);
    await _setPref('testrun_batch', b.join('\n'));
  }

  /// Where [key] goes in cart [b]: after everything more important, and
  /// after what came in before it in its own color.
  int _slot(List<String> b, String key) {
    final r = priorityRank(levelOf(key));
    final t = ideaSince(key);
    for (var i = b.length - 1; i >= 0; i--) {
      final ri = priorityRank(levelOf(b[i]));
      if (ri < r || (ri == r && ideaSince(b[i]) <= t)) return i + 1;
    }
    return 0;
  }

  /// What's in the cart now: unsent ideas, and cases not yet reported.
  ({List<Suggestion> ideas, List<TestCase> cases}) get batchItems {
    final keys = batch;
    final pos = {for (final (i, k) in keys.indexed) k: i};
    final ideas = [
      for (final s in suggestions)
        if (pos.containsKey(s.key) && s.sentAt == null && !isTrashed(s.key)) s,
    ]..sort((a, b) => pos[a.key]!.compareTo(pos[b.key]!));
    final cs = [
      for (final c in cases)
        if (pos.containsKey(c.id) && !isSent(c)) c,
    ]..sort((a, b) => pos[a.id]!.compareTo(pos[b.id]!));
    return (ideas: ideas, cases: cs);
  }

  /// The build these will come in: each change makes two CI runs (its
  /// branch, then main), so the next one is two up. 0 = not known.
  static int nextBuildAfter(int current) => current <= 0 ? 0 : current + 2;

  /// The build what's in the cart now will come in: after the one you're
  /// on, after what's already building ([fromRuns], from GitHub), and
  /// after the build your last sent batch went to. 0 = not known.
  int nextBuild(int current, {int fromRuns = 0}) {
    if (current <= 0) return 0;
    final sent = int.tryParse(_pref('testrun_sent_for') ?? '') ?? 0;
    return [
      nextBuildAfter(current),
      fromRuns,
      // Batches sent before that build starts go into it too (build 157:
      // was sent + 2, so the number ran ahead with each send).
      if (sent > 0) sent,
    ].reduce((a, b) => a > b ? a : b);
  }

  /// Notes that a batch went to Claude for [build].
  Future<void> noteSentFor(int build) async {
    if (build > 0) await _setPref('testrun_sent_for', '$build');
  }

  // ------------------------------------------------ testing on the go

  /// The case open in the small checklist over the app (pref
  /// `testrun_playing`), if any.
  TestCase? get playing {
    final id = _pref('testrun_playing') ?? '';
    if (id.isEmpty || isTrashed(id)) return null;
    for (final c in cases) {
      if (c.id == id) return c;
    }
    return null;
  }

  Future<void> play(String? id) async {
    // The popup stays with the run it was started from, whichever Test
    // Run you switch to (pref `testrun.player`: project id, '' = Calm).
    if (id != null && id.isNotEmpty) {
      await _store.setQuietPref('testrun.player', '${projectId ?? ''}');
    }
    await _setPref('testrun_playing', id ?? '');
  }

  /// The run whose test case popup is showing (it doesn't follow the
  /// project switcher).
  static TestRun player(TaskStore store) {
    final p = int.tryParse(store.pref('testrun.player') ?? '');
    return p == null ? of(store) : forProject(store, p);
  }

  String ideaSection(Suggestion s) =>
      meta(s.key).section ?? (projectId != null ? naSource : sectionOf(s.from));

  List<String> tagsOf(String key) => meta(key).tags;

  /// Every tag used on ideas and cases, A–Z.
  List<String> get allTags {
    final t = <String>{};
    for (final v in _map('testrun_meta').values) {
      t.addAll(ItemMeta.fromJson(v).tags);
    }
    return t.toList()..sort();
  }

  /// Filters, shared by Ideas and Testing: priority (0 = all, pref
  /// `testrun_prio`) and tag ('' = all, pref `testrun_tag`).
  int get priorityFilter => int.tryParse(_pref('testrun_prio') ?? '') ?? 0;
  Future<void> setPriorityFilter(int p) => _setPref('testrun_prio', '$p');
  String get tagFilter => _pref('testrun_tag') ?? '';
  Future<void> setTagFilter(String t) => _setPref('testrun_tag', t);

  /// Testing tab: one section only, or '' for all (pref `testrun_section`).
  String get sectionFilter => _pref('testrun_section') ?? '';

  Future<void> setSectionFilter(String v) => _setPref('testrun_section', v);

  /// [items] in the chosen order. Queue: numbered first (1, 2…), then the
  /// rest as they were. A–Z by [text]. Source: grouped by [source]
  /// (A–Z), queue order inside.
  List<T> ordered<T>(
    List<T> items, {
    required String Function(T) key,
    required String Function(T) text,
    required String Function(T) source,
    DateTime? Function(T)? added,
    int Function(T)? priority,
    int Function(T)? build,
  }) {
    final q = queue;
    final pos = {for (var i = 0; i < items.length; i++) key(items[i]): i};
    int byQueue(T a, T b) {
      final qa = q[key(a)], qb = q[key(b)];
      if (qa != null && qb != null && qa != qb) return qa.compareTo(qb);
      if ((qa == null) != (qb == null)) return qa != null ? -1 : 1;
      return pos[key(a)]!.compareTo(pos[key(b)]!);
    }

    int byText(T a, T b) =>
        text(a).toLowerCase().compareTo(text(b).toLowerCase());
    final out = [...items];
    switch (sort) {
      case TestRunSort.queue:
        out.sort(byQueue);
      case TestRunSort.az:
        out.sort((a, b) {
          final c = byText(a, b);
          return c != 0 ? c : byQueue(a, b);
        });
      case TestRunSort.source:
        out.sort((a, b) {
          final c = source(a).toLowerCase().compareTo(source(b).toLowerCase());
          return c != 0 ? c : byQueue(a, b);
        });
      case TestRunSort.newest:
        // Newest first; without a date, later in the list counts as newer.
        out.sort((a, b) {
          final da = added?.call(a), db = added?.call(b);
          if (da != null && db != null && da != db) return db.compareTo(da);
          if ((da == null) != (db == null)) return da != null ? -1 : 1;
          return pos[key(b)]!.compareTo(pos[key(a)]!);
        });
      case TestRunSort.build:
        // Newest build first; ones without a build after.
        out.sort((a, b) {
          final c = (build?.call(b) ?? 0).compareTo(build?.call(a) ?? 0);
          return c != 0 ? c : byQueue(a, b);
        });
      case TestRunSort.priority:
        out.sort((a, b) {
          final c = priorityRank(priority?.call(a) ?? 2)
              .compareTo(priorityRank(priority?.call(b) ?? 2));
          return c != 0 ? c : byQueue(a, b);
        });
    }
    return out;
  }

  /// Where an idea came from, by key (`task:12` → "Appointment",
  /// "Project · Garden", "Task"; others as their [Suggestion.from]).
  String sourceOf(String key, String fallback) {
    if (!key.startsWith('task:')) return fallback;
    final t = _store.index.task(int.tryParse(key.substring(5)) ?? -1);
    if (t == null) return fallback;
    if ('${t.listId}' == _pref('appt_list')) return 'Appointment';
    final l = _store.index.list(t.listId);
    if (l != null && l.isProject) return 'Project · ${l.name}';
    return 'Task';
  }

  Map<String, CaseResult> get results => {
    for (final e in _map('testrun_results').entries)
      e.key: CaseResult.fromJson(e.value),
  };

  CaseResult resultOf(String id) => results[id] ?? const CaseResult();

  Future<void> setResult(String id, CaseResult r) async {
    final m = _map('testrun_results');
    if (r.isEmpty && r.sentAt == null) {
      m.remove(id);
    } else {
      m[id] = r.toJson();
    }
    await _setPref('testrun_results', jsonEncode(m));
  }

  Future<void> mark(String id, Verdict? v) async {
    final r = resultOf(id);
    // "Works" goes in the next build's batch by itself; a problem waits
    // in Testing until you send it or pick a build for it.
    if (v == Verdict.works && r.verdict == null) await addToBatch([id]);
    return setResult(
      id,
      CaseResult(
        verdict: v,
        note: r.note,
        at: _store.now,
        sentAt: r.sentAt,
        ticked: r.ticked,
      ),
    );
  }

  Future<void> note(String id, String text) {
    final r = resultOf(id);
    return setResult(
      id,
      CaseResult(
        verdict: r.verdict,
        note: text,
        at: _store.now,
        sentAt: r.sentAt,
        ticked: r.ticked,
      ),
    );
  }

  /// Ticks (or unticks) step [i] of a case's checklist.
  Future<void> tickStep(String id, int i, bool on) {
    final r = resultOf(id);
    final t = {...r.ticked};
    on ? t.add(i) : t.remove(i);
    return setResult(
      id,
      CaseResult(
        verdict: r.verdict,
        note: r.note,
        at: _store.now,
        sentAt: r.sentAt,
        ticked: t,
      ),
    );
  }

  /// Tested (✓ or ✗) and already in a report sent to Claude: these leave
  /// the Testing list and live under Sent, so nothing is reported twice.
  bool isSent(TestCase c) {
    final r = results[c.id];
    return r != null && r.verdict != null && r.sentAt != null;
  }

  // ------------------------------------------------------- trash can

  /// Deleted cases and ideas (case id or idea key → when), pref
  /// `testrun_trash`. They stay hidden until restored.
  Map<String, DateTime> get trashed => {
    for (final e in _map('testrun_trash').entries)
      if (e.value is int)
        e.key: DateTime.fromMillisecondsSinceEpoch(e.value! as int),
  };

  bool isTrashed(String key) => _map('testrun_trash').containsKey(key);

  Future<void> trash(String key) async {
    final m = _map('testrun_trash')..[key] = _store.now.millisecondsSinceEpoch;
    await _setPref('testrun_trash', jsonEncode(m));
  }

  Future<void> restore(String key) async {
    final m = _map('testrun_trash')..remove(key);
    await _setPref('testrun_trash', jsonEncode(m));
  }

  /// Gone for good: your own case or a typed idea is removed; a case
  /// that shipped with a build, or a #testrun idea, just stays hidden.
  Future<void> deleteForever(String key) async {
    if (key.startsWith('idea:')) {
      await removeIdea(key);
      await restore(key);
    } else if (mine.any((c) => c.id == key)) {
      await deleteCase(key);
      await restore(key);
    }
  }

  /// Deleted cases, newest first.
  List<TestCase> get deletedCases {
    final t = trashed;
    return [
      for (final c in cases)
        if (t.containsKey(c.id)) c,
    ]..sort((a, b) => t[b.id]!.compareTo(t[a.id]!));
  }

  /// Deleted ideas, newest first.
  List<Suggestion> get deletedIdeas {
    final t = trashed;
    return [
      for (final s in _withBriefs)
        if (t.containsKey(s.key)) s,
    ]..sort((a, b) => t[b.key]!.compareTo(t[a.key]!));
  }

  /// Checked off (✓ or ✗), sent or not: Trash can › Finished, newest
  /// first. Restoring one ([testAgain]) puts it back on Testing.
  List<TestCase> get finished {
    final r = results;
    final t = trashed;
    return [
      for (final c in cases)
        if (r[c.id]?.verdict != null && !t.containsKey(c.id)) c,
    ]..sort((a, b) {
      final x = r[b.id]!, y = r[a.id]!;
      return (x.sentAt ?? x.at ?? DateTime(0)).compareTo(
        y.sentAt ?? y.at ?? DateTime(0),
      );
    });
  }

  /// Not sent and not deleted: what the report covers.
  List<TestCase> get active => [
    for (final c in cases)
      if (!isSent(c) && !isTrashed(c.id)) c,
  ];

  /// Still to test.
  List<TestCase> get toTest => [
    for (final c in active)
      if (results[c.id]?.verdict == null) c,
  ];

  /// Sent results, newest report first.
  List<TestCase> get sentCases {
    final r = results;
    return [
      for (final c in cases)
        if (isSent(c)) c,
    ]..sort((a, b) => r[b.id]!.sentAt!.compareTo(r[a.id]!.sentAt!));
  }

  int get checked => active.where((c) => results[c.id]?.verdict != null).length;
  int get problems =>
      active.where((c) => results[c.id]?.verdict?.bad == true).length;

  /// After a report: stamps the tested cases that were in it, which moves
  /// them to Sent. Notes without a ✓/✗ stay.
  Future<List<String>> markReportSent({Set<String>? only}) async {
    final m = _map('testrun_results');
    final now = _store.now.millisecondsSinceEpoch;
    final moved = <String>[];
    for (final e in m.entries) {
      final v = e.value;
      if (only != null && !only.contains(e.key)) continue;
      if (v is Map && v['v'] != null && v['sent'] == null) {
        v['sent'] = now;
        moved.add(e.key);
      }
    }
    await _setPref('testrun_results', jsonEncode(m));
    await dropFromBatch(moved);
    return moved;
  }

  /// Undo for [markReportSent]: back on the Testing list, results kept.
  Future<void> unsend(Iterable<String> ids) async {
    final m = _map('testrun_results');
    for (final id in ids) {
      final v = m[id];
      if (v is Map) v.remove('sent');
    }
    await _setPref('testrun_results', jsonEncode(m));
  }

  /// Back from Sent to the Testing list, untested.
  Future<void> testAgain(String id) async {
    final m = _map('testrun_results')..remove(id);
    await _setPref('testrun_results', jsonEncode(m));
  }

  /// Start over: clears the Testing list; Sent keeps its history.
  Future<void> clearResults() async {
    final m = _map('testrun_results')
      ..removeWhere(
        (_, v) => !(v is Map && v['v'] != null && v['sent'] != null),
      );
    await _setPref('testrun_results', jsonEncode(m));
  }

  // ------------------------------------------------------- suggestions

  /// Details, steps and files added to an idea (pref `testrun_briefs`).
  IdeaBrief brief(String key) =>
      IdeaBrief.fromJson(_map('testrun_briefs')[key]);

  Future<void> saveBrief(String key, IdeaBrief b) async {
    final m = _map('testrun_briefs');
    final was = IdeaBrief.fromJson(m[key]).title.trim();
    if (was.isNotEmpty && b.title.trim().isNotEmpty && was != b.title.trim()) {
      await logIdea(key, 'changed', 'Title: "$was" → "${b.title.trim()}"');
    }
    if (b.isEmpty) {
      m.remove(key);
    } else {
      m[key] = b.toJson();
    }
    await _setPref('testrun_briefs', jsonEncode(m));
  }

  /// A bug report: marked one, or anything set to the green Bug priority.
  bool isBugIdea(Suggestion s) => s.bug || meta(s.key).priority == 4;

  /// Marks an idea as a bug report (green Bug priority) or a feature.
  Future<void> setIdeaBug(String key, bool bug) async {
    if (key.startsWith('idea:')) {
      final id = key.substring('idea:'.length);
      await _setPref(
        'testrun_ideas',
        jsonEncode([
          for (final i in _ideas())
            if (i['id'] == id)
              {
                for (final e in i.entries)
                  if (e.key != 'b') e.key: e.value,
                if (bug) 'b': true,
              }
            else
              i,
        ]),
      );
    }
    final m = meta(key);
    if (bug && m.priority != 4) {
      await setMeta(key, m.copyWith(priority: 4));
    } else if (!bug && (m.priority ?? 4) == 4) {
      await setMeta(key, m.copyWith(priority: 3));
    }
  }

  /// The idea's text (for typed ideas; tagged ones live in their task,
  /// note, plant…).
  Future<void> renameIdea(String key, String text) async {
    final id = key.substring('idea:'.length);
    await _setPref(
      'testrun_ideas',
      jsonEncode([
        for (final i in _ideas())
          if (i['id'] == id) {...i, 't': text.trim()} else i,
      ]),
    );
  }

  /// Ideas, without deleted ones.
  List<Suggestion> get suggestions => [
    for (final s in _withBriefs)
      if (!isTrashed(s.key)) s,
  ];

  List<Suggestion> get _withBriefs => [
    for (final s in _rawSuggestions)
      Suggestion(
        key: s.key,
        text: s.text,
        from: sourceOf(s.key, s.from),
        sentAt: s.sentAt,
        brief: brief(s.key),
        caseId: _caseFor[s.key],
        bug: s.bug,
      ),
  ];

  Map<String, String> get _caseFor => {
    for (final c in cases)
      if (c.idea != null) c.idea!: c.id,
  };

  List<Suggestion> get _rawSuggestions {
    final sent = _map('testrun_sent');
    DateTime? when(String k) => sent[k] is int
        ? DateTime.fromMillisecondsSinceEpoch(sent[k]! as int)
        : null;
    final out = <Suggestion>[];
    for (final t in projectId == null ? _store.index.tasks : <TaskItem>[]) {
      if (tagsIn('${t.title}\n${t.note}').contains(testrunTag)) {
        final note = withoutTag(t.note);
        final k = 'task:${t.id}';
        out.add(
          Suggestion(
            key: k,
            text: [withoutTag(t.title), if (note.isNotEmpty) note].join('\n'),
            from: 'Task',
            sentAt: when(k),
          ),
        );
      }
    }
    for (final n in projectId != null ? <ProjectNote>[] : _store.allNotes) {
      if (n.locked) continue;
      final body = n.rich.plainText;
      if (tagsIn('${n.title}\n$body').contains(testrunTag)) {
        final k = 'note:${n.id}';
        out.add(
          Suggestion(
            key: k,
            text: [
              withoutTag(n.title),
              withoutTag(body),
            ].where((s) => s.isNotEmpty).join('\n'),
            from: 'Note',
            sentAt: when(k),
          ),
        );
      }
    }
    for (final o in projectId != null ? <ToolThing>[] : _store.toolThings) {
      if (tagsIn(o.text).contains(testrunTag)) {
        final k = '${o.kind.name}:${o.id}';
        out.add(
          Suggestion(
            key: k,
            text: withoutTag(o.text),
            from: o.kindLabel,
            sentAt: when(k),
          ),
        );
      }
    }
    for (final h in projectId != null ? <Habit>[] : _store.habits.habits) {
      if (tagsIn(h.name).contains(testrunTag)) {
        final k = 'habit:${h.id}';
        out.add(
          Suggestion(
            key: k,
            text: withoutTag(h.name),
            from: 'Habit',
            sentAt: when(k),
          ),
        );
      }
    }
    for (final e in _store.allEntries) {
      if (tagsIn(e.note).contains(testrunTag)) {
        final k = 'log:${e.id}';
        out.add(
          Suggestion(
            key: k,
            text: withoutTag(e.note),
            from: 'Habit log',
            sentAt: when(k),
          ),
        );
      }
    }
    final ideas = _pref('testrun_ideas');
    if (ideas != null && ideas.isNotEmpty) {
      try {
        for (final i in jsonDecode(ideas) as List) {
          if (i is! Map || i['t'] is! String || i['id'] is! String) continue;
          final k = 'idea:${i['id']}';
          out.add(
            Suggestion(
              key: k,
              text: i['t'] as String,
              from: i['p'] is String ? i['p'] as String : 'Test Run',
              bug: i['b'] == true,
              sentAt: when(k),
            ),
          );
        }
      } catch (_) {}
    }
    return out..sort((a, b) {
      // Unsent first.
      if ((a.sentAt == null) != (b.sentAt == null)) {
        return a.sentAt == null ? -1 : 1;
      }
      return 0;
    });
  }

  /// Ideas already sent to Claude (not yet a test case).
  List<Suggestion> get sentIdeaList => [
    for (final s in suggestions)
      if (s.sentAt != null && s.caseId == null) s,
  ]..sort((a, b) => b.sentAt!.compareTo(a.sentAt!));
  int get sentIdeas => sentIdeaList.length;

  int get unsent =>
      suggestions.where((s) => s.sentAt == null && s.caseId == null).length;

  List<Map<String, Object?>> _ideas() {
    final raw = _pref('testrun_ideas');
    if (raw == null || raw.isEmpty) return [];
    try {
      return [
        for (final i in jsonDecode(raw) as List)
          if (i is Map<String, Object?>) i,
      ];
    } catch (_) {
      return [];
    }
  }

  /// Adds a typed idea; its key (`idea:<id>`), or null if empty.
  /// [page] is where it was added from ("Shopping", "Project · Garden");
  /// [bug] marks a bug report.
  Future<String?> addIdea(
    String text, {
    IdeaBrief? brief,
    String? page,
    bool bug = false,
    String? note,
  }) async {
    final t = withoutTag(text);
    if (t.isEmpty) return null;
    final id = '${_store.now.microsecondsSinceEpoch}';
    await _setPref(
      'testrun_ideas',
      jsonEncode([
        ..._ideas(),
        {
          'id': id,
          't': t,
          if (page != null && page.isNotEmpty) 'p': page,
          if (bug) 'b': true,
        },
      ]),
    );
    if (brief != null) await saveBrief('idea:$id', brief);
    await logIdea(
      'idea:$id',
      'added',
      note ??
          [
            bug ? 'Bug reported' : 'Idea added',
            if (page != null && page.isNotEmpty) 'on $page',
          ].join(' '),
    );
    return 'idea:$id';
  }

  /// Typed ideas are deleted; tagged tasks and notes stay where they are
  /// (take the tag off to remove them).
  Future<void> removeIdea(String key) async {
    final id = key.substring('idea:'.length);
    await saveBrief(key, const IdeaBrief());
    await _setPref(
      'testrun_ideas',
      jsonEncode([
        for (final i in _ideas())
          if (i['id'] != id) i,
      ]),
    );
  }

  // ------------------------------------------- ideas ↔ cases

  /// Links you made (pref `testrun_links`: idea key → case ids), plus the
  /// case an idea became.
  Map<String, List<String>> get _links => {
    for (final e in _map('testrun_links').entries)
      if (e.value is List)
        e.key: [
          for (final x in e.value! as List)
            if (x is String) x,
        ],
  };

  List<TestCase> casesOf(Suggestion s) {
    final ids = {...?_links[s.key], ?s.caseId};
    return [
      for (final c in cases)
        if (ids.contains(c.id)) c,
    ];
  }

  List<Suggestion> ideasOf(TestCase c) => [
    for (final s in suggestions)
      if (s.caseId == c.id ||
          c.idea == s.key ||
          (_links[s.key]?.contains(c.id) ?? false))
        s,
  ];

  Future<void> linkIdea(String ideaKey, String caseId, {bool on = true}) {
    final m = _map('testrun_links');
    final l = {
      for (final x in (m[ideaKey] as List?) ?? const [])
        if (x is String) x,
    };
    on ? l.add(caseId) : l.remove(caseId);
    if (l.isEmpty) {
      m.remove(ideaKey);
    } else {
      m[ideaKey] = l.toList();
    }
    return _setPref('testrun_links', jsonEncode(m));
  }

  /// Features or bugs or both (pref `testrun_kind`: all, features, bugs).
  /// A bug is a bug report, or anything green.
  String get kind => _pref('testrun_kind') ?? 'all';
  Future<void> setKind(String v) => _setPref('testrun_kind', v);
  bool kindFits({required bool bug}) => switch (kind) {
    'features' => !bug,
    'bugs' => bug,
    _ => true,
  };

  /// Ideas list: not sent yet, sent, or all (pref `testrun_idea_show`).
  String get ideaShow => _pref('testrun_idea_show') ?? 'new';
  Future<void> setIdeaShow(String v) => _setPref('testrun_idea_show', v);

  /// Minutes from a send to its build being ready, last 6 (learned by
  /// the build bar).
  List<int> get turnarounds => [
    for (final x in (_pref('testrun_turnaround') ?? '').split(','))
      ?int.tryParse(x),
  ];

  /// Notes how long [build] took from its first send, once.
  Future<void> learnTurnaround(int build, DateTime readyAt) async {
    if (_pref('testrun_turnaround_last') == '$build') return;
    final firsts = [
      for (final r in sends)
        if (r.build == build) r.at,
    ]..sort();
    if (firsts.isEmpty) return;
    final m = readyAt.difference(firsts.first).inMinutes;
    await _setPref('testrun_turnaround_last', '$build');
    if (m <= 0 || m > 24 * 60) return;
    final l = [...turnarounds, m];
    await _setPref(
      'testrun_turnaround',
      l.skip(l.length > 6 ? l.length - 6 : 0).join(','),
    );
  }

  /// Groups in Test Run's changelog that are folded (pref
  /// `testrun_folded`, comma list of ids).
  bool isFolded(String id) =>
      (_pref('testrun_folded') ?? '').split(',').contains(id);
  Future<void> setFolded(String id, bool folded) {
    final l = {
      ...(_pref('testrun_folded') ?? '').split(',').where((x) => x.isNotEmpty),
    };
    folded ? l.add(id) : l.remove(id);
    return _setPref('testrun_folded', l.join(','));
  }

  /// Every send to Claude, newest first (pref `testrun_sends`, last 40):
  /// the build it's for, when, what was in it and the exact text, so a
  /// batch can always be found again and resent.
  List<SendRecord> get sends {
    try {
      final j = jsonDecode(_pref('testrun_sends') ?? '[]');
      return [
        if (j is List)
          for (final e in j) ?SendRecord.fromJson(e),
      ];
    } catch (_) {
      return const [];
    }
  }

  Future<SendRecord> recordSend({
    required int build,
    required List<String> ideas,
    required List<String> cases,
    required String text,
    List<String> files = const [],
  }) async {
    final r = SendRecord(
      at: _store.now,
      build: build,
      ideas: ideas,
      cases: cases,
      text: text,
      files: files,
    );
    final l = [r, ...sends];
    await _setPref(
      'testrun_sends',
      jsonEncode([for (final x in l.take(40)) x.toJson()]),
    );
    return r;
  }

  /// Undo of a send: its record goes too.
  Future<void> forgetSend(SendRecord r) => _setPref(
    'testrun_sends',
    jsonEncode([
      for (final x in sends)
        if (x.at != r.at) x.toJson(),
    ]),
  );

  /// An idea by key, including sent and deleted ones.
  Suggestion? ideaByKey(String key) =>
      _withBriefs.where((s) => s.key == key).firstOrNull;

  Future<void> markSent(Iterable<String> keys, {bool sent = true}) async {
    final m = _map('testrun_sent');
    for (final k in keys) {
      if (sent) {
        m[k] = _store.now.millisecondsSinceEpoch;
      } else {
        m.remove(k);
      }
    }
    await _setPref('testrun_sent', jsonEncode(m));
    for (final k in keys) {
      if (isIdeaKey(k)) {
        await logIdea(k, 'sent', sent ? 'Sent to Claude' : 'Marked not sent');
      }
    }
  }

  @override
  void dispose() {
    _store.removeListener(notifyListeners);
    super.dispose();
  }
}

/// One send to Claude.
class SendRecord {
  const SendRecord({
    required this.at,
    required this.build,
    required this.ideas,
    required this.cases,
    required this.text,
    this.files = const [],
  });
  final DateTime at;

  /// The build it was meant for (0 = not known).
  final int build;
  final List<String> ideas;
  final List<String> cases;
  final String text;
  final List<String> files;

  int get count => ideas.length + cases.length;

  Map<String, Object?> toJson() => {
    'at': at.millisecondsSinceEpoch,
    'b': build,
    'i': ideas,
    'c': cases,
    't': text,
    if (files.isNotEmpty) 'f': files,
  };

  static SendRecord? fromJson(Object? j) {
    if (j is! Map || j['at'] is! num) return null;
    List<String> strs(Object? v) => [
      if (v is List)
        for (final x in v)
          if (x is String) x,
    ];
    return SendRecord(
      at: DateTime.fromMillisecondsSinceEpoch((j['at'] as num).toInt()),
      build: (j['b'] as num?)?.toInt() ?? 0,
      ideas: strs(j['i']),
      cases: strs(j['c']),
      text: '${j['t'] ?? ''}',
      files: strs(j['f']),
    );
  }
}
