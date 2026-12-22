import 'dart:io';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/dates.dart';
import '../../core/testrun.dart';
import '../../core/update_info.dart';
import '../../data/test_run.dart';
import '../../platform/file_vault.dart';
import '../../platform/links.dart';
import '../store_scope.dart';
import '../widgets/big_add_button.dart';
import '../widgets/bubble_card.dart';

const _ok = Color(0xFF2F8F5B);

/// Settings › Test run: your case log. Ideas (#testrun anywhere, or typed
/// here) go to Claude in batches; each build's test cases get ✓ / ✗ and
/// notes, and the report goes to Claude too (Android's share sheet).
class TestRunScreen extends StatelessWidget {
  const TestRunScreen({super.key, this.tab = 0});
  final int tab;

  static Route<void> route({int tab = 0}) =>
      MaterialPageRoute(builder: (_) => TestRunScreen(tab: tab));

  @override
  Widget build(BuildContext context) {
    final t = TestRun.of(StoreScope.of(context));
    return ListenableBuilder(
      listenable: t,
      builder: (context, _) => DefaultTabController(
        length: 2,
        initialIndex: tab,
        child: Scaffold(
          appBar: AppBar(
            title: const Text('Test Run'),
            actions: [
              // Sent ideas and reports live here, out of the way.
              IconButton(
                tooltip: 'Sent',
                onPressed: () => Navigator.of(context).push(SentScreen.route()),
                icon: Badge(
                  isLabelVisible: t.sentCases.isNotEmpty || t.sentIdeas > 0,
                  label: Text('${t.sentCases.length + t.sentIdeas}'),
                  child: const Icon(Icons.inventory_2_outlined),
                ),
              ),
              const SizedBox(width: 4),
            ],
            bottom: TabBar(
              tabs: [
                Tab(text: 'Ideas${t.unsent == 0 ? '' : ' · ${t.unsent}'}'),
                Tab(text: 'Testing · ${t.checked}/${t.active.length}'),
              ],
            ),
          ),
          body: TabBarView(
            children: [
              _Ideas(run: t),
              _Cases(run: t),
            ],
          ),
        ),
      ),
    );
  }
}

/// Opens the share sheet (pick Claude); copies instead if it can't.
Future<bool> sendToClaude(
  BuildContext context,
  String text, {
  List<String> files = const [],
}) async {
  final messenger = ScaffoldMessenger.of(context);
  final ok = await Links.share(text, files: files);
  if (!ok) {
    await Clipboard.setData(ClipboardData(text: text));
    messenger.showSnackBar(
      SnackBar(
        content: Text(
          files.isEmpty
              ? 'Copied. Paste it to Claude.'
              : 'Copied. Paste it to Claude and attach the files.',
        ),
      ),
    );
  }
  return true;
}

class _Ideas extends StatefulWidget {
  const _Ideas({required this.run});
  final TestRun run;

  @override
  State<_Ideas> createState() => _IdeasState();
}

class _IdeasState extends State<_Ideas> {
  late final _add = TextEditingController(text: widget.run.draft('idea'));

  Future<void> _addIdea() async {
    final t = _add.text;
    if (t.trim().isEmpty) return;
    _add.clear();
    await widget.run.addIdea(t);
    await widget.run.setDraft('idea', '');
  }

  final _picked = <String>{};
  bool _showMade = false;

  @override
  void dispose() {
    _add.dispose();
    super.dispose();
  }

  Future<void> _send(List<Suggestion> batch) async {
    final text = suggestionReport(batch, build: appBuild);
    await sendToClaude(
      context,
      text,
      files: [for (final s in batch) ...s.brief.files],
    );
    if (!mounted) return;
    final keys = batch.map((s) => s.key).toList();
    await widget.run.markSent(keys);
    setState(_picked.clear);
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(
            'Moved ${keys.length == 1 ? 'it' : 'them'} to Sent (box icon, top right)',
          ),
          action: SnackBarAction(
            label: 'Undo',
            onPressed: () => widget.run.markSent(keys, sent: false),
          ),
        ),
      );
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final all = widget.run.suggestions;
    final fresh = [
      for (final s in all)
        if (s.sentAt == null && s.caseId == null) s,
    ];
    final made = [
      for (final s in all)
        if (s.caseId != null) s,
    ];
    _picked.removeWhere((k) => !fresh.any((s) => s.key == k));
    final batch = [
      for (final s in fresh)
        if (_picked.contains(s.key)) s,
    ];
    return Scaffold(
      floatingActionButtonLocation: FloatingActionButtonLocation.centerFloat,
      floatingActionButton: batch.isEmpty
          ? null
          : FloatingActionButton.extended(
              shape: const StadiumBorder(),
              onPressed: () => _send(batch),
              icon: const Icon(Icons.send_rounded),
              label: Text('Send ${batch.length} to Claude'),
            ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 120),
        children: [
          BigAddButton(
            icon: Icons.lightbulb_outline_rounded,
            label: 'New idea',
            onPressed: () => Navigator.of(context).push(IdeaEditor.route()),
          ),
          const SizedBox(height: 12),
          BubbleCard(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 6, 6, 6),
              child: TextField(
                controller: _add,
                minLines: 1,
                maxLines: 4,
                // Enter adds it; what's typed is kept if you leave.
                textInputAction: TextInputAction.send,
                onSubmitted: (_) => _addIdea(),
                onChanged: (v) => widget.run.setDraft('idea', v),
                textCapitalization: TextCapitalization.sentences,
                decoration: InputDecoration(
                  border: InputBorder.none,
                  hintText: 'Or jot one down quickly…',
                  suffixIcon: IconButton(
                    tooltip: 'Add',
                    onPressed: _addIdea,
                    icon: Icon(Icons.add_circle_rounded, color: scheme.primary),
                  ),
                ),
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(8, 10, 8, 4),
            child: Text(
              'Type #testrun anywhere (tasks, appointments, notes, habits, '
              'plants, shopping, packages) and it shows up here. Tap an idea '
              'to add details, steps and screenshots, then tick a batch and '
              'send it. Claude turns each into a test case.',
              style: TextStyle(color: scheme.onSurfaceVariant, fontSize: 13),
            ),
          ),
          if (fresh.isNotEmpty)
            Align(
              alignment: Alignment.centerRight,
              child: TextButton(
                onPressed: () => setState(() {
                  if (_picked.length == fresh.length) {
                    _picked.clear();
                  } else {
                    _picked.addAll(fresh.map((s) => s.key));
                  }
                }),
                child: Text(
                  _picked.length == fresh.length ? 'Select none' : 'Select all',
                ),
              ),
            ),
          for (final s in fresh)
            _IdeaTile(
              s: s,
              picked: _picked.contains(s.key),
              onPick: (v) => setState(
                () => v ? _picked.add(s.key) : _picked.remove(s.key),
              ),
              onRemove: s.key.startsWith('idea:')
                  ? () async {
                      await FileVault().deleteAll(s.brief.files);
                      await widget.run.removeIdea(s.key);
                    }
                  : null,
            ),
          if (fresh.isEmpty)
            Padding(
              padding: const EdgeInsets.all(28),
              child: Text(
                'No new ideas. Write one above, or add #testrun to a task.',
                textAlign: TextAlign.center,
                style: TextStyle(color: scheme.onSurfaceVariant),
              ),
            ),
          if (made.isNotEmpty) ...[
            ListTile(
              contentPadding: const EdgeInsets.symmetric(horizontal: 8),
              leading: const Icon(Icons.task_alt_rounded, color: _ok),
              title: Text('Now test cases · ${made.length}'),
              trailing: Icon(
                _showMade
                    ? Icons.expand_less_rounded
                    : Icons.expand_more_rounded,
              ),
              onTap: () => setState(() => _showMade = !_showMade),
            ),
            if (_showMade)
              for (final s in made)
                _IdeaTile(
                  s: s,
                  picked: false,
                  onPick: null,
                  onRemove: () => DefaultTabController.of(context).animateTo(1),
                  removeLabel: 'See the test case',
                ),
          ],
        ],
      ),
    );
  }
}

class _IdeaTile extends StatelessWidget {
  const _IdeaTile({
    required this.s,
    required this.picked,
    required this.onPick,
    this.onRemove,
    this.removeLabel = 'Delete idea',
  });

  final Suggestion s;
  final bool picked;
  final ValueChanged<bool>? onPick;
  final VoidCallback? onRemove;
  final String removeLabel;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final b = s.brief;
    final steps = b.stepList.length;
    final bits = [
      'From: ${s.from}',
      if (b.details.trim().isNotEmpty) 'details',
      if (steps > 0) '$steps step${steps == 1 ? '' : 's'}',
      if (b.files.isNotEmpty)
        '${b.files.length} file${b.files.length == 1 ? '' : 's'}',
      if (s.caseId != null) 'now a test case' else if (s.sentAt != null) 'sent',
    ];
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: BubbleCard(
        strength: onPick == null ? 0.3 : 0.7,
        child: InkWell(
          onTap: () => Navigator.of(context).push(IdeaEditor.route(s.key)),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(4, 6, 4, 6),
            child: Row(
              children: [
                Checkbox(
                  value: onPick == null ? true : picked,
                  onChanged: onPick == null ? null : (v) => onPick!(v ?? false),
                ),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        s.text,
                        maxLines: 5,
                        overflow: TextOverflow.ellipsis,
                      ),
                      const SizedBox(height: 2),
                      Text(
                        bits.join(' · '),
                        style: TextStyle(
                          fontSize: 12,
                          color: scheme.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                ),
                if (b.files.isNotEmpty && _isImage(b.files.first))
                  Padding(
                    padding: const EdgeInsets.only(left: 6),
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(8),
                      child: Image.file(
                        File(b.files.first),
                        width: 40,
                        height: 40,
                        fit: BoxFit.cover,
                        errorBuilder: (_, _, _) => const SizedBox.shrink(),
                      ),
                    ),
                  ),
                if (onRemove != null)
                  IconButton(
                    tooltip: removeLabel,
                    onPressed: onRemove,
                    icon: Icon(
                      s.caseId != null
                          ? Icons.arrow_forward_rounded
                          : s.sentAt == null
                          ? Icons.close_rounded
                          : Icons.undo_rounded,
                      size: 20,
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

bool _isImage(String path) => RegExp(
  r'\.(png|jpe?g|webp|gif|heic)$',
  caseSensitive: false,
).hasMatch(path);

class _Cases extends StatelessWidget {
  const _Cases({required this.run});
  final TestRun run;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final cases = run.active;
    final results = run.results;
    final areas = <String, List<TestCase>>{};
    for (final c in cases) {
      (areas[c.area] ??= []).add(c);
    }
    final ok = cases.where((c) => results[c.id]?.verdict == Verdict.works);
    return Scaffold(
      floatingActionButtonLocation: FloatingActionButtonLocation.centerFloat,
      floatingActionButton: run.checked == 0
          ? null
          : FloatingActionButton.extended(
              shape: const StadiumBorder(),
              onPressed: () async {
                final messenger = ScaffoldMessenger.of(context);
                await sendToClaude(
                  context,
                  caseReport(cases, results, build: appBuild),
                );
                final moved = await run.markReportSent();
                messenger
                  ..hideCurrentSnackBar()
                  ..showSnackBar(
                    SnackBar(
                      content: Text(
                        'Moved ${moved.length} tested to Sent (box icon, top right)',
                      ),
                      action: SnackBarAction(
                        label: 'Undo',
                        onPressed: () => run.unsend(moved),
                      ),
                    ),
                  );
              },
              icon: const Icon(Icons.send_rounded),
              label: const Text('Send report to Claude'),
            ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 120),
        children: [
          BigAddButton(
            icon: Icons.add_task_rounded,
            label: 'Write a test case',
            onPressed: () => Navigator.of(context).push(CaseEditor.route()),
          ),
          const SizedBox(height: 14),
          ClipRRect(
            borderRadius: BorderRadius.circular(6),
            child: SizedBox(
              height: 10,
              child: Row(
                children: [
                  Expanded(
                    flex: ok.length,
                    child: const ColoredBox(color: _ok),
                  ),
                  Expanded(
                    flex: run.problems,
                    child: ColoredBox(color: scheme.error),
                  ),
                  Expanded(
                    flex: cases.length - run.checked,
                    child: ColoredBox(color: scheme.surfaceContainerHigh),
                  ),
                ],
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(4, 8, 4, 0),
            child: Text(
              '${ok.length} work · ${run.problems} problem'
              '${run.problems == 1 ? '' : 's'} · '
              '${cases.length - run.checked} to go',
              style: TextStyle(color: scheme.onSurfaceVariant),
            ),
          ),
          for (final e in areas.entries) ...[
            Padding(
              padding: const EdgeInsets.fromLTRB(4, 20, 4, 6),
              child: Text(
                '${e.key}  ${e.value.where((c) => results[c.id]?.verdict != null).length}/${e.value.length}',
                style: Theme.of(context).textTheme.titleMedium,
              ),
            ),
            for (final c in e.value)
              _CaseCard(c: c, r: results[c.id] ?? const CaseResult(), run: run),
          ],
          if (cases.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 16),
              child: TextButton(
                onPressed: () async {
                  final yes = await showDialog<bool>(
                    context: context,
                    builder: (context) => AlertDialog(
                      title: const Text('Start over?'),
                      content: const Text(
                        'Clears every ✓, ✗ and note on this list. Sent keeps its history.',
                      ),
                      actions: [
                        TextButton(
                          onPressed: () => Navigator.pop(context, false),
                          child: const Text('Cancel'),
                        ),
                        FilledButton(
                          onPressed: () => Navigator.pop(context, true),
                          child: const Text('Clear'),
                        ),
                      ],
                    ),
                  );
                  if (yes == true) await run.clearResults();
                },
                child: const Text('Start over'),
              ),
            ),
        ],
      ),
    );
  }
}

class _CaseCard extends StatefulWidget {
  const _CaseCard({required this.c, required this.r, required this.run});
  final TestCase c;
  final CaseResult r;
  final TestRun run;

  @override
  State<_CaseCard> createState() => _CaseCardState();
}

class _CaseCardState extends State<_CaseCard> {
  late final _note = TextEditingController(text: widget.r.note);
  late bool _open = widget.r.note.isNotEmpty;

  @override
  void dispose() {
    _note.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final c = widget.c, r = widget.r;
    final list = c.checklist;
    final tint = switch (r.verdict) {
      Verdict.works => _ok,
      Verdict.problem => scheme.error,
      null => scheme.primary,
    };
    Widget mark(Verdict v, IconData icon, String label, Color color) {
      final on = r.verdict == v;
      return Expanded(
        child: on
            ? FilledButton.icon(
                style: FilledButton.styleFrom(backgroundColor: color),
                onPressed: () => widget.run.mark(c.id, null),
                icon: Icon(icon),
                label: Text(label),
              )
            : OutlinedButton.icon(
                onPressed: () {
                  widget.run.mark(c.id, v);
                  if (v == Verdict.problem) setState(() => _open = true);
                },
                icon: Icon(icon, color: color),
                label: Text(label),
              ),
      );
    }

    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: BubbleCard(
        tint: tint,
        strength: r.verdict == null ? 0.5 : 1,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 14, 16, 12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: Text(
                      c.title,
                      style: Theme.of(context).textTheme.titleSmall,
                    ),
                  ),
                  if (c.mine)
                    PopupMenuButton<String>(
                      tooltip: 'Case options',
                      padding: EdgeInsets.zero,
                      icon: Icon(
                        Icons.more_horiz_rounded,
                        color: scheme.onSurfaceVariant,
                      ),
                      onSelected: (v) async {
                        if (v == 'edit') {
                          Navigator.of(context).push(CaseEditor.route(c));
                        } else {
                          await widget.run.deleteCase(c.id);
                        }
                      },
                      itemBuilder: (_) => const [
                        PopupMenuItem(value: 'edit', child: Text('Edit case')),
                        PopupMenuItem(
                          value: 'delete',
                          child: Text('Delete case'),
                        ),
                      ],
                    ),
                ],
              ),
              if (c.idea != null)
                Padding(
                  padding: const EdgeInsets.only(top: 2),
                  child: Text(
                    'From your idea',
                    style: TextStyle(fontSize: 12, color: scheme.primary),
                  ),
                ),
              const SizedBox(height: 4),
              if (c.what.isNotEmpty && (c.steps.isNotEmpty || list.isEmpty))
                Text(c.what),
              if (list.isNotEmpty) ...[
                const SizedBox(height: 6),
                Row(
                  children: [
                    Expanded(
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(4),
                        child: LinearProgressIndicator(
                          value: r.ticked.length / list.length,
                          minHeight: 6,
                          color: _ok,
                          backgroundColor: scheme.surfaceContainerHigh,
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Text(
                      '${r.ticked.where((i) => i < list.length).length}/${list.length} steps',
                      style: TextStyle(
                        fontSize: 12,
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 4),
                for (final (i, st) in list.indexed)
                  InkWell(
                    borderRadius: BorderRadius.circular(10),
                    onTap: () =>
                        widget.run.tickStep(c.id, i, !r.ticked.contains(i)),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(vertical: 2),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          SizedBox(
                            width: 36,
                            height: 32,
                            child: Checkbox(
                              value: r.ticked.contains(i),
                              activeColor: _ok,
                              onChanged: (v) =>
                                  widget.run.tickStep(c.id, i, v ?? false),
                            ),
                          ),
                          Expanded(
                            child: Padding(
                              padding: const EdgeInsets.only(top: 6),
                              child: Text(
                                '${i + 1}. $st',
                                style: TextStyle(
                                  decoration: r.ticked.contains(i)
                                      ? TextDecoration.lineThrough
                                      : null,
                                  color: r.ticked.contains(i)
                                      ? scheme.onSurfaceVariant
                                      : null,
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
              ],
              const SizedBox(height: 4),
              if (c.expect.isNotEmpty)
                Text(
                  'Expect: ${c.expect}',
                  style: TextStyle(
                    color: scheme.onSurfaceVariant,
                    fontSize: 13,
                  ),
                ),
              const SizedBox(height: 10),
              Row(
                children: [
                  mark(Verdict.works, Icons.check_rounded, 'Works', _ok),
                  const SizedBox(width: 8),
                  mark(
                    Verdict.problem,
                    Icons.close_rounded,
                    'Problem',
                    scheme.error,
                  ),
                  IconButton(
                    tooltip: _open ? 'Hide notes' : 'Add notes',
                    onPressed: () => setState(() => _open = !_open),
                    icon: Icon(
                      r.note.isEmpty
                          ? Icons.sticky_note_2_outlined
                          : Icons.sticky_note_2_rounded,
                    ),
                  ),
                ],
              ),
              if (_open)
                Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: TextField(
                    controller: _note,
                    minLines: 2,
                    maxLines: 6,
                    textCapitalization: TextCapitalization.sentences,
                    onChanged: (v) => widget.run.note(c.id, v),
                    decoration: InputDecoration(
                      hintText: r.verdict == Verdict.problem
                          ? 'What happened? What did you expect?'
                          : 'Notes',
                      border: const OutlineInputBorder(),
                    ),
                  ),
                ),
              if (r.sentAt != null)
                Padding(
                  padding: const EdgeInsets.only(top: 6),
                  child: Text(
                    'In a report sent to Claude',
                    style: TextStyle(
                      fontSize: 12,
                      color: scheme.onSurfaceVariant,
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Write or edit your own test case: area, name, steps (as many lines as
/// you like), what should happen. A new case's text is kept as a draft
/// if you leave before saving.
class CaseEditor extends StatefulWidget {
  const CaseEditor({super.key, this.existing});
  final TestCase? existing;

  static Route<void> route([TestCase? c]) =>
      MaterialPageRoute(builder: (_) => CaseEditor(existing: c));

  @override
  State<CaseEditor> createState() => _CaseEditorState();
}

class _CaseEditorState extends State<CaseEditor> {
  late final TestRun _run = TestRun.of(StoreScope.read(context));
  late final _area = _field('area', widget.existing?.area);
  late final _title = _field('title', widget.existing?.title);
  late final _steps = _field('steps', widget.existing?.what);
  late final _expect = _field('expect', widget.existing?.expect);
  final _titleFocus = FocusNode();
  final _stepsFocus = FocusNode();
  final _expectFocus = FocusNode();

  bool get _isNew => widget.existing == null;

  TextEditingController _field(String key, String? value) {
    final c = TextEditingController(text: value ?? _run.draft('case_$key'));
    if (_isNew) c.addListener(() => _run.setDraft('case_$key', c.text));
    return c;
  }

  @override
  void dispose() {
    for (final c in [_area, _title, _steps, _expect]) {
      c.dispose();
    }
    _titleFocus.dispose();
    _stepsFocus.dispose();
    _expectFocus.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (_title.text.trim().isEmpty) return;
    final nav = Navigator.of(context);
    await _run.saveCase(
      id: widget.existing?.id,
      area: _area.text,
      title: _title.text,
      what: _steps.text,
      expect: _expect.text,
    );
    if (_isNew) {
      for (final k in ['area', 'title', 'steps', 'expect']) {
        await _run.setDraft('case_$k', '');
      }
    }
    nav.pop();
  }

  @override
  Widget build(BuildContext context) {
    final areas = {for (final c in _run.cases) c.area}.toList();
    return Scaffold(
      appBar: AppBar(
        title: Text(_isNew ? 'New test case' : 'Edit test case'),
        actions: [
          Padding(
            padding: const EdgeInsets.only(right: 12),
            child: ListenableBuilder(
              listenable: _title,
              builder: (context, _) => FilledButton(
                onPressed: _title.text.trim().isEmpty ? null : _save,
                child: const Text('Save'),
              ),
            ),
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 40),
        children: [
          if (_isNew)
            Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: Text(
                'What you type is kept if you leave, until you save.',
                style: TextStyle(
                  color: Theme.of(context).colorScheme.onSurfaceVariant,
                ),
              ),
            ),
          TextField(
            controller: _area,
            textCapitalization: TextCapitalization.sentences,
            textInputAction: TextInputAction.next,
            onSubmitted: (_) => _titleFocus.requestFocus(),
            decoration: const InputDecoration(
              labelText: 'Area',
              hintText: 'Food journal, Widgets…',
              border: OutlineInputBorder(),
            ),
          ),
          const SizedBox(height: 6),
          SizedBox(
            height: 40,
            child: ListView(
              scrollDirection: Axis.horizontal,
              children: [
                for (final a in areas)
                  Padding(
                    padding: const EdgeInsets.only(right: 6),
                    child: ActionChip(
                      label: Text(a),
                      onPressed: () => setState(() => _area.text = a),
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _title,
            focusNode: _titleFocus,
            textCapitalization: TextCapitalization.sentences,
            textInputAction: TextInputAction.next,
            onSubmitted: (_) => _stepsFocus.requestFocus(),
            decoration: const InputDecoration(
              labelText: 'What to test',
              hintText: 'Scan a barcode with the flashlight on',
              border: OutlineInputBorder(),
            ),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _steps,
            focusNode: _stepsFocus,
            minLines: 5,
            maxLines: 14,
            textCapitalization: TextCapitalization.sentences,
            decoration: const InputDecoration(
              labelText: 'Steps',
              helperText: 'One per line: they become a checklist.',
              hintText:
                  '1. Open Food journal\n2. Tap + on Breakfast\n3. Tap the '
                  'scan button…',
              alignLabelWithHint: true,
              border: OutlineInputBorder(),
            ),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _expect,
            focusNode: _expectFocus,
            minLines: 2,
            maxLines: 8,
            textCapitalization: TextCapitalization.sentences,
            decoration: const InputDecoration(
              labelText: 'What should happen',
              alignLabelWithHint: true,
              border: OutlineInputBorder(),
            ),
          ),
        ],
      ),
    );
  }
}

/// One idea's page: the idea, more details, steps for Claude (one per
/// line), and screenshots or files to send with it. A new idea is kept
/// as a draft until added; an existing one saves as you type.
class IdeaEditor extends StatefulWidget {
  const IdeaEditor({super.key, this.ideaKey});

  /// `task:12`, `idea:<id>`…; null for a new idea.
  final String? ideaKey;

  static Route<void> route([String? key]) =>
      MaterialPageRoute(builder: (_) => IdeaEditor(ideaKey: key));

  @override
  State<IdeaEditor> createState() => _IdeaEditorState();
}

class _IdeaEditorState extends State<IdeaEditor> {
  late final TestRun _run = TestRun.of(StoreScope.read(context));
  final _vault = FileVault();
  bool get _isNew => widget.ideaKey == null;

  Suggestion? get _idea => _isNew
      ? null
      : _run.suggestions.where((s) => s.key == widget.ideaKey).firstOrNull;

  late final IdeaBrief _start = _isNew
      ? IdeaBrief(
          details: _run.draft('newidea_details'),
          steps: _run.draft('newidea_steps'),
          files: [
            for (final f in _run.draft('newidea_files').split('\n'))
              if (f.isNotEmpty) f,
          ],
        )
      : _run.brief(widget.ideaKey!);
  late List<String> _files = [..._start.files];

  late final _text = TextEditingController(
    text: _isNew ? _run.draft('newidea_text') : (_idea?.text ?? ''),
  );
  late final _details = TextEditingController(text: _start.details);
  late final _steps = TextEditingController(text: _start.steps);

  bool get _typed => _isNew || widget.ideaKey!.startsWith('idea:');

  IdeaBrief get _brief =>
      IdeaBrief(details: _details.text, steps: _steps.text, files: _files);

  Future<void> _save() async {
    if (_isNew) {
      await _run.setDraft('newidea_text', _text.text);
      await _run.setDraft('newidea_details', _details.text);
      await _run.setDraft('newidea_steps', _steps.text);
      await _run.setDraft('newidea_files', _files.join('\n'));
    } else {
      await _run.saveBrief(widget.ideaKey!, _brief);
    }
  }

  Future<void> _add() async {
    final nav = Navigator.of(context);
    final key = await _run.addIdea(_text.text, brief: _brief);
    if (key == null) return;
    for (final k in ['text', 'details', 'steps', 'files']) {
      await _run.setDraft('newidea_$k', '');
    }
    nav.pop();
  }

  Future<void> _attach({bool photos = false}) async {
    final picked = await _vault.pickTestRunFiles(photos: photos);
    if (picked.isEmpty || !mounted) return;
    setState(() => _files = [..._files, ...picked]);
    await _save();
  }

  Future<void> _detach(String path) async {
    setState(() => _files = [..._files]..remove(path));
    await _save();
    await _vault.deleteAll([path]);
  }

  @override
  void initState() {
    super.initState();
    for (final c in [_details, _steps]) {
      c.addListener(_save);
    }
    if (_isNew) _text.addListener(_save);
  }

  @override
  void dispose() {
    for (final c in [_text, _details, _steps]) {
      c.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final idea = _idea;
    return Scaffold(
      appBar: AppBar(
        title: Text(_isNew ? 'New idea' : 'Idea'),
        actions: [
          Padding(
            padding: const EdgeInsets.only(right: 12),
            child: _isNew
                ? ListenableBuilder(
                    listenable: _text,
                    builder: (context, _) => FilledButton(
                      onPressed: _text.text.trim().isEmpty ? null : _add,
                      child: const Text('Add idea'),
                    ),
                  )
                : FilledButton(
                    onPressed: () => Navigator.of(context).pop(),
                    child: const Text('Done'),
                  ),
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 40),
        children: [
          if (idea?.caseId != null)
            Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: BubbleCard(
                tint: _ok,
                child: const ListTile(
                  leading: Icon(Icons.task_alt_rounded, color: _ok),
                  title: Text('Claude made this a test case'),
                  subtitle: Text('Find it in the Testing tab.'),
                ),
              ),
            ),
          if (_typed)
            TextField(
              controller: _text,
              autofocus: _isNew,
              minLines: 1,
              maxLines: 4,
              textCapitalization: TextCapitalization.sentences,
              onChanged: _isNew
                  ? null
                  : (v) {
                      if (v.trim().isNotEmpty) {
                        _run.renameIdea(widget.ideaKey!, v);
                      }
                    },
              decoration: const InputDecoration(
                labelText: 'The idea',
                hintText: 'Let me sort plants by room',
                border: OutlineInputBorder(),
              ),
            )
          else
            BubbleCard(
              child: ListTile(
                title: Text(idea?.text ?? ''),
                subtitle: Text(
                  'From: ${idea?.from ?? ''} · edit it there, or take '
                  '#testrun off to remove it',
                ),
              ),
            ),
          const SizedBox(height: 12),
          TextField(
            controller: _details,
            minLines: 3,
            maxLines: 12,
            textCapitalization: TextCapitalization.sentences,
            decoration: const InputDecoration(
              labelText: 'Details',
              hintText: 'What you want, why, what bugs you about it now…',
              alignLabelWithHint: true,
              border: OutlineInputBorder(),
            ),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _steps,
            minLines: 4,
            maxLines: 14,
            textCapitalization: TextCapitalization.sentences,
            decoration: const InputDecoration(
              labelText: 'Steps for Claude',
              helperText:
                  'One per line. How to get there, or what it should do.',
              hintText: '1. Open Plants\n2. Tap a plant\n3. …',
              alignLabelWithHint: true,
              border: OutlineInputBorder(),
            ),
          ),
          const SizedBox(height: 18),
          Text(
            'Screenshots and files',
            style: Theme.of(context).textTheme.titleSmall,
          ),
          const SizedBox(height: 4),
          Text(
            'They go along when you send this idea to Claude.',
            style: TextStyle(color: scheme.onSurfaceVariant, fontSize: 13),
          ),
          const SizedBox(height: 10),
          if (_files.isNotEmpty)
            Wrap(
              spacing: 10,
              runSpacing: 10,
              children: [
                for (final f in _files)
                  _Attachment(
                    path: f,
                    onOpen: () => _vault.open(f),
                    onRemove: () => _detach(f),
                  ),
              ],
            ),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: () => _attach(photos: true),
                  icon: const Icon(Icons.add_photo_alternate_outlined),
                  label: const Text('Screenshot'),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: _attach,
                  icon: const Icon(Icons.attach_file_rounded),
                  label: const Text('File'),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _Attachment extends StatelessWidget {
  const _Attachment({
    required this.path,
    required this.onOpen,
    required this.onRemove,
  });

  final String path;
  final VoidCallback onOpen;
  final VoidCallback onRemove;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final name = path.split('/').last.replaceFirst(RegExp(r'^\d+_'), '');
    return Stack(
      clipBehavior: Clip.none,
      children: [
        InkWell(
          onTap: onOpen,
          borderRadius: BorderRadius.circular(14),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(14),
            child: Container(
              width: 92,
              height: 92,
              color: scheme.surfaceContainerHigh,
              child: _isImage(path)
                  ? Image.file(
                      File(path),
                      fit: BoxFit.cover,
                      errorBuilder: (_, _, _) =>
                          const Icon(Icons.broken_image_outlined),
                    )
                  : Padding(
                      padding: const EdgeInsets.all(8),
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Icon(
                            Icons.insert_drive_file_outlined,
                            color: scheme.primary,
                          ),
                          const SizedBox(height: 4),
                          Text(
                            name,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            textAlign: TextAlign.center,
                            style: const TextStyle(fontSize: 11),
                          ),
                        ],
                      ),
                    ),
            ),
          ),
        ),
        Positioned(
          top: -6,
          right: -6,
          child: Material(
            color: scheme.inverseSurface,
            shape: const CircleBorder(),
            child: InkWell(
              customBorder: const CircleBorder(),
              onTap: onRemove,
              child: Tooltip(
                message: 'Remove $name',
                child: Padding(
                  padding: const EdgeInsets.all(4),
                  child: Icon(
                    Icons.close_rounded,
                    size: 14,
                    color: scheme.onInverseSurface,
                  ),
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}

/// Test Run › Sent (box icon): what already went to Claude, so the
/// Testing and Ideas lists only hold what's new.
class SentScreen extends StatelessWidget {
  const SentScreen({super.key});

  static Route<void> route() =>
      MaterialPageRoute(builder: (_) => const SentScreen());

  @override
  Widget build(BuildContext context) {
    final run = TestRun.of(StoreScope.of(context));
    return ListenableBuilder(
      listenable: run,
      builder: (context, _) {
        final scheme = Theme.of(context).colorScheme;
        final text = Theme.of(context).textTheme;
        final results = run.results;
        String when(DateTime d) =>
            '${weekdayShort(d)}, ${monthShort(d)} ${d.day} · '
            '${formatMinutes(d.hour * 60 + d.minute)}';
        // One group per report (same send time).
        final reports = <DateTime, List<TestCase>>{};
        for (final c in run.sentCases) {
          (reports[results[c.id]!.sentAt!] ??= []).add(c);
        }
        final ideas = run.sentIdeaList;
        Widget heading(String t) => Padding(
          padding: const EdgeInsets.fromLTRB(4, 20, 4, 8),
          child: Text(t, style: text.titleMedium),
        );
        return Scaffold(
          appBar: AppBar(title: const Text('Sent')),
          body: reports.isEmpty && ideas.isEmpty
              ? Center(
                  child: Padding(
                    padding: const EdgeInsets.all(32),
                    child: Text(
                      'Nothing sent yet. Reports and ideas you send to '
                      'Claude move here.',
                      textAlign: TextAlign.center,
                      style: TextStyle(color: scheme.onSurfaceVariant),
                    ),
                  ),
                )
              : ListView(
                  padding: const EdgeInsets.fromLTRB(16, 0, 16, 32),
                  children: [
                    for (final e in reports.entries) ...[
                      heading('Report · ${when(e.key)}'),
                      BubbleCard(
                        clipBehavior: Clip.antiAlias,
                        child: Column(
                          children: [
                            for (final c in e.value)
                              Builder(
                                builder: (context) {
                                  final r = results[c.id]!;
                                  final ok = r.verdict == Verdict.works;
                                  return ListTile(
                                    leading: Icon(
                                      ok
                                          ? Icons.check_circle_rounded
                                          : Icons.cancel_rounded,
                                      color: ok ? _ok : scheme.error,
                                    ),
                                    title: Text('${c.area} › ${c.title}'),
                                    subtitle: r.note.trim().isEmpty
                                        ? null
                                        : Text(r.note.trim()),
                                    trailing: TextButton(
                                      onPressed: () => run.testAgain(c.id),
                                      child: const Text('Test again'),
                                    ),
                                  );
                                },
                              ),
                          ],
                        ),
                      ),
                    ],
                    if (ideas.isNotEmpty) ...[
                      heading('Ideas · ${ideas.length}'),
                      BubbleCard(
                        clipBehavior: Clip.antiAlias,
                        child: Column(
                          children: [
                            for (final s in ideas)
                              ListTile(
                                leading: Icon(
                                  Icons.lightbulb_outline_rounded,
                                  color: scheme.primary,
                                ),
                                title: Text(s.text),
                                subtitle: Text(
                                  '${s.from} · ${when(s.sentAt!)}',
                                ),
                                trailing: TextButton(
                                  onPressed: () =>
                                      run.markSent([s.key], sent: false),
                                  child: const Text('Send again'),
                                ),
                              ),
                          ],
                        ),
                      ),
                    ],
                  ],
                ),
        );
      },
    );
  }
}
