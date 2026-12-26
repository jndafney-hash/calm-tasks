import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../core/bug_marks.dart';
import '../../core/bug_shortcuts.dart';
import '../../core/testrun.dart';
import '../../core/vibe.dart' show comingBuilds;
import '../../data/bug_drafts.dart';
import '../../data/task_store.dart';
import '../../data/test_run.dart';
import '../../data/vibe_sync.dart';
import '../../platform/links.dart';
import '../app_nav.dart';
import '../projects/plan_editor.dart' show planLimit, planOverride, withPlan;
import '../settings/test_run_bits.dart' show PriorityDot, ideaColor;
import '../settings/test_run_home.dart'
    show buildChoices, nextBuildLabel, nextBuildNumber;
import '../settings/test_run_screen.dart';
import '../store_scope.dart';
import 'markup.dart';
import 'markup_board.dart';
import 'section_picker.dart';
import 'touch_sheet.dart';

export 'markup_board.dart' show colorName;

/// Build 320: the bug button opens this page: mark up the screenshot
/// (each pen color has a meaning), write a note with #shortcuts, Send.
/// Send copies it for Claude and opens the chat.
///
/// Build 378 (renders 1 to 5, approved): Bug or Change, touch points, a
/// nested Section, four priorities, Add to build ▾ and Save for later.
/// What you haven't sent saves itself as a [BugDraft].

const _shortcutsPref = 'bug.shortcuts';

List<BugShortcut> bugShortcuts(TaskStore s) =>
    decodeShortcuts(s.pref(_shortcutsPref));

Future<void> saveBugShortcuts(TaskStore s, List<BugShortcut> l) =>
    s.setPref(_shortcutsPref, encodeShortcuts(l));

class BugReportPage extends StatefulWidget {
  const BugReportPage({
    super.key,
    this.files = const [],
    this.projectId,
    this.screen,
    this.listId,
    this.asFeature,
    this.asHint,
    this.draft,
  });
  final List<String> files;
  final int? projectId;
  final String? screen;

  /// The project whose page you were on, for the section.
  final int? listId;
  final VoidCallback? asFeature;

  /// Build 332: a shared screenshot can go to a game's hint chat.
  final VoidCallback? asHint;

  /// Carry on with this one.
  final BugDraft? draft;

  static Route<void> resume(BugDraft d) => MaterialPageRoute(
    fullscreenDialog: true,
    builder: (_) => BugReportPage(draft: d),
  );

  @override
  State<BugReportPage> createState() => _BugReportPageState();
}

class _BugReportPageState extends State<BugReportPage>
    with WidgetsBindingObserver {
  // Build 334: clean and light (the dark arcade look is gone).
  static const p = MarkupPalette.bug;
  static final bg = p.bg;
  static final panel = p.panel;
  static final sub = p.sub;
  static final hot = p.hot;
  static final text = p.text;
  static final line = p.outline!;

  final _mk = MarkupController();
  late final _note = TextEditingController(text: widget.draft?.note ?? '');
  late int? _project = widget.draft?.project ?? widget.projectId;
  late final _files = widget.draft?.files ?? widget.files;
  late final _screen = (widget.draft?.screen ?? widget.screen ?? '').trim();
  late var _change = widget.draft?.change ?? false;
  late var _level = widget.draft?.level ?? 5;
  List<String> _here = const [];
  List<String> _section = const [];

  /// The build picked under the ▾ (0 = the next one).
  int _build = 0;
  var _busy = false;

  // The draft: saved shortly after a change and when you leave.
  late final TaskStore _store;
  late final String _id;
  var _ready = false;
  var _done = false;
  var _dirty = false;
  Timer? _wait;
  String _device = '';

  @override
  void initState() {
    super.initState();
    _store = StoreScope.read(context);
    _id = widget.draft?.id ?? '${DateTime.now().microsecondsSinceEpoch}';
    _keepOldNote();
    _here = _screen.isEmpty
        ? const []
        : _project == null
        ? sectionHere(_store, _screen, widget.listId)
        : [_screen];
    _section = widget.draft == null
        ? _here
        : splitSection(widget.draft!.section);
    WidgetsBinding.instance.addObserver(this);
    _note.addListener(_touched);
    _mk.addListener(_marked);
    unawaited(_load());
    // Which phone, for the report. Never waited for.
    unawaited(Links.device().then((d) => _device = d));
  }

  /// Words left by the old page (before build 378) become a draft.
  void _keepOldNote() {
    final old = (_store.pref('draft.bug.page') ?? '').trim();
    if (old.isEmpty) return;
    unawaited(
      BugDrafts(_store).save(
        BugDraft(id: '${_id}0', at: _store.now, note: old),
      ),
    );
    unawaited(_store.setQuietPref('draft.bug.page', ''));
  }

  Future<void> _load() async {
    // No picture: the note still works.
    if (_files.isNotEmpty) await _mk.load(_files.first);
    if (!mounted) return;
    if (widget.draft case final d? when d.marks.isNotEmpty) {
      _mk.restore([for (final m in d.marks) ?Mark.fromJson(m)]);
    }
    setState(() => _ready = true);
  }

  void _marked() {
    if (_ready) _touched();
    if (mounted) setState(() {});
  }

  void _touched() {
    _dirty = true;
    _wait?.cancel();
    _wait = Timer(const Duration(milliseconds: 900), _keep);
  }

  bool get _worthKeeping => _note.text.trim().isNotEmpty || _mk.marks.isNotEmpty;

  BugDraft get _asDraft => BugDraft(
    id: _id,
    at: _store.now,
    files: _files,
    project: _project,
    screen: _screen,
    section: joinSection(_section),
    note: _note.text,
    change: _change,
    level: _level,
    marks: [for (final m in _mk.marks) m.toJson()],
  );

  /// Drafts save themselves.
  void _keep() {
    _wait?.cancel();
    if (_done || !_dirty) return;
    _dirty = false;
    if (_worthKeeping) {
      unawaited(BugDrafts(_store).save(_asDraft));
    } else if (widget.draft == null) {
      unawaited(BugDrafts(_store).remove(_id));
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.paused) _keep();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _keep();
    _mk.dispose();
    _note.dispose();
    super.dispose();
  }

  TestRun _run() => _project == null
      ? TestRun.of(_store)
      : TestRun.forProject(_store, _project!);

  List<(int?, String)> _apps() {
    final sync = VibeSync.of(_store);
    return [
      (null, 'Calm Tasks'),
      for (final e in sync.links.entries)
        if (e.key != ownRepo)
          if (_store.index.list(e.value) case final l? when !l.archived)
            (l.id, l.name),
    ];
  }

  /// The next builds to pick from: number, and how many things are in it
  /// (Claude's plan plus what you've put there).
  List<({int build, int count})> _builds(TestRun run) {
    final sync = VibeSync.of(_store);
    final list = _project ?? sync.links[ownRepo];
    final snap = list == null ? null : sync.snapshotOf(list);
    final coming = snap == null
        ? const <int, int>{}
        : {
            for (final c in comingBuilds(
              withPlan(snap, planOverride(_store, list!)),
            ))
              c.build: c.items.length,
          };
    final later = run.later;
    return [
      for (final (i, b) in buildChoices(run).take(3).indexed)
        (
          build: b,
          count:
              (coming[b] ?? 0) +
              (i == 0 ? run.batchItems.ideas.length : 0) +
              (later[b]?.ideas.length ?? 0),
        ),
    ];
  }

  /// The picture with your marks (and their numbers), as a new file.
  Future<List<String>> _pictures() async {
    final path = await _mk.save('testrun_files', 'marked.png');
    if (path == null) return _files;
    return [path, ..._files.skip(1)];
  }

  /// Sends it, or puts it in [build] (0 = the next one).
  Future<void> _finish({required bool send, int build = 0}) async {
    if (_busy) return;
    setState(() => _busy = true);
    final run = _run();
    final files = await _pictures();
    final note = _note.text.trim();
    final where = joinSection(_section);
    final kind = _change ? 'Change' : 'Bug';
    final full = bugReportText(
      note: note,
      marks: _mk.groups(markMeanings(_store)),
      shortcuts: bugShortcuts(_store),
      touches: _mk.touches,
      device: [
        if (run.currentBuild > 0) '${run.appName} build ${run.currentBuild}',
        if (_device.isNotEmpty) _device,
      ].join(' · '),
    );
    final key = await run.addIdea(
      note.isEmpty ? (where.isEmpty ? '$kind report' : '$kind on $where') : note,
      bug: !_change,
      page: _screen.isEmpty ? null : _screen,
      brief: IdeaBrief(
        files: files,
        now: full,
        kind: _change ? 'change' : 'bug',
        areas: [
          if (_section.isNotEmpty)
            joinSection([
              run.appName,
              for (final x in _section)
                if (x != run.appName) x,
            ]),
        ],
      ),
    );
    if (key != null && _level != 5) await run.setIdeaLevel(key, _level);
    if (key != null && !send) {
      final next = nextBuildNumber(run);
      if (build == 0 || build == next) {
        await run.addToBatch([key]);
      } else {
        await run.planFor(key, build);
      }
    }
    _done = true;
    _wait?.cancel();
    await BugDrafts(_store).remove(_id);
    if (!mounted) return;
    final nav = Navigator.of(context);
    final messenger = ScaffoldMessenger.maybeOf(context);
    final store = _store;
    nav.pop();
    final idea = key == null ? null : run.ideaByKey(key);
    if (send && idea != null) {
      final ctx = appNavigator.currentContext ?? nav.context;
      if (ctx.mounted) await sendIdeas(ctx, run, [idea]);
      return;
    }
    messenger?.showSnackBar(
      SnackBar(
        persist: false,
        duration: const Duration(seconds: 10),
        content: Text(
          build == 0
              ? 'Added to ${nextBuildLabel(run)} ✓'
              : 'Added to build $build ✓',
        ),
        action: SnackBarAction(
          label: 'View',
          onPressed: () async {
            await TestRun.setActive(store, run.projectId);
            appNavigator.currentState?.push(TestRunScreen.route());
          },
        ),
      ),
    );
  }

  /// Save for later: a draft, as you left it.
  Future<void> _saveForLater() async {
    _done = true;
    _wait?.cancel();
    final d = _asDraft;
    await BugDrafts(_store).save(d, quiet: false);
    if (!mounted) return;
    final nav = Navigator.of(context);
    final messenger = ScaffoldMessenger.maybeOf(context);
    nav.pop();
    messenger?.showSnackBar(
      SnackBar(
        persist: false,
        duration: const Duration(seconds: 10),
        content: const Text('Saved in Drafts ✓'),
        action: SnackBarAction(
          label: 'Open',
          onPressed: () =>
              appNavigator.currentState?.push(BugReportPage.resume(d)),
        ),
      ),
    );
  }

  Future<void> _pickSection(TestRun run) async {
    final s = await pickSectionPath(
      context,
      roots: sectionsFor(_store, run),
      current: _section,
      here: _here,
    );
    if (s == null || !mounted) return;
    setState(() => _section = s);
    _touched();
  }

  @override
  Widget build(BuildContext context) {
    final run = _run();
    final apps = _apps();
    final app = apps
        .firstWhere((a) => a.$1 == _project, orElse: () => apps.first)
        .$2;
    final h = MediaQuery.sizeOf(context).height;
    final waiting = widget.draft != null
        ? const <BugDraft>[]
        : [
            for (final d in BugDrafts(_store).all)
              if (d.id != _id) d,
          ];
    return Scaffold(
      key: const ValueKey('bug-page'),
      backgroundColor: bg,
      appBar: AppBar(
        backgroundColor: bg,
        surfaceTintColor: Colors.transparent,
        foregroundColor: text,
        title: const Text(
          'Bug report',
          style: TextStyle(fontWeight: FontWeight.w800),
        ),
      ),
      body: SafeArea(
        // Not a lazy list: every part stays built while you scroll, so
        // the note, marks and touch points never lose their place.
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: [
                  PopupMenuButton<int>(
                    key: const ValueKey('bug-app'),
                    tooltip: 'Which app',
                    onSelected: (i) {
                      setState(() {
                        if (_project == apps[i].$1) return;
                        _project = apps[i].$1;
                        _build = 0;
                        _section = const [];
                      });
                      _touched();
                    },
                    itemBuilder: (_) => [
                      for (final (i, a) in apps.indexed)
                        PopupMenuItem(value: i, child: Text(a.$2)),
                    ],
                    child: _chip(Text('$app ▾')),
                  ),
                  if (run.currentBuild > 0)
                    _chip(Text('Build ${run.currentBuild}')),
                  if (_files.length > 1)
                    _chip(Text('+${_files.length - 1} more pictures')),
                ],
              ),
              if (waiting.isNotEmpty) ...[
                const SizedBox(height: 10),
                _draftOffer(waiting.first),
              ],
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(child: _kind(false, 'Bug', 'It didn\'t work')),
                  const SizedBox(width: 8),
                  Expanded(
                    child: _kind(true, 'Change', 'Works, not as intended'),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              if (_files.isNotEmpty)
                Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: panel,
                    borderRadius: BorderRadius.circular(18),
                    border: Border.all(color: line),
                  ),
                  child: MarkupBoard(controller: _mk, maxHeight: h * 0.46),
                ),
              for (final (i, m) in _mk.touchMarks.indexed) _touchRow(i + 1, m),
              _label('Section'),
              SectionLine(
                key: const ValueKey('bug-section'),
                path: _section,
                palette: p,
                onTap: () => _pickSection(run),
              ),
              _label('Priority'),
              Row(
                children: [
                  for (final (i, l) in ideaLevels.indexed) ...[
                    if (i > 0) const SizedBox(width: 8),
                    Expanded(child: _priority(l)),
                  ],
                ],
              ),
              _label('Note'),
              TextField(
                key: const ValueKey('bug-note'),
                controller: _note,
                minLines: 3,
                maxLines: 8,
                textCapitalization: TextCapitalization.sentences,
                style: TextStyle(color: text, height: 1.4),
                onChanged: (_) => setState(() {}),
                decoration: InputDecoration(
                  hintText: 'Anything the marks don\'t cover',
                  hintStyle: TextStyle(color: sub),
                  filled: true,
                  fillColor: panel,
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(14),
                    borderSide: BorderSide(color: line),
                  ),
                  enabledBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(14),
                    borderSide: BorderSide(color: line),
                  ),
                  focusedBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(14),
                    borderSide: BorderSide(color: hot, width: 1.5),
                  ),
                ),
              ),
              _label('Tags'),
              ShortcutChips(note: _note, onChanged: () => setState(() {})),
              const SizedBox(height: 20),
              FilledButton(
                key: const ValueKey('bug-send'),
                style: FilledButton.styleFrom(
                  backgroundColor: hot,
                  foregroundColor: Colors.white,
                  minimumSize: const Size.fromHeight(54),
                  textStyle: const TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                onPressed: _busy ? null : () => _finish(send: true),
                child: const Text('Send to chat'),
              ),
              const SizedBox(height: 12),
              _addToBuild(run),
              const SizedBox(height: 12),
              _later(),
              if (widget.asFeature != null || widget.asHint != null)
                Padding(
                  padding: const EdgeInsets.only(top: 6),
                  child: Wrap(
                    alignment: WrapAlignment.center,
                    children: [
                      if (widget.asFeature != null)
                        TextButton(
                          key: const ValueKey('bug-as-feature'),
                          onPressed: () {
                            Navigator.pop(context);
                            widget.asFeature!();
                          },
                          child: Text(
                            'It\'s a new idea instead',
                            style: TextStyle(color: sub),
                          ),
                        ),
                      if (widget.asHint != null)
                        TextButton(
                          key: const ValueKey('bug-as-hint'),
                          onPressed: () {
                            Navigator.pop(context);
                            widget.asHint!();
                          },
                          child: Text(
                            'Ask for a game hint instead',
                            style: TextStyle(color: hot),
                          ),
                        ),
                    ],
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _draftOffer(BugDraft d) => Material(
    color: p.chip,
    borderRadius: BorderRadius.circular(14),
    child: InkWell(
      key: const ValueKey('bug-draft-offer'),
      borderRadius: BorderRadius.circular(14),
      onTap: () =>
          Navigator.of(context).pushReplacement(BugReportPage.resume(d)),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(14, 10, 14, 10),
        child: Row(
          children: [
            Icon(Icons.schedule_rounded, color: hot, size: 20),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                'Unfinished: ${d.title}',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(color: text, fontSize: 14),
              ),
            ),
            const SizedBox(width: 8),
            Text(
              'Continue',
              style: TextStyle(color: hot, fontWeight: FontWeight.w700),
            ),
          ],
        ),
      ),
    ),
  );

  Widget _kind(bool change, String name, String what) {
    final on = _change == change;
    return Semantics(
      button: true,
      selected: on,
      child: GestureDetector(
        key: ValueKey(change ? 'bug-kind-change' : 'bug-kind-bug'),
        behavior: HitTestBehavior.opaque,
        onTap: () {
          setState(() => _change = change);
          _touched();
        },
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 180),
          constraints: const BoxConstraints(minHeight: 64),
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
          decoration: BoxDecoration(
            color: on ? p.chip : panel,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: on ? hot : line, width: on ? 2 : 1),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Text(
                name,
                style: TextStyle(
                  color: on ? hot : text,
                  fontSize: 16,
                  fontWeight: FontWeight.w700,
                ),
              ),
              Text(what, style: TextStyle(color: sub, fontSize: 13)),
            ],
          ),
        ),
      ),
    );
  }

  Widget _touchRow(int n, Mark m) {
    final t = m.touch ?? const TouchPoint();
    Widget lineOf(String name, String value, Color c) => Padding(
      padding: const EdgeInsets.only(top: 4),
      child: Text.rich(
        TextSpan(
          style: TextStyle(color: text, fontSize: 14.5, height: 1.35),
          children: [
            TextSpan(
              text: '$name ',
              style: TextStyle(color: c, fontWeight: FontWeight.w700),
            ),
            TextSpan(text: value.trim()),
          ],
        ),
      ),
    );
    final fill = t.animate ? animateColor : touchColor;
    return Padding(
      padding: const EdgeInsets.only(top: 10),
      child: Material(
        color: panel,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(14),
          side: BorderSide(color: line),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          key: ValueKey('bug-touch-$n'),
          onTap: () => editTouchPoint(context, _mk, m, p),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    CircleAvatar(
                      radius: 13,
                      backgroundColor: fill,
                      child: Text(
                        '$n',
                        style: TextStyle(
                          color: t.animate ? text : Colors.white,
                          fontSize: 13,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        t.gesture,
                        style: TextStyle(
                          color: text,
                          fontSize: 15,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                    Text(
                      'Edit',
                      style: TextStyle(color: hot, fontWeight: FontWeight.w600),
                    ),
                  ],
                ),
                if (t.want.trim().isNotEmpty)
                  lineOf('Expected:', t.want, const Color(0xFF1B7F4B)),
                if (t.got.trim().isNotEmpty)
                  lineOf('Happened:', t.got, const Color(0xFFB4480F)),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _priority(int l) {
    final on = _level == l;
    final c = l == 5 ? sub : ideaColor(l);
    return Semantics(
      button: true,
      selected: on,
      child: GestureDetector(
        key: ValueKey('bug-level-$l'),
        behavior: HitTestBehavior.opaque,
        onTap: () {
          setState(() => _level = l);
          _touched();
        },
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 180),
          height: 48,
          alignment: Alignment.center,
          padding: const EdgeInsets.symmetric(horizontal: 4),
          decoration: BoxDecoration(
            color: on ? c.withValues(alpha: 0.13) : panel,
            borderRadius: BorderRadius.circular(24),
            border: Border.all(color: on ? c : line, width: on ? 2 : 1),
          ),
          child: FittedBox(
            fit: BoxFit.scaleDown,
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                PriorityDot(l, idea: true),
                const SizedBox(width: 5),
                Text(
                  ideaLevelName(l),
                  style: TextStyle(
                    color: text,
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  /// Add to build N, and ▾ to pick one of the next three.
  Widget _addToBuild(TestRun run) {
    final all = _builds(run);
    final limit = planLimit(_store);
    // A full build is skipped, unless it's urgent or you picked it.
    final auto =
        (_level == urgentLevel
            ? null
            : all.where((b) => b.count < limit).firstOrNull) ??
        all.firstOrNull;
    final pick = all.where((b) => b.build == _build).firstOrNull ?? auto;
    final label = pick == null
        ? 'Add to the next build'
        : 'Add to build ${pick.build}';
    return Material(
      color: panel,
      clipBehavior: Clip.antiAlias,
      shape: StadiumBorder(side: BorderSide(color: hot)),
      child: Row(
        children: [
          Expanded(
            child: InkWell(
              key: const ValueKey('bug-build'),
              onTap: _busy
                  ? null
                  : () => _finish(send: false, build: pick?.build ?? 0),
              child: Container(
                height: 52,
                alignment: Alignment.center,
                padding: EdgeInsets.only(left: all.length > 1 ? 52 : 0),
                child: Text(
                  label,
                  style: TextStyle(
                    color: hot,
                    fontSize: 16,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ),
          ),
          if (all.length > 1)
            ColoredBox(
              color: p.chip,
              child: PopupMenuButton<int>(
                key: const ValueKey('bug-build-pick'),
                tooltip: 'Choose a build',
                position: PopupMenuPosition.under,
                onSelected: (b) => setState(() => _build = b),
                itemBuilder: (_) => [
                  for (final (i, b) in all.indexed)
                    CheckedPopupMenuItem(
                      key: ValueKey('bug-build-${b.build}'),
                      value: b.build,
                      checked: b.build == pick?.build,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            'Build ${b.build}',
                            style: const TextStyle(fontWeight: FontWeight.w700),
                          ),
                          Text(
                            '${i == 0 ? 'Next · ' : ''}'
                            '${b.count == 0 ? 'Empty' : '${b.count} of $limit items'}',
                            style: const TextStyle(fontSize: 13),
                          ),
                        ],
                      ),
                    ),
                ],
                child: SizedBox(
                  width: 52,
                  height: 52,
                  child: Icon(Icons.expand_more_rounded, color: hot),
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _later() => Material(
    color: panel,
    shape: RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(16),
      side: BorderSide(color: line),
    ),
    clipBehavior: Clip.antiAlias,
    child: InkWell(
      key: const ValueKey('bug-save'),
      onTap: _busy ? null : _saveForLater,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        child: Row(
          children: [
            Icon(Icons.schedule_rounded, color: hot),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Save for later',
                    style: TextStyle(
                      color: text,
                      fontSize: 15,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  Text(
                    'Saves a draft you can finish any time',
                    style: TextStyle(color: sub, fontSize: 13),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    ),
  );

  Widget _chip(Widget child) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
    decoration: BoxDecoration(
      color: panel,
      borderRadius: BorderRadius.circular(99),
      border: Border.all(color: line),
    ),
    child: DefaultTextStyle.merge(
      style: TextStyle(
        color: text,
        fontWeight: FontWeight.w700,
        fontSize: 12.5,
      ),
      child: child,
    ),
  );

  Widget _label(String t) => Padding(
    padding: const EdgeInsets.fromLTRB(2, 18, 0, 8),
    child: Text(
      t,
      style: TextStyle(
        color: text,
        fontSize: 16,
        fontWeight: FontWeight.w600,
      ),
    ),
  );
}

/// Build 323: your # shortcuts as chips under a note (bug report and
/// render pages). Tapping one types it; ＋ shortcut edits the list.
class ShortcutChips extends StatelessWidget {
  const ShortcutChips({
    super.key,
    required this.note,
    required this.onChanged,
    this.palette = MarkupPalette.bug,
    this.on = const Color(0xFF2F6BFF),
    this.ink = const Color(0xFF2F6BFF),
  });
  final TextEditingController note;
  final VoidCallback onChanged;
  final MarkupPalette palette;

  /// A used tag's fill, and the tags' text color.
  final Color on;
  final Color ink;

  /// Takes #[tag] out of the note again.
  void _remove(String tag) {
    note.text = note.text
        .replaceAll(
          RegExp(
            '(^|\\s)#${RegExp.escape(tag)}(?![A-Za-z0-9-])',
            caseSensitive: false,
          ),
          ' ',
        )
        .replaceAll(RegExp(r'[ \t]{2,}'), ' ')
        .trim();
    note.selection = TextSelection.collapsed(offset: note.text.length);
    onChanged();
  }

  void _insert(String tag) {
    final t = note.text;
    final add = '${t.isEmpty || t.endsWith(' ') ? '' : ' '}#$tag ';
    note.text = t + add;
    note.selection = TextSelection.collapsed(offset: note.text.length);
    onChanged();
  }

  @override
  Widget build(BuildContext context) {
    final p = palette;
    final shortcuts = bugShortcuts(StoreScope.of(context));
    return Wrap(
      spacing: 7,
      runSpacing: 7,
      children: [
        for (final s in shortcuts)
          Builder(
            builder: (context) {
              final used = usedShortcuts(note.text, [s]).isNotEmpty;
              return Tooltip(
                message: s.means,
                child: ActionChip(
                  key: ValueKey('bug-tag-${s.tag}'),
                  label: Text('#${s.tag}'),
                  labelStyle: TextStyle(
                    color: used ? p.onHot : ink,
                    fontFamily: p.font,
                    fontWeight: FontWeight.w700,
                  ),
                  // Build 334: `color` wins over the app's chip theme
                  // (it made these pale and hard to read).
                  color: WidgetStatePropertyAll(used ? on : p.chip),
                  side: p.outline == null
                      ? BorderSide.none
                      : BorderSide(color: used ? on : p.outline!),
                  shadowColor: used && p.glow && p.outline != null ? on : null,
                  elevation: used && p.glow && p.outline != null ? 3 : 0,
                  shape: const StadiumBorder(),
                  onPressed: () => used ? _remove(s.tag) : _insert(s.tag),
                ),
              );
            },
          ),
        ActionChip(
          key: const ValueKey('bug-shortcuts-edit'),
          label: const Text('＋ New tag'),
          labelStyle: TextStyle(color: p.sub, fontFamily: p.font),
          color: const WidgetStatePropertyAll(Colors.transparent),
          side: BorderSide(color: p.outline ?? const Color(0xFF6D67A8)),
          shape: const StadiumBorder(),
          onPressed: () async {
            await openBugShortcuts(context);
            onChanged();
          },
        ),
      ],
    );
  }
}

/// Your # shortcuts: add, change, remove.
Future<void> openBugShortcuts(BuildContext context) => Navigator.of(context)
    .push(MaterialPageRoute<void>(builder: (_) => const BugShortcutsPage()));

class BugShortcutsPage extends StatefulWidget {
  const BugShortcutsPage({super.key});

  @override
  State<BugShortcutsPage> createState() => _BugShortcutsPageState();
}

class _BugShortcutsPageState extends State<BugShortcutsPage> {
  Future<void> _edit([BugShortcut? s]) async {
    final store = StoreScope.read(context);
    final tag = TextEditingController(text: s?.tag ?? '');
    final means = TextEditingController(text: s?.means ?? '');
    final ok = await showDialog<bool>(
      context: context,
      builder: (d) => AlertDialog(
        title: Text(s == null ? 'New shortcut' : 'Change #${s.tag}'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              key: const ValueKey('shortcut-tag'),
              controller: tag,
              decoration: const InputDecoration(
                labelText: 'Shortcut',
                prefixText: '#',
              ),
            ),
            TextField(
              key: const ValueKey('shortcut-means'),
              controller: means,
              minLines: 1,
              maxLines: 3,
              decoration: const InputDecoration(labelText: 'What it means'),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(d, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            key: const ValueKey('shortcut-save'),
            onPressed: () => Navigator.pop(d, true),
            child: const Text('Save'),
          ),
        ],
      ),
    );
    final t = cleanTag(tag.text), m = means.text.trim();
    tag.dispose();
    means.dispose();
    if (ok != true || t.isEmpty || m.isEmpty) return;
    final all = bugShortcuts(store)
      ..removeWhere((x) => x.tag == t || x.tag == s?.tag);
    final at = s == null
        ? -1
        : bugShortcuts(store).indexWhere((x) => x.tag == s.tag);
    all.insert(at < 0 || at > all.length ? all.length : at, BugShortcut(t, m));
    await saveBugShortcuts(store, all);
    if (mounted) setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final store = StoreScope.of(context);
    final all = bugShortcuts(store);
    return Scaffold(
      key: const ValueKey('bug-shortcuts'),
      appBar: AppBar(title: const Text('# Shortcuts')),
      floatingActionButton: FloatingActionButton.extended(
        key: const ValueKey('shortcut-add'),
        onPressed: _edit,
        icon: const Icon(Icons.add_rounded),
        label: const Text('Add a shortcut'),
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(12, 8, 12, 96),
        children: [
          const Padding(
            padding: EdgeInsets.fromLTRB(6, 0, 6, 10),
            child: Text(
              'Use these in bug report notes. Send spells out what each one '
              'means, so Claude always knows.',
            ),
          ),
          for (final s in all)
            Card(
              child: ListTile(
                key: ValueKey('shortcut-${s.tag}'),
                title: Text(
                  '#${s.tag}',
                  style: const TextStyle(fontWeight: FontWeight.w800),
                ),
                subtitle: Text(s.means),
                onTap: () => _edit(s),
                trailing: IconButton(
                  tooltip: 'Remove',
                  icon: const Icon(Icons.close_rounded),
                  onPressed: () async {
                    await saveBugShortcuts(store, [
                      for (final x in all)
                        if (x.tag != s.tag) x,
                    ]);
                    if (mounted) setState(() {});
                  },
                ),
              ),
            ),
        ],
      ),
    );
  }
}
