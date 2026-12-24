import 'package:calm_tasks/app.dart';
import 'package:calm_tasks/core/models.dart';
import 'package:calm_tasks/data/task_repository.dart';
import 'package:calm_tasks/data/task_store.dart';
import 'package:calm_tasks/data/vibe_sync.dart';
import 'package:calm_tasks/platform/app_updater.dart';
import 'package:calm_tasks/platform/home_widget_bridge.dart';
import 'package:calm_tasks/core/habits.dart';
import 'package:calm_tasks/ui/habits/habit_widgets.dart';
import 'package:calm_tasks/ui/habits/water_card.dart';
import 'package:calm_tasks/ui/hub/home_tools.dart';
import 'package:calm_tasks/ui/hub/tools_hub.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

Future<TaskStore> _store() async {
  final store = TaskStore(
    MemoryTaskRepository(),
    clock: () => DateTime(2026, 12, 23, 9),
  );
  await store.load();
  return store;
}

Future<void> _app(WidgetTester tester, TaskStore store) async {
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

void main() {
  testWidgets('bar: Home, Tools, +, shortcut, Settings', (tester) async {
    final store = await _store();
    await _app(tester, store);
    expect(find.text('Home'), findsWidgets);
    expect(find.text('Tools'), findsOneWidget);
    expect(find.text('Settings'), findsWidgets);
    // The bar's shortcut starts as Calendar.
    expect(
      find.descendant(
        of: find.byKey(const ValueKey('bar-slot')),
        matching: find.text('Calendar'),
      ),
      findsOneWidget,
    );
    await tester.tap(find.text('Tools'));
    await tester.pumpAndSettle();
    expect(find.text('All tools'), findsOneWidget);
    expect(find.byKey(const ValueKey('tool-tasks')), findsOneWidget);
    expect(find.byKey(const ValueKey('tool-money')), findsOneWidget);

    // Hold a tool: put it on the bar, pin it to shortcuts.
    await tester.longPress(find.byKey(const ValueKey('tool-shopping')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('tool-bar')));
    await tester.pumpAndSettle();
    expect(store.pref('bar_slot'), 'tool:shopping');
    expect(
      find.descendant(
        of: find.byKey(const ValueKey('bar-slot')),
        matching: find.text('Shopping'),
      ),
      findsOneWidget,
    );
    await tester.longPress(find.byKey(const ValueKey('tool-plants')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('tool-pin')));
    await tester.pumpAndSettle();
    expect(shortcutKeys(store), ['tool:plants']);
    expect(find.byKey(const ValueKey('shortcut-tool:plants')), findsOneWidget);

    // Settings is its own tab now.
    await tester.tap(find.text('Settings').last);
    await tester.pumpAndSettle();
    expect(find.text('Appearance'), findsWidgets);
    await tester.pump(const Duration(seconds: 2));
  });

  testWidgets('shortcut to a project; Tasks tool filters, searches, sorts', (
    tester,
  ) async {
    final store = await _store();
    final p = await store.addList('Kitchen', kind: ListKind.project);
    await store.addTask(title: 'Paint cabinets', listId: p.id);
    await store.addTask(title: 'Call plumber', due: DateTime(2026, 12, 23));
    await store.addTask(
      title: 'Buy grout',
      listId: p.id,
      due: DateTime(2026, 12, 30),
    );
    final done = await store.addTask(title: 'Old thing');
    await store.toggleDone(done.id);
    await _app(tester, store);
    await tester.tap(find.text('Tools'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('shortcut-add')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(ValueKey('pick-project:${p.id}')));
    await tester.pumpAndSettle();
    expect(shortcutKeys(store), ['project:${p.id}']);
    await tester.tap(find.byKey(ValueKey('shortcut-project:${p.id}')));
    await tester.pumpAndSettle();
    expect(find.text('Kitchen'), findsWidgets);
    await tester.pageBack();
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const ValueKey('tool-tasks')));
    await tester.pumpAndSettle();
    expect(find.text('Paint cabinets'), findsOneWidget);
    expect(find.text('Call plumber'), findsOneWidget);
    expect(find.text('Old thing'), findsNothing);
    await tester.tap(find.byKey(const ValueKey('alltasks-show-today')));
    await tester.pumpAndSettle();
    expect(find.text('Call plumber'), findsOneWidget);
    expect(find.text('Paint cabinets'), findsNothing);
    await tester.ensureVisible(
      find.byKey(const ValueKey('alltasks-show-done')),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('alltasks-show-done')));
    await tester.pumpAndSettle();
    expect(find.text('Old thing'), findsOneWidget);
    await tester.ensureVisible(
      find.byKey(const ValueKey('alltasks-show-open')),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('alltasks-show-open')));
    await tester.pumpAndSettle();
    // Only the project's tasks.
    await tester.tap(find.byKey(const ValueKey('alltasks-list')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(ValueKey('alltasks-list-${p.id}')));
    await tester.pumpAndSettle();
    expect(find.text('Call plumber'), findsNothing);
    expect(find.text('Buy grout'), findsOneWidget);
    await tester.enterText(
      find.byKey(const ValueKey('alltasks-search')),
      'grout',
    );
    await tester.pumpAndSettle();
    expect(find.text('Paint cabinets'), findsNothing);
    expect(find.text('Buy grout'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('alltasks-sort')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('alltasks-sort-az')));
    await tester.pumpAndSettle();
    expect(store.pref('alltasks.sort'), 'az');
    await tester.pump(const Duration(seconds: 2));
  });

  testWidgets('+ opens everything in groups; hold adds for the view', (
    tester,
  ) async {
    final store = await _store();
    await _app(tester, store);
    await tester.tap(find.byType(FloatingActionButton));
    await tester.pumpAndSettle();
    expect(find.text('Add something'), findsOneWidget);
    // Build 257: an add list plus pinned / most-used tool pills.
    expect(find.text('PINNED & MOST USED'), findsOneWidget);
    for (final t in ['Goal', 'Plant', 'Test Run idea']) {
      expect(find.text(t), findsOneWidget);
    }
    // "+ Task" is also the Tasks tab's button (build 251).
    expect(find.text('Task'), findsWidgets);
    await tester.tapAt(const Offset(20, 40));
    await tester.pumpAndSettle();
    await tester.longPress(find.byType(FloatingActionButton));
    await tester.pumpAndSettle();
    expect(find.text('Add something'), findsNothing);
    expect(find.byKey(const ValueKey('task-save')), findsOneWidget);
    await tester.pump(const Duration(seconds: 2));
  });

  testWidgets('each tool: pill, card or off on Home', (tester) async {
    final store = await _store();
    await store.addTask(title: 'Call plumber', due: DateTime(2026, 12, 23));
    await _app(tester, store);
    // Shopping is a pill by default; Tasks is off.
    expect(homeShowOf(store, 'shopping'), HomeShow.pill);
    expect(homeShowOf(store, 'tasks'), HomeShow.off);
    expect(find.byKey(const ValueKey('home-card-tasks')), findsNothing);
    await tester.tap(find.text('Tools'));
    await tester.pumpAndSettle();
    await tester.longPress(find.byKey(const ValueKey('tool-tasks')).last);
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('home-show-card')));
    await tester.pumpAndSettle();
    expect(homeShowOf(store, 'tasks'), HomeShow.card);
    Navigator.of(tester.element(find.byKey(const ValueKey('home-show')))).pop();
    await tester.pumpAndSettle();
    await setHomeShow(store, 'shopping', HomeShow.off);
    for (final id in [
      'focus',
      'money',
      'packages',
      'food',
      'plants',
      'testrun',
    ]) {
      await setHomeShow(store, id, HomeShow.off);
    }
    await setHomeShow(store, 'notes', HomeShow.pill);
    await tester.tap(find.text('Home').last);
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('tool-notes')), findsOneWidget);
    final card = find.byKey(const ValueKey('home-card-tasks'));
    await tester.scrollUntilVisible(
      card,
      200,
      scrollable: find.byType(Scrollable).first,
    );
    expect(
      find.descendant(of: card, matching: find.text('1 due today')),
      findsOneWidget,
    );
    expect(
      find.descendant(of: card, matching: find.text('• Call plumber')),
      findsOneWidget,
    );
    expect(find.textContaining('Shopping'), findsNothing);
    await tester.tap(card);
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('alltasks-search')), findsOneWidget);
    await tester.pump(const Duration(seconds: 2));
  });

  testWidgets('PRODUCTIVITY and HABITS fold; habit circles stay', (
    tester,
  ) async {
    final store = await _store();
    await store.addHabit(
      Habit(
        id: 0,
        name: 'Water',
        color: 0xFF5B8DB8,
        createdAt: DateTime(2026, 12, 1),
        kind: HabitKind.amount,
        target: 8,
        step: 1,
        glass: true,
      ),
    );
    await store.addHabit(
      Habit(id: 0, name: 'Floss', color: 0xFF3F9A5B, createdAt: DateTime(2026)),
    );
    await _app(tester, store);
    expect(find.byType(WaterCard), findsOneWidget);
    expect(find.byType(HabitButton), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('fold-habits')));
    await tester.pumpAndSettle();
    expect(store.pref('home.collapsed.habits'), '1');
    expect(find.byType(WaterCard), findsNothing);
    // Build 231: the circles fold away with the cards.
    expect(find.byType(HabitButton), findsNothing);
    final fold = find.byKey(const ValueKey('fold-productivity'));
    await tester.scrollUntilVisible(
      fold,
      200,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.byKey(const ValueKey('add-task')), findsOneWidget);
    await tester.tap(fold);
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('add-task')), findsNothing);
    expect(find.text('Appointments'), findsNothing);
    await tester.tap(fold);
    await tester.pumpAndSettle();
    expect(find.text('Appointments'), findsOneWidget);
    await tester.pump(const Duration(seconds: 2));
  });

  test('icon changed on GitHub: get it again', () async {
    final store = await _store();
    final p = await store.addList('Trailersaver', kind: ListKind.project);
    final png = [0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A, 1, 2, 3];
    final asked = <Uri>[];
    final sync = VibeSync(
      store,
      get: (u) async {
        asked.add(u);
        if (u.host == 'api.github.com') {
          return (200, '{"default_branch":"dev"}'.codeUnits);
        }
        return u.path.endsWith('/icon.png') ? (200, png) : (404, <int>[]);
      },
    );
    var n = 0;
    sync.saveLogo = (id, bytes) async => '/logos/${n++}.png';
    await sync.link(p.id, 'me/trailersaver');
    await store.setPref('logo.${p.id}', '/logos/old.png');
    expect(await sync.refetchLogo(p.id), isTrue);
    expect(store.pref('logo.${p.id}'), '/logos/0.png');
    expect(asked.last.path, '/me/trailersaver/dev/assets/icon.png');
    expect(asked.last.queryParameters['v'], isNotNull);
    // Not following a repo: nothing to fetch.
    final other = await store.addList('Other', kind: ListKind.project);
    expect(await sync.refetchLogo(other.id), isFalse);
  });
}
