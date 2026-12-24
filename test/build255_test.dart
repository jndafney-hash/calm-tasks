import 'package:calm_tasks/core/models.dart';
import 'package:calm_tasks/core/palette.dart';
import 'package:calm_tasks/data/task_repository.dart';
import 'package:calm_tasks/data/task_store.dart';
import 'package:calm_tasks/ui/lists/edit_list_sheet.dart';
import 'package:calm_tasks/ui/store_scope.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

double _light(int c) =>
    (((c >> 16) & 0xFF) + ((c >> 8) & 0xFF) + (c & 0xFF)) / 3;

void main() {
  test('shades of an area color: light to dark, the color in the middle', () {
    const orange = 0xFFE07A2E;
    final s = shadesOf(orange);
    expect(s.length, 8);
    expect(s[3], orange);
    for (var i = 1; i < s.length; i++) {
      expect(_light(s[i]) < _light(s[i - 1]), isTrue, reason: '$i');
    }
    // A project keeps its shade when the area changes color.
    final blue = shadesOf(0xFF3F7FD0);
    expect(nearestShade(s, s[1]), 1);
    expect(blue[nearestShade(s, s[6])], blue[6]);
    expect(areaPicks.length, greaterThanOrEqualTo(12));
  });

  testWidgets('an area changes color: its projects follow, same shade', (
    tester,
  ) async {
    final store = TaskStore(MemoryTaskRepository());
    await store.load();
    const orange = 0xFFE07A2E, blue = 0xFF3F7FD0;
    final kitchen = await store.addList(
      'Kitchen',
      color: orange,
      kind: ListKind.folder,
    );
    final coffee = await store.addList(
      'Coffee Station',
      color: shadesOf(orange)[1],
      parentId: kitchen.id,
      kind: ListKind.project,
    );
    tester.view.physicalSize = const Size(1080, 2340);
    tester.view.devicePixelRatio = 2.75;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      StoreScope(
        store: store,
        child: MaterialApp(
          home: Scaffold(
            body: Builder(
              builder: (c) => TextButton(
                onPressed: () =>
                    showEditList(c, list: store.index.list(coffee.id)),
                child: const Text('go'),
              ),
            ),
          ),
        ),
      ),
    );
    // A project in an area picks from the area's shades.
    await tester.tap(find.text('go'));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('shade-row')), findsOneWidget);
    await tester.tapAt(const Offset(10, 10));
    await tester.pumpAndSettle();
    // The area turns blue; Coffee Station becomes the same shade of blue.
    await followAreaColor(store, kitchen.id, from: orange, to: blue);
    expect(store.index.list(coffee.id)!.color, shadesOf(blue)[1]);
  });
}
