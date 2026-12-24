import 'package:calm_tasks/core/models.dart';
import 'package:calm_tasks/data/task_repository.dart';
import 'package:calm_tasks/data/task_store.dart';
import 'package:calm_tasks/data/test_run.dart';
import 'package:calm_tasks/data/vibe_sync.dart';
import 'package:calm_tasks/ui/projects/project_card_test_run.dart';
import 'package:calm_tasks/ui/settings/test_run_home.dart';
import 'package:calm_tasks/ui/settings/test_run_screen.dart';
import 'package:calm_tasks/ui/store_scope.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

Future<(TaskStore, int)> _project() async {
  final store = TaskStore(
    MemoryTaskRepository(),
    clock: () => DateTime(2026, 12, 24, 9),
  );
  await store.load();
  final p = await store.addList('App Shortcuts', kind: ListKind.project);
  await VibeSync.of(store).link(p.id, 'me/app-shortcuts');
  return (store, p.id);
}

Future<void> _pump(WidgetTester tester, TaskStore store, Widget w) async {
  tester.view.physicalSize = const Size(1080, 2340);
  tester.view.devicePixelRatio = 2.75;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    StoreScope(
      store: store,
      child: MaterialApp(home: w),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('an idea for another project stays with it: N/A, its build', (
    tester,
  ) async {
    final (store, id) = await _project();
    final run = TestRun.forProject(store, id);
    await _pump(tester, store, IdeaEditor(run: run));
    expect(find.textContaining('For App Shortcuts'), findsOneWidget);
    await tester.enterText(
      find.byKey(const ValueKey('idea-line-0')),
      'Use Chrome',
    );
    await tester.pump();
    await tester.tap(find.byKey(const ValueKey('finish-build')));
    await tester.pumpAndSettle();
    expect(find.textContaining('Next App Shortcuts build'), findsOneWidget);
    await tester.tap(find.textContaining('Next App Shortcuts build'));
    await tester.pumpAndSettle();
    final idea = run.suggestions.single;
    expect(run.ideaSection(idea), 'N/A');
    expect(run.isPlanned(idea.key), isTrue);
    // Nothing landed in Calm Tasks' own Test Run.
    expect(TestRun.of(store).suggestions, isEmpty);
    expect(reportApp(store, run), 'App Shortcuts (me/app-shortcuts)');
    expect(reportApp(store, TestRun.of(store)), 'Calm Tasks');
  });

  testWidgets('Send now asks for an unknown project chat, then opens it', (
    tester,
  ) async {
    final (store, id) = await _project();
    final run = TestRun.forProject(store, id);
    final opened = <String>[];
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      const MethodChannel('calm_tasks/links'),
      (c) async {
        opened.add('${(c.arguments as Map)['uri']}');
        return true;
      },
    );
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      SystemChannels.platform,
      (call) async => null,
    );
    addTearDown(
      () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        SystemChannels.platform,
        null,
      ),
    );
    await _pump(tester, store, const Scaffold(body: SizedBox()));
    final sending = sendToClaude(
      tester.element(find.byType(SizedBox).first),
      'App Shortcuts: use Chrome',
      run: run,
    );
    await tester.pumpAndSettle();
    expect(find.text('Which chat is App Shortcuts?'), findsOneWidget);
    await tester.enterText(
      find.byKey(const ValueKey('chat-link')),
      'https://claude.ai/code/session_as',
    );
    await tester.tap(find.byKey(const ValueKey('chat-link-save')));
    await tester.pumpAndSettle();
    await sending;
    expect(opened, ['https://claude.ai/code/session_as']);
    expect(
      VibeSync.of(store).sessionOf(id),
      'https://claude.ai/code/session_as',
    );
  });

  testWidgets('card chips and next build box are for that project', (
    tester,
  ) async {
    final (store, id) = await _project();
    final run = TestRun.forProject(store, id);
    final k = await run.addIdea('Use Chrome', bug: false);
    await run.addToBatch([k!]);
    await _pump(
      tester,
      store,
      Scaffold(
        body: Column(
          children: [
            CardTestRunChips(listId: id, color: Colors.indigo),
            CardNextBuildBox(listId: id, color: Colors.indigo),
          ],
        ),
      ),
    );
    expect(find.byKey(ValueKey('card-tr-idea-$id')), findsOneWidget);
    expect(find.byKey(ValueKey('card-next-$id')), findsOneWidget);
    expect(find.text('• Use Chrome'), findsOneWidget);
    expect(find.text('Send to App Shortcuts chat'), findsOneWidget);
    await tester.tap(find.byKey(ValueKey('card-tr-bug-$id')));
    await tester.pumpAndSettle();
    expect(find.textContaining('For App Shortcuts'), findsOneWidget);
  });
}
