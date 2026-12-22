import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/testrun.dart';
import '../../core/update_info.dart';
import '../../data/test_run.dart';
import '../../platform/links.dart';
import '../store_scope.dart';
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
            title: const Text('Test run'),
            bottom: TabBar(
              tabs: [
                Tab(text: 'Ideas${t.unsent == 0 ? '' : ' · ${t.unsent}'}'),
                Tab(text: 'Testing · ${t.checked}/${t.cases.length}'),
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
Future<bool> sendToClaude(BuildContext context, String text) async {
  final messenger = ScaffoldMessenger.of(context);
  final ok = await Links.share(text);
  if (!ok) {
    await Clipboard.setData(ClipboardData(text: text));
    messenger.showSnackBar(
      const SnackBar(content: Text('Copied. Paste it to Claude.')),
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
  final _add = TextEditingController();
  final _picked = <String>{};
  bool _showSent = false;

  @override
  void dispose() {
    _add.dispose();
    super.dispose();
  }

  Future<void> _send(List<Suggestion> batch) async {
    final text = suggestionReport(batch, build: appBuild);
    await sendToClaude(context, text);
    if (!mounted) return;
    final yes = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Sent?'),
        content: Text(
          'Mark ${batch.length == 1 ? 'this idea' : 'these ${batch.length} ideas'} '
          'as sent to Claude?',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Not yet'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Mark sent'),
          ),
        ],
      ),
    );
    if (yes == true) {
      await widget.run.markSent(batch.map((s) => s.key));
      setState(_picked.clear);
    }
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final all = widget.run.suggestions;
    final fresh = [
      for (final s in all)
        if (s.sentAt == null) s,
    ];
    final sent = [
      for (final s in all)
        if (s.sentAt != null) s,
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
          BubbleCard(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 6, 6, 6),
              child: TextField(
                controller: _add,
                minLines: 1,
                maxLines: 4,
                textCapitalization: TextCapitalization.sentences,
                decoration: InputDecoration(
                  border: InputBorder.none,
                  hintText: 'A new idea…',
                  suffixIcon: IconButton(
                    tooltip: 'Add',
                    onPressed: () async {
                      await widget.run.addIdea(_add.text);
                      _add.clear();
                    },
                    icon: Icon(Icons.add_circle_rounded, color: scheme.primary),
                  ),
                ),
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(8, 10, 8, 4),
            child: Text(
              'Or type #testrun in any task or note: it shows up here. '
              'Tick a batch and send it.',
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
                  ? () => widget.run.removeIdea(s.key)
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
          if (sent.isNotEmpty) ...[
            ListTile(
              contentPadding: const EdgeInsets.symmetric(horizontal: 8),
              title: Text('Sent · ${sent.length}'),
              trailing: Icon(
                _showSent
                    ? Icons.expand_less_rounded
                    : Icons.expand_more_rounded,
              ),
              onTap: () => setState(() => _showSent = !_showSent),
            ),
            if (_showSent)
              for (final s in sent)
                _IdeaTile(
                  s: s,
                  picked: false,
                  onPick: null,
                  onRemove: () => widget.run.markSent([s.key], sent: false),
                  removeLabel: 'Send again',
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
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: BubbleCard(
        strength: onPick == null ? 0.3 : 0.7,
        child: CheckboxListTile(
          value: onPick == null ? true : picked,
          onChanged: onPick == null ? null : (v) => onPick!(v ?? false),
          controlAffinity: ListTileControlAffinity.leading,
          title: Text(s.text, maxLines: 5, overflow: TextOverflow.ellipsis),
          subtitle: Text(
            s.sentAt == null ? 'From: ${s.from}' : 'Sent · from ${s.from}',
            style: TextStyle(fontSize: 12, color: scheme.onSurfaceVariant),
          ),
          secondary: onRemove == null
              ? null
              : IconButton(
                  tooltip: removeLabel,
                  onPressed: onRemove,
                  icon: Icon(
                    s.sentAt == null ? Icons.close_rounded : Icons.undo_rounded,
                    size: 20,
                  ),
                ),
        ),
      ),
    );
  }
}

class _Cases extends StatelessWidget {
  const _Cases({required this.run});
  final TestRun run;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final cases = run.cases;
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
                await sendToClaude(
                  context,
                  caseReport(cases, results, build: appBuild),
                );
                await run.markReportSent();
              },
              icon: const Icon(Icons.send_rounded),
              label: const Text('Send report to Claude'),
            ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 120),
        children: [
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
                      content: const Text('Clears every ✓, ✗ and note.'),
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
              Text(c.title, style: Theme.of(context).textTheme.titleSmall),
              const SizedBox(height: 4),
              Text(c.what),
              const SizedBox(height: 4),
              Text(
                'Expect: ${c.expect}',
                style: TextStyle(color: scheme.onSurfaceVariant, fontSize: 13),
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
