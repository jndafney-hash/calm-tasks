import 'dart:io';

import 'package:calm_tasks/core/clay_catalog.dart';
import 'package:calm_tasks/core/gaming.dart';
import 'package:calm_tasks/core/supplies.dart';
import 'package:calm_tasks/data/task_repository.dart';
import 'package:calm_tasks/data/task_store.dart';
import 'package:calm_tasks/platform/companion_client.dart';
import 'package:calm_tasks/data/typing_net.dart';
import 'package:calm_tasks/ui/drafts/typing_watch.dart';
import 'package:calm_tasks/ui/projects/app_picker.dart';
import 'package:calm_tasks/ui/store_scope.dart';
import 'package:calm_tasks/ui/widgets/keep_place.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

/// Long-text boxes without a `Draft` of their own, and why that's fine.
/// A new screen with a multi-line box must add a Draft or a line here.
const _noDraft = {
  'lib/ui/bugs/markup.dart': 'a label drawn on the picture',
  'lib/ui/bugs/markup_board.dart': 'a label drawn on the picture',
  'lib/ui/bugs/touch_sheet.dart': 'saves as you type, in the report draft',
  'lib/ui/habits/goal_checkins.dart': 'saves as you type',
  'lib/ui/habits/log_sheet.dart': 'saves as you type',
  'lib/ui/notes/note_editor_screen.dart': 'the note saves itself',
  'lib/ui/projects/app_standards_ui.dart': 'saves as you type',
  'lib/ui/projects/idea_page.dart': 'saves as you type and on leave',
  'lib/ui/calendar/journal_ui.dart': 'saves as you type',
  'lib/ui/tools/package_page.dart': 'saves as you type',
  'lib/ui/projects/gaming_widgets.dart': 'short dialog: Recently typed',
  'lib/ui/projects/project_extras_ui.dart': 'short dialogs: Recently typed',
  'lib/ui/settings/test_run_player.dart': 'short dialogs: Recently typed',
  'lib/ui/tools/link_import_screen.dart': 'pasted links: Recently typed',
  'lib/ui/vault/vault_screen.dart': 'secrets are never kept as drafts',
};

void main() {
  test('Every long text box keeps a draft (or says why not)', () {
    final missing = <String>[];
    for (final f in Directory('lib/ui').listSync(recursive: true)) {
      if (f is! File || !f.path.endsWith('.dart')) continue;
      final s = f.readAsStringSync();
      final long = s.contains('maxLines: null') || s.contains('minLines:');
      if (!long) continue;
      final has = s.contains('Draft(') || s.contains('Draft.of(');
      final path = f.path.replaceAll(r'\', '/');
      if (!has && !_noDraft.containsKey(path)) missing.add(path);
    }
    expect(missing, isEmpty, reason: 'Add a Draft (or a reason above)');
  });

  testWidgets('Safety net: typing anywhere is kept, passwords are not', (
    tester,
  ) async {
    final store = TaskStore(
      MemoryTaskRepository(),
      clock: () => DateTime(2026, 12, 25, 9),
    );
    await tester.runAsync(() => store.load(seed: false));
    final watch = TypingWatch(store)..start();
    addTearDown(watch.stop);
    final a = TextEditingController();
    final pw = TextEditingController();
    final pass = FocusNode();
    addTearDown(pass.dispose);
    await tester.pumpWidget(
      StoreScope(
        store: store,
        child: MaterialApp(
          home: Scaffold(
            body: Column(
              children: [
                TextField(key: const ValueKey('a'), controller: a),
                TextField(
                  key: const ValueKey('pw'),
                  controller: pw,
                  focusNode: pass,
                  obscureText: true,
                ),
              ],
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.byKey(const ValueKey('a')));
    await tester.pump();
    await tester.enterText(
      find.byKey(const ValueKey('a')),
      'A long answer I typed and then backed out of',
    );
    await tester.pump();
    // Too short: not kept.
    await tester.tap(find.byKey(const ValueKey('pw')));
    await tester.pump();
    await tester.enterText(
      find.byKey(const ValueKey('pw')),
      'my secret password here!!',
    );
    pass.unfocus();
    await tester.pump();
    final kept = TypingNet(store).all;
    expect(kept.single.text, 'A long answer I typed and then backed out of');
    expect(kept.any((t) => t.text.contains('secret')), isFalse);
    await tester.pumpWidget(const SizedBox());
    a.dispose();
    pw.dispose();
  });

  testWidgets('A render answer comes back after backing out', (tester) async {
    final store = TaskStore(
      MemoryTaskRepository(),
      clock: () => DateTime(2026, 12, 25, 9),
    );
    await tester.runAsync(() => store.load(seed: false));
    final c = TextEditingController();
    var d = Draft(store, 'render.1.r1', c);
    c.text = 'C, but with the blue from A';
    d.dispose();
    c.dispose();
    await tester.runAsync(() async {});
    // Opening the same render again: silently back.
    final c2 = TextEditingController();
    d = Draft(store, 'render.1.r1', c2);
    expect(c2.text, 'C, but with the blue from A');
    // Sent: a new render answer starts blank.
    d.sent();
    d.dispose();
    final c3 = TextEditingController();
    Draft(store, 'render.1.r1', c3).dispose();
    expect(c3.text, isEmpty);
    c2.dispose();
    c3.dispose();
  });

  test('cc 15 setup: checklist from the report', () {
    final d = applyCompanionReport(const Device(id: 'd', name: 'Legion Go'), {
      'companion': {
        'build': 15,
        'autoUpdate': false,
        'background': true,
        'romFolders': 0,
        'appFolders': 0,
        'canSelfUpdate': true,
      },
    }, DateTime(2026, 12, 25));
    final s = d.setup!;
    expect(s.build, 15);
    final checks = s.checks();
    expect(checks.where((c) => c.$2 == false).length, 2); // updates, ROMs
    expect(checks.first.$2, isTrue);
    // Kept with the device.
    final back = Device.fromJson(d.toJson())!;
    expect(back.setup!.romFolders, 0);
    expect(back.setup!.background, isTrue);
  });

  test('Phone storage is listed once', () {
    final l = uniqueDrives(const [
      DriveInfo('/data', 120000, 40000),
      DriveInfo('/storage/emulated/0', 120000, 40010),
      DriveInfo('/storage/1234-ABCD', 250000, 200000),
    ]);
    expect([for (final d in l) driveLabel(d.mount)], ['Phone', 'SD card']);
    final dev = applyCompanionReport(const Device(id: 'p', name: 'Odin 2'), {
      'storage': [
        {'mount': '/data', 'totalMb': 120000, 'freeMb': 40000},
        {'mount': '/storage/emulated/0', 'totalMb': 120000, 'freeMb': 40000},
      ],
    }, DateTime(2026, 12, 25));
    expect(dev.drives.length, 1);
    expect(dev.storageGb, (120000 / 1024).round());
  });

  test('Prices: per-ounce math and marked estimates', () {
    expect(ouncesIn('Sculpey Premo White 2 oz'), 2);
    expect(ouncesIn('Sculpey Original 1 lb block'), 16);
    expect(ouncesIn('Fimo Soft 57g'), closeTo(2.01, 0.01));
    expect(ouncesIn('Premo 2 oz, pack of 3'), 6);
    expect(ouncesIn('Clay tool set'), isNull);
    expect(perOunce(const Offer(title: 'Premo 2 oz', price: 3.5)), r'$1.75/oz');
    expect(clayEstimateText('Premo'), contains('~'));
    expect(clayEstimateText('Premo'), contains('estimate'));
    expect(clayEstimateText('Nope'), isEmpty);
  });

  testWidgets('+ App lists every app on the paired device', (tester) async {
    fetchDeviceApps = (_) async => [
      {'name': 'RetroArch', 'version': '1.19'},
      {'name': 'Steam', 'source': 'installed'},
      {'name': 'Playnite'},
    ];
    addTearDown(() => fetchDeviceApps = fetchCompanionApps);
    SoftwareItem? got;
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => Scaffold(
            body: TextButton(
              onPressed: () async => got = await showModalBottomSheet(
                context: context,
                isScrollControlled: true,
                builder: (_) => const AppPicker(
                  device: Device(
                    id: 'd',
                    name: 'Legion Go',
                    companion: CompanionLink('10.0.0.2', 47823, 't'),
                    software: [SoftwareItem('Steam')],
                  ),
                ),
              ),
              child: const Text('open'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('app-picker-RetroArch')), findsOneWidget);
    expect(find.byKey(const ValueKey('app-picker-Playnite')), findsOneWidget);
    await tester.enterText(
      find.byKey(const ValueKey('app-picker-search')),
      'retro',
    );
    await tester.pump();
    expect(find.byKey(const ValueKey('app-picker-Playnite')), findsNothing);
    await tester.tap(find.byKey(const ValueKey('app-picker-RetroArch')));
    await tester.pumpAndSettle();
    expect(got?.name, 'RetroArch');
    expect(got?.version, '1.19');
  });
}
