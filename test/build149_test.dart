import 'package:calm_tasks/app.dart';
import 'package:calm_tasks/core/models.dart';
import 'package:calm_tasks/core/task_fields.dart';
import 'package:calm_tasks/data/task_repository.dart';
import 'package:calm_tasks/data/task_store.dart';
import 'package:calm_tasks/platform/app_updater.dart';
import 'package:calm_tasks/platform/home_widget_bridge.dart';
import 'package:calm_tasks/ui/projects/project_screen.dart';
import 'package:calm_tasks/ui/task/task_detail_screen.dart';
import 'package:calm_tasks/ui/widgets/shortcut_dock.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

Future<TaskStore> _store() async {
  var tick = 0;
  final store = TaskStore(
    MemoryTaskRepository(),
    clock: () => DateTime(2026, 12, 23, 9, 0, tick++),
  );
  await store.load(seed: false);
  return store;
}

Future<void> _pump(WidgetTester tester, TaskStore store) async {
  tester.view.physicalSize = const Size(1080, 2340);
  tester.view.devicePixelRatio = 2.75;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    CalmTasksApp(
      store: store,
      widgets: HomeWidgetBridge(),
      updater: AppUpdater(),
    ),
  );
  await tester.pumpAndSettle();
}

/// A phone with two apps; records what was opened.
List<String> _fakePhone(WidgetTester tester) {
  final opened = <String>[];
  tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
    const MethodChannel('calm_tasks/links'),
    (c) async => switch (c.method) {
      'apps' => [
        {'pkg': 'com.procreate', 'label': 'Procreate'},
        {'pkg': 'com.walmart.android', 'label': 'Walmart'},
      ],
      'appIcon' => null,
      'openApp' => () {
        opened.add('${(c.arguments as Map)['pkg']}');
        return true;
      }(),
      _ => null,
    },
  );
  return opened;
}

void main() {
  test('App is a detail kind, stored at the end', () {
    expect(FieldKind.app.index, 5);
    expect(FieldKind.app.label, 'App');
    expect(fieldUri(FieldKind.app, 'com.x'), isNull);
    final f = TaskField.fromRow({
      'id': 1,
      'task_id': 2,
      'kind': 5,
      'label': 'Walmart',
      'value': 'com.walmart.android',
    });
    expect((f.kind, f.label), (FieldKind.app, 'Walmart'));
  });

  testWidgets('a task detail: pick an app, then open it', (tester) async {
    final opened = _fakePhone(tester);
    final store = await _store();
    final t = await store.addTask(title: 'Order groceries');
    await _pump(tester, store);
    final home = tester.element(find.byType(Scaffold).first);
    Navigator.of(home).push(TaskDetailScreen.route(t.id));
    await tester.pumpAndSettle();
    final add = find.textContaining('Add a phone, email, website, app');
    await tester.ensureVisible(add);
    await tester.pumpAndSettle();
    await tester.tap(add);
    await tester.pumpAndSettle();
    await tester.tap(find.text('App'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const ValueKey('app-search')), 'wal');
    await tester.pumpAndSettle();
    expect(find.text('Procreate'), findsNothing);
    await tester.tap(find.byKey(const ValueKey('app-com.walmart.android')));
    await tester.pumpAndSettle();
    final f = store.fieldsFor(t.id).single;
    expect(
      (f.kind, f.value, f.label),
      (FieldKind.app, 'com.walmart.android', 'Walmart'),
    );
    await tester.ensureVisible(
      find.byKey(const ValueKey('open-app-com.walmart.android')),
    );
    await tester.pumpAndSettle();
    await tester.tap(
      find.byKey(const ValueKey('open-app-com.walmart.android')),
    );
    await tester.pumpAndSettle();
    expect(opened, ['com.walmart.android']);
  });

  testWidgets('a project: add an app to its shortcut dock', (tester) async {
    final opened = _fakePhone(tester);
    final store = await _store();
    final p = await store.addList('Clay', kind: ListKind.project);
    await _pump(tester, store);
    final home = tester.element(find.byType(Scaffold).first);
    Navigator.of(home).push(
      MaterialPageRoute<void>(builder: (_) => ProjectScreen(listId: p.id)),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(ValueKey('dock-add-${p.id}')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('dock-add-app')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('app-com.procreate')));
    await tester.pumpAndSettle();
    expect(dockOf(store, p.id).single.label, 'Procreate');
    await tester.tap(find.byKey(const ValueKey('dock-item-0')));
    await tester.pumpAndSettle();
    expect(opened, ['com.procreate']);
  });

  testWidgets('Today: Upcoming and Backlog start folded; Today stands out', (
    tester,
  ) async {
    final store = await _store();
    await store.addTask(title: 'Water plants', due: DateTime(2026, 12, 23));
    await store.addTask(title: 'Dentist call', due: DateTime(2026, 12, 30));
    await store.addTask(title: 'Someday paint shed');
    await _pump(tester, store);
    expect(find.text('Water plants'), findsOneWidget);
    expect(find.byKey(const ValueKey('today-panel')), findsOneWidget);
    expect(find.text('Dentist call'), findsNothing);
    expect(find.text('Someday paint shed'), findsNothing);
    await tester.tap(find.byKey(const ValueKey('section-upcoming')));
    await tester.pumpAndSettle();
    expect(find.text('Dentist call'), findsOneWidget);
    await tester.ensureVisible(find.byKey(const ValueKey('section-someday')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('section-someday')));
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(
      find.text('Someday paint shed'),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.text('Someday paint shed'), findsOneWidget);
  });
}
