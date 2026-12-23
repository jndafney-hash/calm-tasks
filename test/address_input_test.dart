import 'package:calm_tasks/core/saved_places.dart';
import 'package:calm_tasks/core/task_fields.dart';
import 'package:calm_tasks/data/task_repository.dart';
import 'package:calm_tasks/data/task_store.dart';
import 'package:calm_tasks/ui/places/saved_places.dart';
import 'package:calm_tasks/ui/store_scope.dart';
import 'package:calm_tasks/ui/task/task_fields_card.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  testWidgets('an Address detail offers saved places', (tester) async {
    final store = TaskStore(MemoryTaskRepository());
    await store.load(seed: false);
    await savePlace(
      store,
      const SavedPlace(id: 'gym', name: 'Gym', address: '5 Elm St'),
    );
    (String, String)? got;
    await tester.pumpWidget(
      StoreScope(
        store: store,
        child: MaterialApp(
          home: Builder(
            builder: (context) => TextButton(
              onPressed: () async =>
                  got = await editFieldDialog(context, kind: FieldKind.address),
              child: const Text('go'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('go'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Gym'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();
    expect(got, ('', '5 Elm St'));
  });
}
