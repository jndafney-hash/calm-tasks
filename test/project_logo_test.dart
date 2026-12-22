import 'dart:io';

import 'package:calm_tasks/app.dart';
import 'package:calm_tasks/core/models.dart';
import 'package:calm_tasks/data/task_repository.dart';
import 'package:calm_tasks/data/task_store.dart';
import 'package:calm_tasks/platform/app_updater.dart';
import 'package:calm_tasks/platform/home_widget_bridge.dart';
import 'package:calm_tasks/ui/projects/project_logo.dart';
import 'package:calm_tasks/ui/projects/project_screen.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  testWidgets('a project with a logo shows it on its Today card', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1080, 2340);
    tester.view.devicePixelRatio = 2.75;
    addTearDown(tester.view.reset);
    final store = TaskStore(
      MemoryTaskRepository(),
      clock: () => DateTime(2026, 12, 22, 9),
    );
    await store.load(seed: false);
    final area = await store.addList(
      'Vibe coding',
      color: 0xFF2F8FBF,
      kind: ListKind.folder,
    );
    final p = await store.addList(
      'TrailerSaver',
      color: 0xFF2F8FBF,
      kind: ListKind.project,
      parentId: area.id,
    );
    final f = File('${Directory.systemTemp.createTempSync().path}/l.png')
      ..writeAsBytesSync(const [0x89, 0x50, 0x4E, 0x47]);
    await store.setPref('logo.${p.id}', f.path);
    await store.setPref('today_mode', 'projects');
    await tester.pumpWidget(
      CalmTasksApp(
        store: store,
        widgets: HomeWidgetBridge(),
        updater: AppUpdater(),
      ),
    );
    await tester.pump(const Duration(seconds: 1));
    final logo = find.byType(ProjectLogo);
    expect(logo, findsWidgets);
    expect(
      tester.widgetList<ProjectLogo>(logo).any((l) => l.path == f.path),
      isTrue,
    );
    await tester.runAsync(() => removeProjectLogo(store, p.id));
    expect(logoPathOf(store, p.id), isNull);
    expect(f.existsSync(), isFalse);
  });

  testWidgets('change the icon of a project from its menu', (tester) async {
    tester.view.physicalSize = const Size(1080, 2340);
    tester.view.devicePixelRatio = 2.75;
    addTearDown(tester.view.reset);
    final store = TaskStore(
      MemoryTaskRepository(),
      clock: () => DateTime(2026, 12, 22, 9),
    );
    await store.load(seed: false);
    final p = await store.addList(
      'Emulation',
      color: 0xFF7B61C9,
      kind: ListKind.project,
    );
    await tester.pumpWidget(
      CalmTasksApp(
        store: store,
        widgets: HomeWidgetBridge(),
        updater: AppUpdater(),
      ),
    );
    await tester.pumpAndSettle();
    Navigator.of(tester.element(find.byType(Scaffold).first)).push(
      MaterialPageRoute<void>(builder: (_) => ProjectScreen(listId: p.id)),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('More'));
    await tester.pumpAndSettle();
    expect(find.text('Add files'), findsOneWidget);
    await tester.tap(find.text('Change icon or picture'));
    await tester.pumpAndSettle();
    expect(find.text('Use my own picture'), findsOneWidget);
    await tester.tap(find.byTooltip('game'));
    await tester.pumpAndSettle();
    expect(projectIconOf(store, p.id), Icons.sports_esports_outlined);
    expect(find.byIcon(Icons.sports_esports_outlined), findsWidgets);
  });
}
