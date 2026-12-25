import 'package:calm_tasks/core/gaming.dart';
import 'package:calm_tasks/core/models.dart';
import 'package:calm_tasks/data/task_repository.dart';
import 'package:calm_tasks/data/task_store.dart';
import 'package:calm_tasks/ui/projects/device_tile.dart';
import 'package:calm_tasks/ui/projects/gaming_device_page.dart';
import 'package:calm_tasks/ui/projects/gaming_widgets.dart';
import 'package:calm_tasks/ui/store_scope.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

/// What cc build 11 sends from a Legion Go 2.
final goReport = <String, Object?>{
  'name': 'Legion Go',
  'os': 'Microsoft Windows 11 Home',
  'maker': 'LENOVO',
  'model': '83N0',
  'family': 'Legion Go 2 8AHP2',
  'cpu': 'AMD Ryzen Z2 Extreme w/ Radeon 890M Graphics',
  'ramMb': 31300,
  'gpu': 'AMD Radeon(TM) 890M Graphics',
  'display': {'width': 1920, 'height': 1200, 'refreshHz': 144},
  'battery': {'percent': 80, 'healthPercent': 92, 'designWh': 74},
  'storage': [
    {'mount': 'C:', 'totalMb': 953000, 'freeMb': 214000},
  ],
  'games': [
    {
      'source': 'steam',
      'id': '108710',
      'title': 'Alan Wake',
      'sizeMb': 92000,
      'installed': true,
    },
    {'source': 'epic', 'id': 'x', 'title': 'Hogwarts Legacy', 'sizeMb': 85000},
    {
      'source': 'gog',
      'id': 'y',
      'title': 'Owned elsewhere',
      'installed': false,
    },
  ],
  'roms': [
    {'system': 'ps2', 'folder': 'D:/roms/ps2', 'count': 61, 'sizeMb': 118000},
  ],
  'problems': ['disks: no answer in time'],
};

void main() {
  test(
    'a Legion Go 2 named "Lenovo Legion Go" gets the Go 2 and cc values',
    () {
      final old = lookupDevice('Lenovo Legion Go')!.toDevice('go');
      expect(old.chip, contains('Z1'));
      final d = applyCompanionReport(old, goReport, DateTime(2026, 12, 25));
      expect(d.name, 'Lenovo Legion Go 2');
      expect(d.year, 2025);
      expect(d.chip, 'AMD Ryzen Z2 Extreme');
      expect(d.graphics, 'AMD Radeon 890M');
      expect(d.ramGb, 32);
      expect(d.screen, '8.8" OLED · 144 Hz');
      expect(d.battery, '74 Wh');
      expect(
        d.measured,
        containsAll(['chip', 'graphics', 'ram', 'screen', 'battery', 'os']),
      );
      expect(d.installed.map((g) => g.title), ['Alan Wake', 'Hogwarts Legacy']);
      expect(d.gamesMb, 177000);
      expect(d.romSets.single.count, 61);
      expect(d.problems, ['disks: no answer in time']);
    },
  );

  test('what you typed stays; the CPU alone can name the device', () {
    const typed = Device(
      id: 'go',
      name: 'Big handheld',
      chip: 'My chip',
      typed: {'chip'},
    );
    final d = applyCompanionReport(typed, goReport, DateTime(2026, 12, 25));
    expect(d.chip, 'My chip');
    expect(d.measured.contains('chip'), isFalse);
    expect(d.name, 'Big handheld'); // a name you made up is kept
    expect(
      specFromReport({'cpu': 'AMD Ryzen Z2 Extreme'})?.name,
      'Lenovo Legion Go 2',
    );
    // Z1 Extreme is in several: no guess unless it's already one of them.
    expect(specFromReport({'cpu': 'AMD Ryzen Z1 Extreme'}), isNull);
    expect(
      specFromReport({
        'cpu': 'AMD Ryzen Z1 Extreme',
      }, current: 'ROG Ally')?.name,
      'ROG Ally',
    );
  });

  test('new device fields survive saving', () {
    const d = Device(
      id: 'go',
      name: 'Lenovo Legion Go 2',
      nickname: 'Big Go',
      installed: [
        ReportedGame('Alan Wake', source: 'steam', id: '1', sizeMb: 9),
      ],
      romSets: [RomSet('snes', count: 3, sizeMb: 4)],
      measured: {'chip'},
      typed: {'os'},
      problems: ['x'],
    );
    final b = Device.fromJson(d.toJson())!;
    expect(b.displayName, 'Big Go');
    expect(b.installed.single.sizeMb, 9);
    expect(b.romSets.single.system, 'snes');
    expect(b.measured, {'chip'});
    expect(b.typed, {'os'});
    expect(b.problems, ['x']);
    expect(ramGbFromMb(15800), 16);
    expect(
      cleanCpu('Intel(R) Core(TM) Ultra 7 155H'),
      'Intel Core Ultra 7 155H',
    );
  });

  Future<int> setUp(WidgetTester t, Device d) async {
    await t.binding.setSurfaceSize(const Size(420, 2600));
    addTearDown(() => t.binding.setSurfaceSize(null));
    final store = TaskStore(
      MemoryTaskRepository(),
      clock: () => DateTime(2026, 12, 25, 9),
    );
    await t.runAsync(() => store.load(seed: false));
    final l = await t.runAsync(
      () => store.addList('Gaming', kind: ListKind.project),
    );
    await t.runAsync(() => saveGaming(store, l!.id, GamingData(devices: [d])));
    await t.pumpWidget(
      StoreScope(
        store: store,
        child: MaterialApp(
          home: DevicePage(listId: l!.id, deviceId: d.id),
        ),
      ),
    );
    await t.pump(const Duration(seconds: 2));
    return l.id;
  }

  testWidgets('device page: nickname, no Retro/Modern, games here, cc tags', (
    t,
  ) async {
    final d = applyCompanionReport(
      lookupDevice('Lenovo Legion Go')!.toDevice('go'),
      goReport,
      DateTime(2026, 12, 25),
    ).copyWith(nickname: 'Big Go');
    await setUp(t, d);
    expect(find.text('Big Go'), findsWidgets);
    expect(find.textContaining('Lenovo Legion Go 2'), findsWidgets);
    expect(find.byKey(const ValueKey('device-use-emu')), findsNothing);
    expect(find.byKey(const ValueKey('device-era')), findsNothing);
    expect(find.byKey(const ValueKey('section-library')), findsNothing);
    expect(find.byKey(const ValueKey('section-status')), findsNothing);
    expect(find.byKey(const ValueKey('device-games-here')), findsOneWidget);
    // Build 312: three shelves of games here, ROMs behind a switch.
    expect(find.text('2 games ›'), findsOneWidget);
    expect(find.byKey(const ValueKey('here-game-0')), findsOneWidget);
    await t.ensureVisible(find.byKey(const ValueKey('here-roms')));
    await t.tap(find.byKey(const ValueKey('here-roms')));
    await t.pump(const Duration(milliseconds: 600));
    expect(find.text('PS2 ROMs · 61'), findsOneWidget);
    expect(find.byKey(const ValueKey('spec-cc-chip')), findsOneWidget);
    expect(find.text('games here'), findsOneWidget);
  });

  testWidgets('a spec you type gets your value and loses its cc tag', (
    t,
  ) async {
    final d = applyCompanionReport(
      const Device(id: 'go', name: 'Lenovo Legion Go 2'),
      goReport,
      DateTime(2026, 12, 25),
    );
    await setUp(t, d);
    await t.tap(find.byKey(const ValueKey('spec-Graphics')));
    await t.pumpAndSettle();
    await t.enterText(find.byType(TextField).last, 'Radeon 890M · 16 CUs');
    await t.tap(find.text('Save').last);
    await t.pump(const Duration(seconds: 1));
    expect(find.text('Radeon 890M · 16 CUs'), findsWidgets);
    expect(find.byKey(const ValueKey('spec-cc-graphics')), findsNothing);
  });

  testWidgets('tile: nickname, red update count, green cc dot', (t) async {
    final d = Device(
      id: 'go',
      name: 'Lenovo Legion Go 2',
      nickname: 'Big Go',
      software: const [
        SoftwareItem('RTSS', update: true),
        SoftwareItem('DuckStation', update: true),
      ],
      installed: const [ReportedGame('Alan Wake')],
      companion: CompanionLink('10.0.0.2', 1, 't', lastSeen: DateTime.now()),
    );
    await t.pumpWidget(
      MaterialApp(
        home: Scaffold(
          backgroundColor: Colors.indigo,
          body: SizedBox(
            height: 190,
            child: DeviceBubbleTile(
              device: d,
              games: gamesHereCount(d, const []),
              onTap: () {},
            ),
          ),
        ),
      ),
    );
    await t.pump(const Duration(seconds: 1));
    expect(find.text('Big Go'), findsOneWidget);
    expect(find.text('2'), findsOneWidget);
    expect(find.byKey(const ValueKey('device-tile-cc-on-go')), findsOneWidget);
    expect(find.textContaining('1 game'), findsOneWidget);
  });
}
