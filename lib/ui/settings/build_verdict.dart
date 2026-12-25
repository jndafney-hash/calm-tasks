import 'package:material_ui/material_ui.dart';

import '../../core/testrun.dart';
import '../../data/test_run.dart';
import '../../data/vibe_sync.dart';
import '../store_scope.dart';
import '../widgets/keep_place.dart' show Draft;
import 'report_route.dart';

const _pass = Color(0xFF2F8F5B);
const _meh = Color(0xFFE0A21E);

/// "Tested it" on a project's build: ✓ worked, − not quite, ✗ failed,
/// with notes, what you expected, what happened and quick tags. Saved in
/// the project's Test Run; Send gives Claude the lot. True if saved.
Future<bool> showBuildVerdict(
  BuildContext context, {
  required TestRun run,
  required int build,
  int? listId,
  String? startAt,
}) async {
  final saved = await showModalBottomSheet<bool>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    // Build 245: tall, like a page, from the ready box.
    constraints: const BoxConstraints(maxWidth: 640),
    builder: (c) => _BuildVerdictSheet(
      run: run,
      build: build,
      listId: listId,
      startAt: startAt,
    ),
  );
  return saved == true;
}

class _BuildVerdictSheet extends StatefulWidget {
  const _BuildVerdictSheet({
    required this.run,
    required this.build,
    this.listId,
    this.startAt,
  });
  final TestRun run;
  final int build;
  final int? listId;

  /// The case to start at (outlined, scrolled to, steps open).
  final String? startAt;

  @override
  State<_BuildVerdictSheet> createState() => _BuildVerdictSheetState();
}

class _BuildVerdictSheetState extends State<_BuildVerdictSheet> {
  late final BuildVerdict? _was = widget.run.buildVerdict(widget.build);
  late Verdict? _v = _was?.verdict;

  /// The build's changes (its test cases), checked one by one first.
  late final List<TestCase> _cases = [
    for (final c in widget.run.cases)
      if (c.build == widget.build) c,
  ];

  /// Page 0 = the checklist, 1 = the result (straight to 1 if no cases).
  late int _page = _cases.isEmpty ? 1 : 0;
  late String? _open = widget.startAt;
  final _startKey = GlobalKey();

  @override
  void initState() {
    super.initState();
    if (widget.startAt != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        final c = _startKey.currentContext;
        if (c != null && c.mounted) {
          Scrollable.ensureVisible(
            c,
            duration: const Duration(milliseconds: 300),
            alignment: 0.2,
          );
        }
      });
    }
  }

  /// Delete (build 245): the report goes to the Trash can, Undo for a
  /// few seconds; the changelog lists the build under Deleted.
  Future<void> _delete() async {
    final messenger = ScaffoldMessenger.maybeOf(context);
    final nav = Navigator.of(context);
    final run = widget.run;
    final b = widget.build;
    final was = await run.deleteBuildReport(b);
    nav.pop(false);
    messenger
      ?..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text('Build $b test deleted'),
          action: SnackBarAction(
            key: const ValueKey('bv-undo-delete'),
            label: 'Undo',
            onPressed: () => run.restoreBuildReport(b, was),
          ),
        ),
      );
  }

  /// No test cases: the build's change lines as a checklist (build 251),
  /// the same check marks as the ready box (`ready.lines.<id>.<build>`).
  Widget _changeChecklist(BuildContext context, List<String> changes) {
    final store = StoreScope.of(context);
    final key = 'ready.lines.${widget.listId}.${widget.build}';
    final done = {
      for (final x in (store.pref(key) ?? '').split(',')) ?int.tryParse(x),
    };
    final scheme = Theme.of(context).colorScheme;
    return Container(
      key: const ValueKey('bv-changes'),
      padding: const EdgeInsets.fromLTRB(8, 10, 12, 8),
      decoration: BoxDecoration(
        color: scheme.surfaceContainerLow,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.only(left: 6, bottom: 4),
            child: Text(
              'IN THIS BUILD · ${done.where((i) => i < changes.length).length} '
              'of ${changes.length} checked',
              style: TextStyle(
                fontSize: 12,
                letterSpacing: 0.8,
                fontWeight: FontWeight.w700,
                color: scheme.onSurfaceVariant,
              ),
            ),
          ),
          for (final (i, c) in changes.indexed)
            InkWell(
              key: ValueKey('bv-change-$i'),
              borderRadius: BorderRadius.circular(10),
              onTap: () {
                final n = {...done};
                if (!n.remove(i)) n.add(i);
                store.setPref(key, (n.toList()..sort()).join(','));
              },
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 5, horizontal: 4),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Icon(
                      done.contains(i)
                          ? Icons.check_box_rounded
                          : Icons.check_box_outline_blank_rounded,
                      size: 21,
                      color: done.contains(i) ? _pass : scheme.outline,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(c, style: const TextStyle(fontSize: 14)),
                    ),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }

  /// "In this build": every change as a checklist with how it went.
  Widget _summary(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final total = _cases.length;
    final works = [
      for (final c in _cases)
        if (widget.run.resultOf(c.id).verdict == Verdict.works) c,
    ].length;
    return Container(
      key: const ValueKey('bv-summary'),
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
      decoration: BoxDecoration(
        color: scheme.surfaceContainerLow,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'IN THIS BUILD',
            style: TextStyle(
              fontSize: 12,
              letterSpacing: 0.8,
              fontWeight: FontWeight.w700,
              color: scheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            '$works of $total work${total == 1 && works == 1 ? 's' : ''}',
            key: const ValueKey('bv-summary-count'),
            style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w900),
          ),
          const SizedBox(height: 6),
          ClipRRect(
            borderRadius: BorderRadius.circular(9),
            child: LinearProgressIndicator(
              value: total == 0 ? 0 : works / total,
              minHeight: 7,
              color: _pass,
              backgroundColor: _pass.withValues(alpha: 0.15),
            ),
          ),
          const SizedBox(height: 6),
          for (final c in _cases)
            Padding(
              padding: const EdgeInsets.only(top: 4),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Icon(
                    switch (widget.run.resultOf(c.id).verdict) {
                      Verdict.works => Icons.check_box_rounded,
                      Verdict.partly => Icons.indeterminate_check_box_rounded,
                      Verdict.problem => Icons.disabled_by_default_rounded,
                      null => Icons.check_box_outline_blank_rounded,
                    },
                    size: 19,
                    color: switch (widget.run.resultOf(c.id).verdict) {
                      Verdict.works => _pass,
                      Verdict.partly => _meh,
                      Verdict.problem => scheme.error,
                      null => scheme.outline,
                    },
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      c.title,
                      style: const TextStyle(fontSize: 13.5),
                    ),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }

  final Set<String> _skipped = {};
  final Map<String, TextEditingController> _notes = {};
  ReportRoute? _route;

  TextEditingController _noteFor(TestCase c) => _notes[c.id] ??=
      TextEditingController(text: widget.run.resultOf(c.id).note);

  List<Verdict?> get _verdicts => [
    for (final c in _cases)
      if (!_skipped.contains(c.id)) widget.run.resultOf(c.id).verdict,
  ];

  Future<void> _toResult() async {
    for (final c in _cases) {
      final t = _notes[c.id]?.text.trim();
      if (t != null && t != widget.run.resultOf(c.id).note) {
        await widget.run.note(c.id, t);
      }
    }
    final vs = _verdicts.whereType<Verdict>().toList();
    setState(() {
      _page = 1;
      _v ??= vs.isEmpty
          ? null
          : vs.contains(Verdict.problem)
          ? Verdict.problem
          : vs.every((v) => v == Verdict.works)
          ? Verdict.works
          : Verdict.partly;
    });
  }

  String _report(BuildVerdict v) {
    final b = StringBuffer(
      buildVerdictReport(widget.run.appName, widget.build, v),
    );
    final lines = [
      for (final c in _cases)
        if (widget.run.resultOf(c.id).verdict case final cv?)
          '${switch (cv) {
                Verdict.works => '✓',
                Verdict.partly => '− Not quite:',
                Verdict.problem => '✗',
              }} ${c.title}'
              '${widget.run.resultOf(c.id).note.isEmpty || cv == Verdict.works ? '' : ': “${widget.run.resultOf(c.id).note}”'}',
    ];
    if (lines.isNotEmpty) b.write('\n\nChanges checked:\n${lines.join('\n')}');
    return b.toString();
  }

  late final _note = TextEditingController(text: _was?.note ?? '');
  late final _expected = TextEditingController(text: _was?.expected ?? '');
  late final _happened = TextEditingController(text: _was?.happened ?? '');
  late final _tags = {...?_was?.tags};

  /// Build 330: half-written notes stay with this build until saved.
  late final _drafts = [
    for (final (k, c) in [
      ('note', _note),
      ('expected', _expected),
      ('happened', _happened),
    ])
      Draft(
        StoreScope.read(context),
        'verdict.${widget.run.projectId ?? 0}.${widget.build}.$k',
        c,
      ),
  ];

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _drafts;
  }

  @override
  void dispose() {
    for (final d in _drafts) {
      d.dispose();
    }
    for (final t in _notes.values) {
      t.dispose();
    }
    _note.dispose();
    _expected.dispose();
    _happened.dispose();
    super.dispose();
  }

  BuildVerdict get _value => BuildVerdict(
    verdict: _v!,
    note: _note.text.trim(),
    expected: _expected.text.trim(),
    happened: _happened.text.trim(),
    tags: [
      for (final t in buildVerdictTags)
        if (_tags.contains(t)) t,
    ],
    at: StoreScope.read(context).now,
  );

  Future<void> _save({bool send = false}) async {
    final store = StoreScope.read(context);
    final nav = Navigator.of(context);
    final v = _value;
    await widget.run.setBuildVerdict(widget.build, v);
    for (final d in _drafts) {
      d.sent();
    }
    if (widget.listId != null) {
      await VibeSync.of(store).markTested(widget.listId!, widget.build);
    }
    final route = send ? ReportRoute.sendNow : _route;
    if (route != null && mounted) {
      final bad = [
        for (final c in _cases)
          if (widget.run.resultOf(c.id).verdict?.bad == true) c.id,
      ];
      await routeReport(
        context,
        widget.run,
        route,
        text: _report(v),
        keys: bad,
        page: 'Build ${widget.build}',
      );
    }
    nav.pop(true);
  }

  Widget _choice(Verdict v, IconData icon, String label, Color color) {
    final on = _v == v;
    return Expanded(
      child: AnimatedScale(
        scale: on ? 1.05 : 1,
        duration: const Duration(milliseconds: 220),
        curve: Curves.easeOutBack,
        child: OutlinedButton(
          key: ValueKey('bv-${v.name}'),
          style: OutlinedButton.styleFrom(
            backgroundColor: on ? color : color.withValues(alpha: 0.08),
            foregroundColor: on ? Colors.white : color,
            side: BorderSide(color: color.withValues(alpha: 0.6)),
            padding: const EdgeInsets.symmetric(vertical: 12),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(16),
            ),
          ),
          onPressed: () => setState(() => _v = v),
          child: Column(
            children: [
              Icon(icon, size: 28),
              FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(
                  label,
                  style: const TextStyle(fontWeight: FontWeight.w700),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _caseRow(TestCase c) {
    final scheme = Theme.of(context).colorScheme;
    final r = widget.run.resultOf(c.id);
    final skip = _skipped.contains(c.id);
    final open = _open == c.id || r.verdict?.bad == true;
    final steps = c.checklist;
    Future<void> set(Verdict? v) async {
      _skipped.remove(c.id);
      await widget.run.mark(c.id, r.verdict == v ? null : v);
      setState(() {});
    }

    final start = widget.startAt == c.id;
    return Card(
      key: start ? _startKey : ValueKey('bvc-${c.id}'),
      margin: const EdgeInsets.only(bottom: 8),
      shape: start
          ? RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(12),
              side: const BorderSide(color: Color(0xFFC09535), width: 2),
            )
          : null,
      child: AnimatedSize(
        duration: const Duration(milliseconds: 220),
        curve: Curves.easeOutCubic,
        alignment: Alignment.topCenter,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(12, 8, 8, 10),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Expanded(
                    child: InkWell(
                      key: ValueKey('bvc-open-${c.id}'),
                      borderRadius: BorderRadius.circular(8),
                      onTap: () =>
                          setState(() => _open = _open == c.id ? null : c.id),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(vertical: 4),
                        child: Text(
                          c.title,
                          style: TextStyle(
                            fontWeight: FontWeight.w700,
                            color: skip ? scheme.onSurfaceVariant : null,
                            decoration: skip
                                ? TextDecoration.lineThrough
                                : null,
                          ),
                        ),
                      ),
                    ),
                  ),
                  VerdictDot(
                    key: ValueKey('bvc-ok-${c.id}'),
                    icon: Icons.check_rounded,
                    color: _pass,
                    label: 'Worked',
                    on: r.verdict == Verdict.works,
                    onTap: () => set(Verdict.works),
                  ),
                  const SizedBox(width: 6),
                  VerdictDot(
                    key: ValueKey('bvc-no-${c.id}'),
                    icon: Icons.close_rounded,
                    color: scheme.error,
                    label: 'Didn’t work',
                    on: r.verdict == Verdict.problem,
                    onTap: () => set(Verdict.problem),
                  ),
                  const SizedBox(width: 6),
                  VerdictDot(
                    key: ValueKey('bvc-skip-${c.id}'),
                    icon: Icons.remove_rounded,
                    color: _meh,
                    label: 'Skip',
                    on: skip,
                    onTap: () async {
                      if (r.verdict != null) await widget.run.mark(c.id, null);
                      setState(
                        () => skip ? _skipped.remove(c.id) : _skipped.add(c.id),
                      );
                    },
                  ),
                ],
              ),
              if (_open == c.id) ...[
                for (final (i, st) in steps.indexed)
                  InkWell(
                    onTap: () async {
                      await widget.run.tickStep(c.id, i, !r.ticked.contains(i));
                      final now = widget.run.resultOf(c.id);
                      // Every step ticked = it worked.
                      if (now.ticked.length >= steps.length &&
                          now.verdict == null) {
                        await widget.run.mark(c.id, Verdict.works);
                      }
                      setState(() {});
                    },
                    child: Row(
                      children: [
                        Checkbox(
                          key: ValueKey('bvc-step-${c.id}-$i'),
                          value: r.ticked.contains(i),
                          activeColor: _pass,
                          onChanged: null,
                        ),
                        Expanded(child: Text(st)),
                      ],
                    ),
                  ),
                if (c.expect.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(4, 2, 4, 0),
                    child: Text(
                      'Expect: ${c.expect}',
                      style: TextStyle(
                        fontSize: 12.5,
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
                  ),
              ],
              if (open)
                Padding(
                  padding: const EdgeInsets.only(top: 8, right: 4),
                  child: TextField(
                    key: ValueKey('bvc-note-${c.id}'),
                    controller: _noteFor(c),
                    minLines: 1,
                    maxLines: 4,
                    textCapitalization: TextCapitalization.sentences,
                    decoration: InputDecoration(
                      isDense: true,
                      hintText: r.verdict?.bad == true
                          ? 'What went wrong?'
                          : 'Notes (optional)',
                      border: const OutlineInputBorder(),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _checklist(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final scheme = Theme.of(context).colorScheme;
    final total = _cases.length - _skipped.length;
    final done = _verdicts.whereType<Verdict>().length;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          'How did ${widget.run.appName} build ${widget.build} go?',
          style: text.titleLarge,
        ),
        Text(
          '${_cases.length} change${_cases.length == 1 ? '' : 's'} to check',
          style: TextStyle(color: scheme.onSurfaceVariant),
        ),
        const SizedBox(height: 10),
        Row(
          children: [
            Expanded(
              child: VerdictBar(verdicts: _verdicts, total: total),
            ),
            const SizedBox(width: 10),
            Text('$done of $total', key: const ValueKey('bvc-count')),
          ],
        ),
        const SizedBox(height: 10),
        for (final c in _cases) _caseRow(c),
        const SizedBox(height: 6),
        Row(
          children: [
            Expanded(
              child: OutlinedButton(
                key: const ValueKey('bv-later'),
                onPressed: () => Navigator.pop(context, false),
                child: const Text('Later'),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: FilledButton(
                key: const ValueKey('bv-next'),
                onPressed: _toResult,
                child: const Text('Next ›'),
              ),
            ),
          ],
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    if (_page == 0) {
      return Padding(
        padding: EdgeInsets.only(
          bottom: MediaQuery.viewInsetsOf(context).bottom,
        ),
        child: SafeArea(
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 16),
            child: _checklist(context),
          ),
        ),
      );
    }
    final changes = widget.run.changesIn(widget.build);
    final bad = _v != null && _v != Verdict.works;
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                'How did ${widget.run.appName} build ${widget.build} go?',
                style: text.titleLarge,
              ),
              if (_cases.isNotEmpty) ...[
                const SizedBox(height: 10),
                _summary(context),
              ] else if (changes.isNotEmpty) ...[
                const SizedBox(height: 10),
                _changeChecklist(context, changes),
              ],
              const SizedBox(height: 14),
              Row(
                children: [
                  _choice(Verdict.works, Icons.check_rounded, 'Works', _pass),
                  const SizedBox(width: 8),
                  _choice(
                    Verdict.partly,
                    Icons.remove_rounded,
                    'Not quite',
                    _meh,
                  ),
                  const SizedBox(width: 8),
                  _choice(
                    Verdict.problem,
                    Icons.close_rounded,
                    'Failed',
                    Theme.of(context).colorScheme.error,
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: [
                  for (final t in buildVerdictTags)
                    FilterChip(
                      key: ValueKey('bv-tag-$t'),
                      shape: const StadiumBorder(),
                      label: Text(t),
                      selected: _tags.contains(t),
                      onSelected: (on) =>
                          setState(() => on ? _tags.add(t) : _tags.remove(t)),
                    ),
                ],
              ),
              AnimatedSize(
                duration: const Duration(milliseconds: 240),
                curve: Curves.easeOutCubic,
                child: bad
                    ? Column(
                        children: [
                          const SizedBox(height: 10),
                          TextField(
                            key: const ValueKey('bv-expected'),
                            controller: _expected,
                            minLines: 1,
                            maxLines: 4,
                            decoration: const InputDecoration(
                              labelText: 'What I expected',
                            ),
                          ),
                          const SizedBox(height: 8),
                          TextField(
                            key: const ValueKey('bv-happened'),
                            controller: _happened,
                            minLines: 1,
                            maxLines: 4,
                            decoration: const InputDecoration(
                              labelText: 'What happened',
                            ),
                          ),
                        ],
                      )
                    : const SizedBox(width: double.infinity),
              ),
              const SizedBox(height: 8),
              TextField(
                key: const ValueKey('bv-note'),
                controller: _note,
                minLines: 1,
                maxLines: 5,
                decoration: const InputDecoration(labelText: 'Notes'),
              ),
              const SizedBox(height: 12),
              ReportRoutePicker(
                key: const ValueKey('bv-route'),
                app: widget.run.appName,
                value: _route,
                keyPrefix: 'bv-to',
                onChanged: (r) => setState(() => _route = r),
              ),
              Align(
                alignment: Alignment.centerLeft,
                child: TextButton.icon(
                  key: const ValueKey('bv-delete'),
                  style: TextButton.styleFrom(
                    foregroundColor: Theme.of(context).colorScheme.error,
                  ),
                  onPressed: _delete,
                  icon: const Icon(Icons.delete_outline_rounded, size: 18),
                  label: const Text('Delete this test'),
                ),
              ),
              const SizedBox(height: 4),
              FilledButton(
                key: const ValueKey('bv-save'),
                onPressed: _v == null ? null : _save,
                child: Text(switch (_route) {
                  null => 'Save',
                  ReportRoute.nextBuild => 'Save + add to next build',
                  ReportRoute.sendNow => 'Save + send now',
                  ReportRoute.later => 'Save + keep for later',
                }),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// A build's result as a small colored mark (for banners and lists).
Widget buildVerdictMark(BuildVerdict v, {double size = 18}) {
  final (icon, color) = switch (v.verdict) {
    Verdict.works => (Icons.check_circle_rounded, _pass),
    Verdict.partly => (Icons.remove_circle_rounded, _meh),
    Verdict.problem => (Icons.cancel_rounded, const Color(0xFFD0453C)),
  };
  return Icon(icon, color: color, size: size);
}
