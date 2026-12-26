import 'package:calm_tasks/core/gaming.dart';
import 'package:calm_tasks/core/models.dart';
import 'package:calm_tasks/core/page_theme.dart';
import 'package:calm_tasks/core/print3d.dart';
import 'package:calm_tasks/data/task_repository.dart';
import 'package:calm_tasks/data/task_store.dart';
import 'package:calm_tasks/ui/projects/battery_cell.dart';
import 'package:calm_tasks/ui/projects/clay_ui.dart';
import 'package:calm_tasks/ui/projects/device_hero.dart';
import 'package:calm_tasks/ui/projects/page_theme_ui.dart';
import 'package:calm_tasks/ui/projects/print_ui.dart';
import 'package:calm_tasks/ui/store_scope.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

/// Build 383: the battery cell is always on the device page, Modeling
/// Clay wears the green mat with no Pottery, and 3D printing's build
/// plate reaches every page with cards that print in.

Future<(TaskStore, int)> _store(WidgetTester t, String name) async {
  final store = TaskStore(
    MemoryTaskRepository(),
    clock: () => DateTime(2026, 12, 26, 9),
  );
  await t.runAsync(() => store.load(seed: false));
  final l = (await t.runAsync(
    () => store.addList(name, kind: ListKind.project),
  ))!;
  return (store, l.id);
}

Widget _hero(TaskStore store, Device d, {VoidCallback? pair}) => StoreScope(
  store: store,
  child: MaterialApp(
    home: Scaffold(
      backgroundColor: Colors.indigo,
      body: SingleChildScrollView(
        child: DeviceHero(
          device: d,
          games: 0,
          save: (_) async {},
          onVibe: () {},
          onPair: pair,
          onCheck: pair,
        ),
      ),
    ),
  ),
);

void main() {
  testWidgets('no reading yet: a dashed cell that pairs, never hidden', (
    t,
  ) async {
    final (store, _) = await _store(t, 'Gaming');
    var pairs = 0;
    await t.pumpWidget(
      _hero(
        store,
        const Device(id: 'go', name: 'Legion Go'),
        pair: () {
          pairs++;
        },
      ),
    );
    await t.pump(const Duration(seconds: 1));
    expect(find.byKey(const ValueKey('device-battery-empty')), findsOneWidget);
    expect(find.text('pair to see it'), findsOneWidget);
    expect(find.text('--%'), findsOneWidget);
    await t.tap(find.byKey(const ValueKey('device-battery-empty-open')));
    await t.pump(const Duration(milliseconds: 300));
    expect(pairs, 1);
    // Paired but nothing in yet: tap to check.
    await t.pumpWidget(
      _hero(
        store,
        Device(
          id: 'go',
          name: 'Legion Go',
          companion: CompanionLink('10.0.0.2', 1, 't'),
        ),
      ),
    );
    await t.pump(const Duration(seconds: 1));
    expect(find.text('tap to check'), findsOneWidget);
    // A reading: the real cell takes its place.
    await t.pumpWidget(
      _hero(
        store,
        Device(
          id: 'go',
          name: 'Legion Go',
          health: const {'batteryPercent': 64},
          companion: CompanionLink(
            '10.0.0.2',
            1,
            't',
            lastSeen: DateTime.now(),
          ),
        ),
      ),
    );
    await t.pump(const Duration(seconds: 2));
    expect(find.byKey(const ValueKey('device-battery-empty')), findsNothing);
    expect(find.byType(BatteryCell), findsOneWidget);
  });

  test('Modeling Clay: green mat colors; Pottery stays hidden', () {
    final t = pageThemeById('clay')!;
    expect(t.label, 'Modeling clay');
    expect(t.bottom, 0xFF1F6B57);
    expect(ThemeData.estimateBrightnessForColor(Color(t.top)), Brightness.dark);
    expect(potteryShown, isFalse);
  });

  testWidgets('"Clay Projects" is renamed once to "Modeling Clay"', (t) async {
    final (store, id) = await _store(t, 'Clay Projects');
    final other = (await t.runAsync(
      () => store.addList('My clay stuff', kind: ListKind.project),
    ))!;
    await t.runAsync(() => renameClayProjects(store));
    expect(store.index.list(id)!.name, 'Modeling Clay');
    expect(store.index.list(other.id)!.name, 'My clay stuff');
    // Once only: a later rename back is left alone.
    await t.runAsync(
      () => store.updateList(
        store.index.list(id)!.copyWith(name: 'Clay Projects'),
      ),
    );
    await t.runAsync(() => renameClayProjects(store));
    expect(store.index.list(id)!.name, 'Clay Projects');
  });

  test('3D printing: the build plate, not light blue', () {
    final t = pageThemeById('printer')!;
    expect(t.bottom, 0xFF26282C);
    expect(t.accent, 0xFFFF6B1A);
    expect(ThemeData.estimateBrightnessForColor(Color(t.top)), Brightness.dark);
  });

  testWidgets('cards print in and end fully shown', (t) async {
    final (store, id) = await _store(t, '3D printing');
    await t.runAsync(
      () => savePrint(
        store,
        id,
        const PrintData(
          prints: [PrintJob(id: 'a', name: 'Hook', stage: 1)],
        ),
      ),
    );
    await t.pumpWidget(
      StoreScope(
        store: store,
        child: MaterialApp(
          home: Scaffold(
            body: SingleChildScrollView(child: PrintPanel(listId: id)),
          ),
        ),
      ),
    );
    await t.pumpAndSettle();
    expect(find.byType(PrintIn), findsWidgets);
    expect(find.byKey(const ValueKey('print-tile-a')), findsOneWidget);
    await t.pumpWidget(
      const MaterialApp(
        home: MediaQuery(
          data: MediaQueryData(disableAnimations: true),
          child: PrintIn(child: Text('hi')),
        ),
      ),
    );
    await t.pumpAndSettle();
    expect(find.text('hi'), findsOneWidget);
  });
}
