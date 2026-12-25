import 'dart:convert';

import 'package:calm_tasks/core/clay.dart' show FoundLink;
import 'package:calm_tasks/core/gaming.dart';
import 'package:calm_tasks/core/models.dart';
import 'package:calm_tasks/core/print3d.dart';
import 'package:calm_tasks/data/task_repository.dart';
import 'package:calm_tasks/data/task_store.dart';
import 'package:calm_tasks/ui/projects/gaming_widgets.dart';
import 'package:calm_tasks/ui/projects/print_ui.dart';
import 'package:calm_tasks/ui/store_scope.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  testWidgets('send a model or a link to the PC', (tester) async {
    final store = TaskStore(
      MemoryTaskRepository(),
      clock: () => DateTime(2026, 12, 25, 12),
    );
    await tester.runAsync(() => store.load(seed: false));
    final prints = await tester.runAsync(
      () => store.addList('3D printing', kind: ListKind.project),
    );
    await tester.runAsync(
      () => savePrint(
        store,
        prints!.id,
        const PrintData(
          prints: [
            PrintJob(
              id: 'dragon',
              name: 'Dragon',
              stage: 2,
              file: '/data/print_models/1735_Dragon v2.3mf',
            ),
            PrintJob(
              id: 'hook',
              name: 'Hook',
              link: FoundLink(
                'hook',
                'https://makerworld.com/en/models/1-hook',
              ),
            ),
          ],
        ),
      ),
    );
    final sent = <(String, String, int)>[];
    var answer = 200;
    PcSend.read = (p) async => 'PK\u0003\u0004model'.codeUnits;
    PcSend.post = (link, path, body, {contentType = ''}) async {
      sent.add((link.host, path, body.length));
      return (answer, answer == 200 ? {'ok': true} : null);
    };
    tester.view.physicalSize = const Size(1080, 6000);
    tester.view.devicePixelRatio = 2.75;
    addTearDown(tester.view.reset);
    Future<void> open(String id) async {
      await tester.pumpWidget(
        StoreScope(
          store: store,
          child: MaterialApp(
            home: PrintPage(listId: prints!.id, printId: id),
          ),
        ),
      );
      await tester.pump();
    }

    // No PC paired yet.
    await open('dragon');
    await tester.tap(find.byKey(const ValueKey('print-send-pc')));
    await tester.pump();
    expect(
      find.textContaining('Pair Calm Companion on your PC'),
      findsOneWidget,
    );
    expect(sent, isEmpty);
    // Pair a PC on the Gaming page.
    final gaming = await tester.runAsync(
      () => store.addList('Gaming', kind: ListKind.project),
    );
    await tester.runAsync(
      () => saveGaming(
        store,
        gaming!.id,
        const GamingData(
          devices: [
            Device(
              id: 'pc',
              name: 'Desk PC',
              companion: CompanionLink('192.168.1.20', 47823, 'tok'),
            ),
          ],
        ),
      ),
    );
    expect(pairedPcs(store).single.name, 'Desk PC');
    await open('dragon');
    await tester.runAsync(() async {
      await tester.tap(find.byKey(const ValueKey('print-send-pc')));
      await Future<void>.delayed(const Duration(milliseconds: 30));
    });
    await tester.pump();
    expect(sent.single.$1, '192.168.1.20');
    expect(sent.single.$2, '/v1/print/model?name=Dragon+v2.3mf');
    expect(
      find.textContaining('Open in Bambu Studio on Desk PC'),
      findsOneWidget,
    );
    expect(
      printOf(store, prints!.id).print('dragon')!.log.last.text,
      '🖥️ Sent to Desk PC',
    );
    // A link opens in the PC's browser.
    await open('hook');
    expect(find.text('🖥️ Open on PC'), findsOneWidget);
    await tester.runAsync(() async {
      await tester.tap(find.byKey(const ValueKey('print-send-pc')));
      await Future<void>.delayed(const Duration(milliseconds: 30));
    });
    await tester.pump();
    expect(sent.last.$2, '/v1/print/link');
    expect(
      sent.last.$3,
      utf8
          .encode(
            jsonEncode({'url': 'https://makerworld.com/en/models/1-hook'}),
          )
          .length,
    );
    // An older cc says 404.
    answer = 404;
    await tester.runAsync(() async {
      await tester.tap(find.byKey(const ValueKey('print-send-pc')));
      await Future<void>.delayed(const Duration(milliseconds: 30));
    });
    await tester.pump();
    expect(find.textContaining('build 16 or later'), findsOneWidget);
  });
}
