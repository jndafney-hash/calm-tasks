import 'package:calm_tasks/core/models.dart';
import 'package:calm_tasks/core/page_theme.dart';
import 'package:calm_tasks/data/task_repository.dart';
import 'package:calm_tasks/data/task_store.dart';
import 'package:calm_tasks/ui/projects/page_theme_ui.dart';
import 'package:calm_tasks/ui/projects/project_screen.dart';
import 'package:calm_tasks/ui/store_scope.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  test('names pick a theme', () {
    expect(themeForName('Vibe Coding')?.id, 'code');
    expect(themeForName('Clay')?.id, 'clay');
    expect(themeForName('Clay', pottery: true)?.id, 'pottery');
    expect(themeForName('Crocheting')?.id, 'yarn');
    expect(themeForName('Video Games')?.id, 'pixels');
    expect(themeForName('Taxes'), isNull);
  });

  test('projects wear their hobby\'s theme; a choice wins', () async {
    final store = TaskStore(MemoryTaskRepository());
    await store.load();
    final hobby = await store.addList('Vibe Coding', kind: ListKind.folder);
    final p = await store.addList(
      'TrailerSaver',
      kind: ListKind.project,
      parentId: hobby.id,
    );
    // Build 310: coding pages default to the Terminal look.
    expect(pageThemeOf(store, p.id)?.id, 'terminal');
    await store.setPref('theme.${p.id}', 'stars');
    expect(pageThemeOf(store, p.id)?.id, 'stars');
    await store.setPref('theme.${hobby.id}', 'none');
    expect(pageThemeOf(store, hobby.id), isNull);
    final clay = await store.addList('Clay', kind: ListKind.folder);
    expect(pageThemeOf(store, clay.id)?.id, 'clay');
    await store.setPref('clay.mode.${clay.id}', 'pottery');
    // Build 383: Pottery is hidden for now, so Clay keeps its mat.
    expect(pageThemeOf(store, clay.id)?.id, 'clay');
  });

  testWidgets('the page shows its theme; Theme ideas changes it', (
    tester,
  ) async {
    final store = TaskStore(MemoryTaskRepository());
    await store.load();
    final hobby = await store.addList('Crocheting', kind: ListKind.folder);
    await tester.pumpWidget(
      StoreScope(
        store: store,
        child: MaterialApp(home: ProjectScreen(listId: hobby.id)),
      ),
    );
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.byKey(const ValueKey('page-theme-yarn')), findsOneWidget);
    await tester.tap(find.byTooltip('More'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('✨ Theme ideas'));
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(
      find.byKey(const ValueKey('theme-pick-leaves')),
      120,
      scrollable: find
          .descendant(
            of: find.byType(BottomSheet),
            matching: find.byType(Scrollable),
          )
          .first,
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('theme-pick-leaves')));
    await tester.pumpAndSettle();
    expect(store.pref('theme.${hobby.id}'), 'leaves');
    expect(find.byKey(const ValueKey('page-theme-leaves')), findsOneWidget);
    // The show ends after 30 s and nothing keeps ticking.
    await tester.pump(const Duration(seconds: 31));
    expect(tester.binding.hasScheduledFrame, isFalse);
  });
}
