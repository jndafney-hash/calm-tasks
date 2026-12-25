import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';

import 'package:calm_tasks/core/hobby_kit.dart';
import 'package:calm_tasks/core/models.dart';
import 'package:calm_tasks/core/print3d.dart';
import 'package:calm_tasks/data/task_repository.dart';
import 'package:calm_tasks/data/task_store.dart';
import 'package:calm_tasks/platform/ai_key.dart';
import 'package:calm_tasks/platform/bambu_lan.dart';
import 'package:calm_tasks/ui/projects/print_ui.dart';
import 'package:calm_tasks/ui/store_scope.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

Future<TaskStore> _store() async {
  final s = TaskStore(
    MemoryTaskRepository(),
    clock: () => DateTime(2026, 12, 25, 10),
  );
  await s.load(seed: false);
  return s;
}

/// A trimmed full report, the way a P1S sends it after "pushall".
Map<String, Object?> _full() => {
  'print': {
    'gcode_state': 'RUNNING',
    'subtask_name': 'Articulated dragon',
    'mc_percent': 64,
    'mc_remaining_time': 72,
    'layer_num': 142,
    'total_layer_num': 220,
    'nozzle_temper': 215.2,
    'nozzle_target_temper': 215,
    'bed_temper': 59.8,
    'bed_target_temper': 60,
    'chamber_temper': 31,
    'print_error': 0,
    'ams': {
      'tray_now': '1',
      'ams': [
        {
          'id': '0',
          'tray': [
            {
              'id': '0',
              'tray_type': 'PLA',
              'tray_color': '1F1F1FFF',
              'remain': 12,
            },
            {
              'id': '1',
              'tray_type': 'PLA',
              'tray_color': '22A35AFF',
              'remain': 65,
            },
            {'id': '2'},
            {'id': '3', 'tray_type': 'PETG', 'tray_color': 'F4F4F2FF'},
          ],
        },
      ],
    },
  },
};

class _FakePrinter implements PrinterConnection {
  void Function(Object? msg)? send;
  bool closed = false;
  @override
  Future<String?> open(void Function(Object? msg) onMessage) async {
    send = onMessage;
    return null;
  }

  @override
  Future<void> close() async => closed = true;
}

Widget _app(TaskStore store, Widget child) => StoreScope(
  store: store,
  child: MaterialApp(
    home: Scaffold(
      body: SingleChildScrollView(
        child: RepaintBoundary(key: const ValueKey('shot'), child: child),
      ),
    ),
  ),
);

/// With SHOT=dir, saves a picture of the page (to check the look).
Future<void> _shot(WidgetTester tester, String name) async {
  final out = Platform.environment['SHOT'];
  if (out == null) return;
  await tester.runAsync(() async {
    final b = tester.renderObject(
      find.byKey(const ValueKey('shot')).first,
    ) as RenderRepaintBoundary;
    final img = await b.toImage(pixelRatio: 2);
    final png = await img.toByteData(format: ui.ImageByteFormat.png);
    File('$out/$name.png').writeAsBytesSync(png!.buffer.asUint8List());
  });
}

PrintData _data() => const PrintData(
  prints: [
    PrintJob(
      id: 'dragon',
      name: 'Dragon',
      emoji: '🐉',
      stage: 3,
      grams: 85,
      spools: ['black'],
    ),
    PrintJob(
      id: 'planter',
      name: 'Planter',
      emoji: '🪴',
      stage: 2,
      grams: 96,
      spools: ['black'],
    ),
    PrintJob(id: 'hook', name: 'Hook', stage: 0),
  ],
  spools: [
    Spool(id: 'black', name: 'Black', color: 0xFF1F1F1F, grams: 120),
    Spool(id: 'white', name: 'White', color: 0xFFF4F4F2, grams: 780),
    Spool(
      id: 'silk',
      name: 'Silk gold',
      color: 0xFFD8A94A,
      type: 'PLA Silk',
      grams: 90,
    ),
  ],
);

void main() {
  setUp(() {
    AiKey.seal = (t) async => 'sealed:$t';
    AiKey.unseal = (t) async => t.substring(7);
  });

  test('prints, spools and printers keep through JSON', () {
    final d = _data().putPrinter(
      const PrinterInfo(
        id: 'p1',
        name: 'P1S left',
        host: '192.168.1.40',
        serial: '01P00A123456789',
      ),
    );
    final back = PrintData.fromJson(jsonDecode(jsonEncode(d.toJson())));
    expect(back.prints.map((p) => p.id), ['dragon', 'planter', 'hook']);
    expect(back.print('dragon')!.grams, 85);
    expect(back.spool('silk')!.type, 'PLA Silk');
    expect(back.printer('p1')!.linked, isTrue);
    // The access code is never in the page's JSON.
    expect(jsonEncode(d.toJson()), isNot(contains('code')));
    // A printer saved with a public address loses it.
    final bad = PrinterInfo.fromJson({
      'id': 'x',
      'n': 'X',
      'h': '8.8.8.8',
      's': 'ABC12345',
    });
    expect(bad!.host, '');
    expect(bad.linked, isFalse);
  });

  test('only your own network; serials are letters and digits', () {
    for (final h in [
      '192.168.1.40',
      '10.0.0.7',
      '172.16.4.2',
      '172.31.255.1',
    ]) {
      expect(isLanHost(h), isTrue, reason: h);
    }
    for (final h in [
      '8.8.8.8',
      '172.32.0.1',
      '192.169.1.1',
      '192.168.1.300',
      'printer.local',
      '',
      '192.168.1',
    ]) {
      expect(isLanHost(h), isFalse, reason: h);
    }
    expect(isSerial('01P00A123456789'), isTrue);
    expect(isSerial('01P00A/../#'), isFalse);
    expect(isSerial('short'), isFalse);
  });

  test('printer reports: full, then just the changes', () {
    final now = DateTime(2026, 12, 25, 10);
    var s = applyReport(const PrinterStatus(), _full(), now);
    expect(s.state, 'RUNNING');
    expect(s.printing, isTrue);
    expect(s.label, 'Printing');
    expect(s.job, 'Articulated dragon');
    expect(s.percent, 64);
    expect(s.layer, 142);
    expect(s.layers, 220);
    expect(s.nozzle.round(), 215);
    expect(s.bedTarget, 60);
    expect(s.ams.length, 4);
    expect(s.ams[0].color, 0xFF1F1F1F);
    expect(s.ams[1].remain, 65);
    expect(s.ams[2].empty, isTrue);
    expect(s.trayNow, 1);
    expect(timeLeft(s.minutesLeft), '1 h 12 m');
    // A small update keeps the rest.
    s = applyReport(s, {
      'print': {'mc_percent': 65, 'layer_num': 144, 'mc_remaining_time': 70},
    }, now);
    expect(s.percent, 65);
    expect(s.layer, 144);
    expect(s.job, 'Articulated dragon');
    expect(s.ams.length, 4);
    // Nothing loaded / the external spool → no AMS slot.
    s = applyReport(s, {
      'print': {
        'gcode_state': 'FINISH',
        'ams': {'tray_now': '255'},
      },
    }, now);
    expect(s.label, 'Done');
    expect(s.trayNow, -1);
    // Junk is ignored.
    expect(applyReport(s, 'nope', now).percent, 65);
    expect(applyReport(s, {'info': {}}, now).state, 'FINISH');
    expect(trayColor('zz'), isNull);
    expect(timeLeft(42), '42 m');
  });

  test('a finished print takes its grams off; short spools', () {
    final d = _data();
    final short = shortSpools(d);
    // Black has 120 g: the dragon (85) fits, the planter (96) fits on its
    // own, both are flagged only when one doesn't fit.
    expect(short, isEmpty);
    final used = useFilament(
      d,
      d.print('dragon')!,
    ).putPrint(moveStage(d.print('dragon')!, 4, DateTime(2026, 12, 25)));
    expect(used.spool('black')!.grams, 35);
    final after = shortSpools(used);
    expect(after.single.$1.id, 'planter');
    expect(after.single.$3, 96);
    expect(used.lowSpools.map((s) => s.id), ['black', 'silk']);
    expect(
      designLink('https://makerworld.com/en/models/12345-articulated-dragon')!
          .title,
      'articulated dragon',
    );
    expect(designLink('http://example.com/x'), isNull);
    // A page from before 363 brings its kit cards over.
    final k = const KitData()
        .upsert('queue', const KitItem(id: 'a', name: 'Vase', stage: 3))
        .upsert(
          'filament',
          const KitItem(id: 'b', name: 'Orange', amount: 90, color: 0xFFFF7A1A),
        );
    final m = fromKit(k);
    expect(m.prints.single.stage, 3);
    expect(m.spools.single.grams, 90);
    expect(m.spools.single.low, isTrue);
  });

  testWidgets('the page: queue, needs you, spools, a print to done', (
    tester,
  ) async {
    final store = await _store();
    final l = await store.addList('3D printing', kind: ListKind.project);
    expect(showsPrinting(store, l.id), isTrue);
    await tester.runAsync(() => savePrint(store, l.id, _data()));
    tester.view.physicalSize = const Size(1080, 7000);
    tester.view.devicePixelRatio = 2.75;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(_app(store, PrintPanel(listId: l.id)));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('print-tile-dragon')), findsOneWidget);
    expect(find.byKey(const ValueKey('print-tile-hook')), findsOneWidget);
    expect(find.textContaining('1 printing · 2 queued'), findsOneWidget);
    await _shot(tester, 'print-page');
    expect(find.byKey(const ValueKey('print-link')), findsOneWidget);
    // Silk gold is low (90 g).
    expect(find.byKey(const ValueKey('print-low-silk')), findsOneWidget);
    expect(find.byKey(const ValueKey('print-type-PLA Silk')), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('print-type-PLA Silk')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('print-spool-tile-white')), findsNothing);
    await tester.tap(find.byKey(const ValueKey('print-type-all')));
    await tester.pumpAndSettle();
    // A spool: −100 g.
    await tester.tap(find.byKey(const ValueKey('print-spool-tile-white')));
    await tester.pumpAndSettle();
    await tester.runAsync(() async {
      await tester.tap(find.byKey(const ValueKey('spool--100')));
      await Future<void>.delayed(const Duration(milliseconds: 20));
    });
    await tester.pumpAndSettle();
    expect(printOf(store, l.id).spool('white')!.grams, 680);
    await tester.tapAt(const Offset(10, 10));
    await tester.pumpAndSettle();
    // Add a spool: Blue PETG.
    await tester.tap(find.byKey(const ValueKey('print-add-spool')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Blue'));
    await tester.pumpAndSettle();
    await tester.runAsync(() async {
      await tester.tap(find.text('PETG'));
      await Future<void>.delayed(const Duration(milliseconds: 20));
    });
    await tester.pumpAndSettle();
    final blue = printOf(store, l.id).spools.last;
    expect((blue.name, blue.type, blue.grams), ('Blue', 'PETG', 1000));
    // Open the dragon; Done takes 85 g off Black.
    await tester.tap(find.byKey(const ValueKey('print-tile-dragon')));
    await tester.pumpAndSettle();
    expect(find.text('🐉 DRAGON'), findsOneWidget);
    await tester.runAsync(() async {
      await tester.tap(find.byKey(const ValueKey('print-stage-4')));
      await Future<void>.delayed(const Duration(milliseconds: 20));
    });
    await tester.pumpAndSettle();
    final d = printOf(store, l.id);
    expect(d.print('dragon')!.done, isTrue);
    expect(d.spool('black')!.grams, 35);
    expect(find.text('✅ 85 g off Black'), findsOneWidget);
    expect(d.print('dragon')!.log.last.text, '✅ Done');
    // Back on the page, the planter now needs more Black than is left.
    await tester.pageBack();
    await tester.pumpAndSettle();
    expect(
      find.byKey(const ValueKey('print-short-planter-black')),
      findsOneWidget,
    );
    expect(find.text('Planter needs 96 g Black'), findsOneWidget);
  });

  testWidgets('link a printer and see it live (fake printer)', (tester) async {
    final store = await _store();
    final l = await store.addList('3D printing', kind: ListKind.project);
    final fake = _FakePrinter();
    String? code;
    PrinterLink.connector = (s, p) async {
      code = await SealedKey(p.codePref).read(s);
      return code == null ? null : fake;
    };
    addTearDown(PrinterLink.closeAll);
    tester.view.physicalSize = const Size(1080, 7000);
    tester.view.devicePixelRatio = 2.75;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(_app(store, PrintPanel(listId: l.id)));
    await tester.tap(find.byKey(const ValueKey('print-link')));
    await tester.pumpAndSettle();
    // A public address is refused.
    await tester.enterText(
      find.byKey(const ValueKey('print-setup-host')),
      '8.8.8.8',
    );
    await tester.enterText(
      find.byKey(const ValueKey('print-setup-serial')),
      '01p00a123456789',
    );
    await tester.enterText(
      find.byKey(const ValueKey('print-setup-code')),
      'AbCd9z7x',
    );
    await tester.tap(find.byKey(const ValueKey('print-setup-save')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('print-setup-error')), findsOneWidget);
    await tester.enterText(
      find.byKey(const ValueKey('print-setup-host')),
      '192.168.1.40',
    );
    await tester.runAsync(() async {
      await tester.tap(find.byKey(const ValueKey('print-setup-save')));
      await Future<void>.delayed(const Duration(milliseconds: 40));
    });
    await tester.pumpAndSettle();
    final p = printOf(store, l.id).printers.single;
    expect(
      (p.host, p.serial, p.model),
      ('192.168.1.40', '01P00A123456789', 'P1S'),
    );
    // Sealed, in its own pref, never in the page's JSON.
    expect(store.pref(p.codePref), 'sealed:AbCd9z7x');
    expect(store.pref('print.${l.id}') ?? '', contains('192.168.1.40'));
    expect(store.pref('print.${l.id}'), isNot(contains('AbCd9z7x')));
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 20)),
    );
    await tester.pump();
    expect(code, 'AbCd9z7x');
    expect(fake.send, isNotNull);
    fake.send!(_full());
    await tester.pump(const Duration(seconds: 1));
    expect(find.text('Printing · P1S'), findsOneWidget);
    expect(find.byKey(ValueKey('print-left-${p.id}')), findsOneWidget);
    expect(find.text('1 h 12 m'), findsOneWidget);
    expect(find.text('layer 142/220 · 64% · 215° / 60°'), findsOneWidget);
    expect(find.byKey(ValueKey('print-ams-${p.id}')), findsOneWidget);
    await _shot(tester, 'print-live');
    // Printer mode shows the full dial and the maintenance cards.
    await tester.tap(find.byKey(const ValueKey('print-mode-printer')));
    await tester.pumpAndSettle();
    expect(find.text('Read only · on your Wi-Fi'), findsOneWidget);
    expect(
      find.byKey(const ValueKey('gaming-add-kit-maintenance')),
      findsOneWidget,
    );
    expect(find.byKey(const ValueKey('kit-mode')), findsNothing);
    // Leaving the page closes the connection.
    await tester.pumpWidget(const SizedBox());
    await tester.pump();
    expect(fake.closed, isTrue);
  });

  testWidgets('speed: 60 prints, 40 spools', (tester) async {
    final store = await _store();
    final l = await store.addList('3D printing', kind: ListKind.project);
    final d = PrintData(
      prints: [
        for (var i = 0; i < 60; i++)
          PrintJob(
            id: 'p$i',
            name: 'Print $i',
            stage: i % 5,
            grams: 40,
            spools: ['s${i % 40}'],
          ),
      ],
      spools: [
        for (var i = 0; i < 40; i++)
          Spool(
            id: 's$i',
            name: 'Color $i',
            color: 0xFF000000 | (i * 0x050403),
            grams: i * 25,
          ),
      ],
    );
    await tester.runAsync(() => savePrint(store, l.id, d));
    tester.view.physicalSize = const Size(1080, 9000);
    tester.view.devicePixelRatio = 2.75;
    addTearDown(tester.view.reset);
    final sw = Stopwatch()..start();
    await tester.pumpWidget(_app(store, PrintPanel(listId: l.id)));
    await tester.pumpAndSettle();
    sw.stop();
    // ignore: avoid_print
    print('print page with 60 prints, 40 spools: ${sw.elapsedMilliseconds} ms');
    expect(find.byKey(const ValueKey('print-tile-p59')), findsOneWidget);
    expect(sw.elapsedMilliseconds, lessThan(3000));
  });
}
