import 'package:material_ui/material_ui.dart';

import '../../data/test_run.dart';
import '../store_scope.dart';
import '../widgets/keep_place.dart';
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
  late final _draft = Draft.of(context, 'testrun.quick', _text);
  var _bug = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _draft; // unsent words come back
  }

  @override
  void dispose() {
    _draft.dispose();
    _text.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final t = _text.text.trim();
    if (t.isEmpty) return;
    final store = StoreScope.read(context);
    final nav = Navigator.of(context);
    final messenger = ScaffoldMessenger.of(context);
    await TestRun.of(store).addIdea(t, page: widget.page, bug: _bug);
    _draft.sent();
    nav.pop();
    messenger
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(
            _bug ? 'Bug report added to Test Run' : 'Idea added to Test Run',
          ),
          action: SnackBarAction(
            label: 'Open',
            onPressed: () => nav.push(TestRunScreen.route(tab: 1)),
          ),
        ),
      );
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Padding(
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
            controller: _text,
            autofocus: true,
            minLines: 2,
            maxLines: 6,
            textCapitalization: TextCapitalization.sentences,
            onChanged: (_) => setState(() {}),
            decoration: InputDecoration(
              hintText: _bug
                  ? 'What went wrong? What did you expect?'
                  : 'What would make this better?',
              border: const OutlineInputBorder(),
            ),
          ),
          const SizedBox(height: 14),
          FilledButton(
            style: FilledButton.styleFrom(
              minimumSize: const Size.fromHeight(52),
              shape: const StadiumBorder(),
            ),
            onPressed: _text.text.trim().isEmpty ? null : _save,
            child: const Text('Add it'),
          ),
        ],
      ),
    );
  }
}
