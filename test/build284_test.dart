import 'dart:io';
import 'dart:convert';

import 'package:calm_tasks/core/gaming.dart';
import 'package:calm_tasks/core/models.dart';
import 'package:calm_tasks/data/task_repository.dart';
import 'package:calm_tasks/data/task_store.dart';
import 'package:calm_tasks/ui/projects/gaming_ui.dart';
import 'package:calm_tasks/ui/projects/gaming_widgets.dart';
import 'package:calm_tasks/ui/store_scope.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('My devices tiles show the device page photo', (tester) async {
    final dir = Directory.systemTemp.createTempSync('devicon');
    addTearDown(() => dir.deleteSync(recursive: true));
    final photo = File('${dir.path}/go.png')
      ..writeAsBytesSync(base64Decode(_png));
    final store = TaskStore(
      MemoryTaskRepository(),
      clock: () => DateTime(2026, 12, 24, 9),
    );
    await tester.runAsync(() => store.load(seed: false));
    final l = await tester.runAsync(
      () => store.addList('Gaming', kind: ListKind.project),
    );
    await tester.runAsync(
      () => saveGaming(
        store,
        l!.id,
        GamingData(
          devices: [
            Device(
              id: 'go',
              name: 'Legion Go',
              maker: 'Lenovo',
              photo: photo.path,
            ),
            const Device(id: 'pc', name: 'Desk PC'),
          ],
          games: const [
            Game(
              id: 'er',
              title: 'Elden Ring',
              emulated: false,
              status: GameStatus.playing,
            ),
          ],
        ),
      ),
    );
    await tester.pumpWidget(
      StoreScope(
        store: store,
        child: MaterialApp(
          home: Scaffold(
            body: Builder(
              builder: (context) =>
                  CustomScrollView(slivers: gamingSlivers(context, l!.id)),
            ),
          ),
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 600));
    expect(find.byKey(const ValueKey('device-icon-photo-go')), findsOneWidget);
    // No photo yet: the drawing stays.
    expect(find.byKey(const ValueKey('device-icon-photo-pc')), findsNothing);
    // Playing now leads, as cards, with an Add card at the end.
    await tester.runAsync(() => setModernMode(store, l!.id, true));
    await tester.pump(const Duration(milliseconds: 600));
    expect(find.byKey(const ValueKey('playing-er')), findsOneWidget);
    expect(find.byKey(const ValueKey('playing-add-card')), findsOneWidget);
    expect(
      tester.getTopLeft(find.byKey(const ValueKey('playing-row'))).dy,
      lessThan(
        tester.getTopLeft(find.byKey(const ValueKey('gaming-devices'))).dy,
      ),
    );
    expect(tester.takeException(), isNull);
  });
}

// 1×1 transparent PNG.
const _png =
    'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mNkYAAAAAYAAjCB0C8AAAAASUVORK5CYII=';
