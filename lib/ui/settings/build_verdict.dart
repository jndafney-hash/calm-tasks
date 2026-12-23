import 'package:material_ui/material_ui.dart';

import '../../core/testrun.dart';
import '../../data/test_run.dart';
import '../../data/vibe_sync.dart';
import '../store_scope.dart';
import 'test_run_screen.dart' show sendToClaude;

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
}) async {
  final saved = await showModalBottomSheet<bool>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (c) => _BuildVerdictSheet(run: run, build: build, listId: listId),
  );
  return saved == true;
}

class _BuildVerdictSheet extends StatefulWidget {
  const _BuildVerdictSheet({
    required this.run,
    required this.build,
    this.listId,
  });
  final TestRun run;
  final int build;
  final int? listId;

  @override
  State<_BuildVerdictSheet> createState() => _BuildVerdictSheetState();
}

class _BuildVerdictSheetState extends State<_BuildVerdictSheet> {
  late final BuildVerdict? _was = widget.run.buildVerdict(widget.build);
  late Verdict? _v = _was?.verdict;
  late final _note = TextEditingController(text: _was?.note ?? '');
  late final _expected = TextEditingController(text: _was?.expected ?? '');
  late final _happened = TextEditingController(text: _was?.happened ?? '');
  late final _tags = {...?_was?.tags};

  @override
  void dispose() {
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
    if (widget.listId != null) {
      await VibeSync.of(store).markTested(widget.listId!, widget.build);
    }
    if (send && mounted) {
      await sendToClaude(
        run: widget.run,
        context,
        buildVerdictReport(widget.run.appName, widget.build, v),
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

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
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
              if (changes.isNotEmpty) ...[
                const SizedBox(height: 6),
                Text(
                  'In this build: ${changes.take(4).join(' · ')}'
                  '${changes.length > 4 ? ' · +${changes.length - 4} more' : ''}',
                  style: TextStyle(
                    color: Theme.of(context).colorScheme.onSurfaceVariant,
                  ),
                ),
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
              const SizedBox(height: 14),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton(
                      key: const ValueKey('bv-save'),
                      onPressed: _v == null ? null : _save,
                      child: const Text('Save'),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: FilledButton.icon(
                      key: const ValueKey('bv-send'),
                      onPressed: _v == null ? null : () => _save(send: true),
                      icon: const Icon(Icons.send_rounded, size: 18),
                      label: const Text('Save & send'),
                    ),
                  ),
                ],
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
