import 'package:material_ui/material_ui.dart';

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

/// Opens the New idea page (numbered lines, details, files), filed
/// under [page]. Same page as Test Run's own New idea.
Future<void> addTestRunEntry(BuildContext context, {required String page}) =>
    Navigator.of(context).push(IdeaEditor.from(page));
