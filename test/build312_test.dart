import 'package:calm_tasks/core/gaming.dart';
import 'package:calm_tasks/core/models.dart';
import 'package:calm_tasks/data/task_repository.dart';
import 'package:calm_tasks/data/task_store.dart';
import 'package:calm_tasks/ui/projects/device_here.dart';
import 'package:calm_tasks/ui/projects/device_sections.dart';
import 'package:calm_tasks/ui/projects/gaming_widgets.dart';
import 'package:calm_tasks/ui/projects/gaming_device_page.dart';
import 'package:calm_tasks/ui/store_scope.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

// A 1x1 PNG, as cc 12 sends app icons.
const _png =
    'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mNk+M9QDwADhgGAWjR9awAAAABJRU5ErkJggg==';

/// What cc build 12 sends from a Legion Go 2 with an SD card.
final report = <String, Object?>{
  'name': 'Legion Go',
  'family': 'Legion Go 2 8AHP2',
  'storage': [
    {'mount': 'C:', 'totalMb': 1000000, 'freeMb': 182000},
    {'mount': 'D:', 'totalMb': 512000, 'freeMb': 75000},
  ],
  'games': [
    for (var i = 0; i < 40; i++)
      {
        'source': 'steam',
        'id': '${1000 + i}',
        'title': 'Game $i',
        'sizeMb': 1024 * (i + 1),
        'installed': true,
        'path': i.isEven ? r'C:\Steam' : r'D:\SteamLibrary',
      },
  ],
  'roms': [
    {'system': 'ps2', 'folder': 'D:/roms/ps2', 'count': 61, 'sizeMb': 118000},
  ],
  'apps': [
    {'name': 'RetroArch', 'version': '1.20', 'source': 'steam', 'icon': _png},
    {'name': 'Steam', 'source': 'installed'},
  ],
};

void main() {
  test('games know their drive; apps keep their icon', () {
    final d = applyCompanionReport(
      const Device(id: 'go', name: 'Legion Go 2'),
      report,
      DateTime(2026, 12, 25),
    );
    expect(d.installed.first.drive, 'C:');
    expect(d.installed[1].drive, 'D:');
    final ra = d.software.firstWhere((s) => s.name == 'RetroArch');
    expect(ra.icon, _png);
    expect(ra.where, 'steam');
    final back = SoftwareItem.fromJson(ra.toJson())!;
    expect(back.icon, _png);
    expect(ReportedGame.fromJson(d.installed[1].toJson())!.drive, 'D:');
    expect(ra.copyWith(update: true).icon, _png);
  });

  test('drives by name', () {
    expect(driveOf(r'D:\SteamLibrary', ['C:', 'D:']), 'D:');
    expect(
      driveOf('/storage/ABCD-1234/roms', [
        '/storage/emulated',
        '/storage/ABCD-1234',
      ]),
      '/storage/ABCD-1234',
    );
    expect(driveOf(r'E:\Games', ['C:']), 'E:');
    expect(driveOf('', ['C:']), '');
    expect(driveLabel('C:'), 'C:');
    expect(driveLabel('/storage/emulated'), 'Phone');
    expect(driveLabel('/storage/ABCD-1234'), 'SD card');
  });

  test('time since cc answered', () {
    final now = DateTime(2026, 12, 25, 12);
    expect(ccAgo(now.subtract(const Duration(minutes: 2)), now), '2 min ago');
    expect(ccAgo(now.subtract(const Duration(hours: 3)), now), '3 h ago');
    expect(ccAgo(DateTime(2026, 12, 1), now), 'Dec 1');
    expect(ccAgo(null, now), '');
  });

  testWidgets('device page: compact storage, 3 shelves, real icons, logo', (
    t,
  ) async {
    t.view.physicalSize = const Size(1080, 2400);
    t.view.devicePixelRatio = 2.6;
    addTearDown(t.view.reset);
    final d =
        applyCompanionReport(
          const Device(id: 'go', name: 'Legion Go 2'),
          report,
          DateTime.now(),
        ).copyWith(
          companion: CompanionLink(
            '10.0.0.2',
            4777,
            't',
            lastSeen: DateTime.now(),
          ),
        );
    final store = TaskStore(MemoryTaskRepository());
    await t.runAsync(() => store.load(seed: false));
    final l = await t.runAsync(
      () => store.addList('Gaming', kind: ListKind.project),
    );
    await t.runAsync(() => saveGaming(store, l!.id, GamingData(devices: [d])));
    await t.pumpWidget(
      StoreScope(
        store: store,
        child: MaterialApp(
          home: DevicePage(listId: l!.id, deviceId: 'go'),
        ),
      ),
    );
    await t.pump(const Duration(seconds: 2));
    // Storage: totals, then one line per drive.
    expect(find.byKey(const ValueKey('device-storage')), findsOneWidget);
    expect(find.byKey(const ValueKey('drive-0')), findsOneWidget);
    expect(find.byKey(const ValueKey('drive-1')), findsOneWidget);
    expect(find.byKey(const ValueKey('storage-cc-logo')), findsOneWidget);
    expect(find.byKey(const ValueKey('hero-cc-on')), findsOneWidget);
    expect(find.text('cc'), findsNothing);
    // Three shelves; the rest fold behind "＋ N more".
    expect(find.text('40 games ›'), findsOneWidget);
    final shown = find.byWidgetPredicate(
      (w) =>
          w.key is ValueKey &&
          '${(w.key as ValueKey).value}'.startsWith('here-game-'),
    );
    final n = shown.evaluate().length;
    expect(n, greaterThan(0));
    expect(n, lessThan(40));
    expect(find.text('＋ ${40 - n} more on this device ▾'), findsOneWidget);
    // Biggest first, with drive and size.
    expect(find.text('D: · 40 GB'), findsOneWidget);
    // Tap a game: its card.
    for (var i = 0; i < 8; i++) {
      final y = t.getCenter(find.byKey(const ValueKey('here-game-0'))).dy;
      if (y > 120 && y < 700) break;
      await t.dragFrom(const Offset(200, 600), const Offset(0, -250));
      await t.pump(const Duration(seconds: 2));
    }
    await t.tap(find.byKey(const ValueKey('here-game-0')));
    await t.pump(const Duration(milliseconds: 600));
    expect(find.byKey(const ValueKey('here-game-card')), findsOneWidget);
    expect(find.text('Game 39'), findsWidgets);
    expect(find.text('40 GB on D:'), findsOneWidget);
    await t.tapAt(const Offset(10, 10));
    await t.pump(const Duration(milliseconds: 600));
    // Tap the words: the full shelf for this device.
    await t.pump(const Duration(milliseconds: 600));
    await t.dragFrom(const Offset(200, 600), const Offset(0, -250));
    await t.pump(const Duration(milliseconds: 400));
    await t.pump(const Duration(seconds: 2)); // the scroll settles
    expect(find.byKey(const ValueKey('here-game-card')), findsNothing);
    await t.tap(find.byKey(const ValueKey('here-more')));
    await t.pump();
    await t.pump(const Duration(milliseconds: 800));
    expect(find.byKey(const ValueKey('shelf-page')), findsOneWidget);
    expect(find.text('📚 On Legion Go 2'), findsOneWidget);
  });

  testWidgets('an app tile shows the icon cc sent', (t) async {
    await t.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: AppIcon(
            item: const SoftwareItem('RetroArch', icon: _png),
            index: 0,
            onTap: () {},
          ),
        ),
      ),
    );
    await t.pump();
    expect(
      find.byKey(const ValueKey('app-real-icon-RetroArch')),
      findsOneWidget,
    );
    expect(appWhereLabel('folder'), 'Emulator folder');
  });
}
