import 'package:material_ui/material_ui.dart';

import '../../core/testrun.dart';
import '../../data/test_run.dart';
import '../../platform/file_vault.dart';
import '../store_scope.dart';
import '../widgets/keep_place.dart';
import 'test_run_bits.dart';
import 'test_run_home.dart';
import 'test_run_screen.dart';

/// "Idea or bug? Add it to Test Run" at the bottom of a page: genius can
/// strike anywhere. Opens a quick sheet; the entry is filed under [page].
class TestRunLink extends StatelessWidget {
  const TestRunLink({super.key, required this.page, this.padding});

  /// Where it's added from, as Test Run shows it ("Shopping").
  final String page;
  final EdgeInsets? padding;

  /// The same, as a sliver for CustomScrollViews.
  static Widget sliver(String page) =>
      SliverToBoxAdapter(child: TestRunLink(page: page));

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Padding(
      padding: padding ?? const EdgeInsets.fromLTRB(16, 20, 16, 28),
      child: Center(
        child: TextButton.icon(
          onPressed: () => addTestRunEntry(context, page: page),
          icon: const Icon(Icons.lightbulb_outline_rounded, size: 18),
          style: TextButton.styleFrom(
            foregroundColor: scheme.onSurfaceVariant,
            shape: const StadiumBorder(),
          ),
          label: const Text(
            'Idea or bug? Add it to Test Run',
            style: TextStyle(decoration: TextDecoration.underline),
          ),
        ),
      ),
    );
  }
}

/// The quick sheet: suggestion or bug, what it is, saved under [page].
Future<void> addTestRunEntry(BuildContext context, {required String page}) =>
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (_) => _EntrySheet(page: page),
    );

class _EntrySheet extends StatefulWidget {
  const _EntrySheet({required this.page});
  final String page;

  @override
  State<_EntrySheet> createState() => _EntrySheetState();
}

class _EntrySheetState extends State<_EntrySheet> {
  final _text = TextEditingController();
  final _title = TextEditingController();
  final _notes = TextEditingController();
  final _steps = TextEditingController();
  late final _drafts = [
    Draft.of(context, 'testrun.quick', _text),
    Draft.of(context, 'testrun.quick.title', _title),
    Draft.of(context, 'testrun.quick.notes', _notes),
    Draft.of(context, 'testrun.quick.steps', _steps),
  ];
  var _bug = false;
  int? _priority;
  late String _section = sectionOf(widget.page);
  final _tags = <String>[];
  final _files = <String>[];
  final _vault = FileVault();

  Future<void> _attach({bool photos = false}) async {
    final picked = await _vault.pickTestRunFiles(photos: photos);
    if (picked.isNotEmpty && mounted) setState(() => _files.addAll(picked));
  }

  int get _color => _priority ?? (_bug ? 4 : 3);

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _drafts; // unsent words come back
  }

  @override
  void dispose() {
    for (final d in _drafts) {
      d.dispose();
    }
    for (final c in [_text, _title, _notes, _steps]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _save({bool send = false, int? build, bool next = false}) async {
    final t = _text.text.trim();
    if (t.isEmpty) return;
    final store = StoreScope.read(context);
    final nav = Navigator.of(context);
    final messenger = ScaffoldMessenger.of(context);
    final run = TestRun.of(store);
    final key = await run.addIdea(
      t,
      page: widget.page,
      bug: _bug,
      brief: IdeaBrief(
        title: _title.text.trim(),
        details: _notes.text.trim(),
        steps: _steps.text.trim(),
        files: [..._files],
      ),
    );
    if (key != null) {
      await run.setMeta(
        key,
        ItemMeta(priority: _color, section: _section, tags: [..._tags]),
      );
    }
    if (key != null) {
      if (next) await run.setInBatch(key, true);
      if (build != null) await run.planFor(key, build);
    }
    for (final d in _drafts) {
      d.sent();
    }
    if (send && key != null && mounted) {
      final idea = run.suggestions.where((x) => x.key == key).firstOrNull;
      if (idea != null) await sendIdeas(context, run, [idea]);
    }
    nav.pop();
    messenger
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          persist: false,
          duration: const Duration(seconds: 10),
          content: Text(
            _bug ? 'Bug report added to Test Run' : 'Idea added to Test Run',
          ),
          action: SnackBarAction(
            label: 'Open',
            onPressed: () => nav.push(TestRunScreen.route(tab: 2)),
          ),
        ),
      );
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final run = TestRun.of(StoreScope.of(context));
    InputDecoration box(String label, String hint) => InputDecoration(
      labelText: label,
      hintText: hint,
      alignLabelWithHint: true,
      border: const OutlineInputBorder(),
    );
    return SingleChildScrollView(
      padding: EdgeInsets.fromLTRB(
        20,
        0,
        20,
        20 + MediaQuery.viewInsetsOf(context).bottom,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            'Add to Test Run',
            style: Theme.of(context).textTheme.titleLarge,
          ),
          const SizedBox(height: 4),
          Text(
            'From ${widget.page}',
            style: TextStyle(color: scheme.onSurfaceVariant),
          ),
          const SizedBox(height: 14),
          SegmentedButton<bool>(
            showSelectedIcon: false,
            // Bug reports are green, like the Bug priority.
            style: _bug
                ? SegmentedButton.styleFrom(
                    selectedBackgroundColor: bugGreen.withValues(alpha: 0.22),
                    selectedForegroundColor: bugGreen,
                  )
                : null,
            segments: const [
              ButtonSegment(
                value: false,
                label: Text('Suggestion'),
                icon: Icon(Icons.lightbulb_outline_rounded),
              ),
              ButtonSegment(
                value: true,
                label: Text('Bug report'),
                icon: Icon(Icons.bug_report_outlined),
              ),
            ],
            selected: {_bug},
            onSelectionChanged: (s) => setState(() => _bug = s.first),
          ),
          const SizedBox(height: 12),
          TextField(
            key: const ValueKey('quick-title'),
            controller: _title,
            textCapitalization: TextCapitalization.sentences,
            style: const TextStyle(fontWeight: FontWeight.w800),
            decoration: box('Title (a few words)', 'Places shortcut'),
          ),
          const SizedBox(height: 10),
          TextField(
            controller: _text,
            minLines: 2,
            maxLines: 6,
            textCapitalization: TextCapitalization.sentences,
            onChanged: (_) => setState(() {}),
            decoration: box(
              _bug ? 'The bug' : 'The idea',
              _bug
                  ? 'What went wrong? What did you expect?'
                  : 'What would make this better?',
            ),
          ),
          const SizedBox(height: 10),
          TextField(
            key: const ValueKey('quick-steps'),
            controller: _steps,
            minLines: 2,
            maxLines: 8,
            textCapitalization: TextCapitalization.sentences,
            decoration: box('Steps (one per line)', '1. Open…\n2. Tap…'),
          ),
          const SizedBox(height: 10),
          TextField(
            key: const ValueKey('quick-notes'),
            controller: _notes,
            minLines: 1,
            maxLines: 6,
            textCapitalization: TextCapitalization.sentences,
            decoration: box('Notes', 'Anything else worth knowing'),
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
          if (_files.isNotEmpty)
            Wrap(
              spacing: 6,
              children: [
                for (final f in _files)
                  InputChip(
                    shape: const StadiumBorder(),
                    avatar: const Icon(
                      Icons.insert_drive_file_outlined,
                      size: 16,
                    ),
                    label: Text(
                      f.split('/').last.replaceFirst(RegExp(r'^\d+_'), ''),
                    ),
                    onDeleted: () {
                      setState(() => _files.remove(f));
                      _vault.deleteAll([f]);
                    },
                  ),
              ],
            ),
          const SizedBox(height: 14),
          PriorityPicker(
            value: _color,
            onChanged: (p) => setState(() => _priority = p),
          ),
          const SizedBox(height: 10),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              ActionChip(
                key: const ValueKey('quick-section'),
                shape: const StadiumBorder(),
                avatar: const Icon(Icons.folder_outlined, size: 16),
                label: Text(_section),
                onPressed: () async {
                  final x = await pickSection(context, _section);
                  if (x != null) setState(() => _section = x);
                },
              ),
              for (final t in _tags)
                InputChip(
                  shape: const StadiumBorder(),
                  label: Text('#$t'),
                  onDeleted: () => setState(() => _tags.remove(t)),
                ),
              ActionChip(
                shape: const StadiumBorder(),
                avatar: const Icon(Icons.tag_rounded, size: 16),
                label: const Text('Tag'),
                onPressed: () async {
                  final t = await pickTag(context, run);
                  if (t != null && !_tags.contains(t)) {
                    setState(() => _tags.add(t));
                  }
                },
              ),
            ],
          ),
          const SizedBox(height: 14),
          // Add to build ▾, Send now, or Save.
          IdeaFinishButtons(
            run: run,
            enabled: _text.text.trim().isNotEmpty,
            color: _bug ? bugGreen : null,
            onBuild: (b) => _save(build: b, next: b == null),
            onSend: () => _save(send: true),
            onSave: _save,
          ),
        ],
      ),
    );
  }
}
