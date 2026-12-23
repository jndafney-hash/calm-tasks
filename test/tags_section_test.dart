import 'package:calm_tasks/core/models.dart';
import 'package:calm_tasks/core/tags.dart';
import 'package:calm_tasks/data/task_repository.dart';
import 'package:calm_tasks/data/task_store.dart';
import 'package:calm_tasks/ui/store_scope.dart';
import 'package:calm_tasks/ui/tags/tags_section.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  test('addTag / removeTag', () {
    expect(addTag('', 'gym'), '#gym');
    expect(addTag('Buy shoes', 'gym'), 'Buy shoes\n#gym');
    expect(addTag('Buy shoes\n#gym', 'Errand'), 'Buy shoes\n#gym #errand');
    expect(addTag('Lift #gym', 'gym'), 'Lift #gym');
    expect(removeTag('Buy shoes\n#gym #errand', 'gym'), 'Buy shoes\n#errand');
    expect(removeTag('Go to #Gym today', 'gym'), 'Go to today');
    expect(removeTag('#gymnastics #gym', 'gym'), '#gymnastics');
    expect(removeTag('Buy shoes\n#gym', 'gym'), 'Buy shoes');
  });
  _widgets();
}

Future<void> _pump(WidgetTester tester, TaskStore store, Widget child) =>
    tester.pumpWidget(
      StoreScope(
        store: store,
        child: MaterialApp(
          home: Scaffold(body: SizedBox(width: 360, child: child)),
        ),
      ),
    );

void _widgets() {
  testWidgets('Tags section: most used, ⋯ with search, tap to add', (
    tester,
  ) async {
    final store = TaskStore(MemoryTaskRepository());
    await store.load(seed: false);
    for (final (t, n) in [
      ('gym', 5),
      ('work', 4),
      ('home', 3),
      ('errands', 2),
      ('garden', 1),
      ('kids', 1),
      ('money', 1),
      ('travel', 1),
      ('health', 1),
      ('cooking', 1),
      ('music', 1),
      ('pets', 1),
      ('school', 1),
      ('yoga', 1),
      ('zzbooks', 1),
    ]) {
      for (var i = 0; i < n; i++) {
        await store.addTask(title: 'x #$t');
      }
    }
    final note = TextEditingController(text: 'Bring water');
    final title = TextEditingController(text: 'Run #health');
    await _pump(tester, store, TagsSection(controller: note, others: [title]));
    // This entry's tag first, then the most used; the rest behind ⋯.
    expect(find.text('#health'), findsOneWidget);
    expect(find.text('#gym'), findsOneWidget);
    expect(find.text('#zzbooks'), findsNothing);
    expect(find.byTooltip('All tags'), findsOneWidget);

    await tester.tap(find.text('#gym'));
    await tester.pump();
    expect(note.text, 'Bring water\n#gym');
    await tester.tap(find.text('#health'));
    await tester.pump();
    expect(title.text, 'Run');

    await tester.tap(find.byTooltip('All tags'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'zzboo');
    await tester.pumpAndSettle();
    expect(find.text('#zzbooks'), findsOneWidget);
    expect(find.text('#gym'), findsOneWidget); // still the section behind
    await tester.tap(find.text('#zzbooks').last);
    await tester.pumpAndSettle();
    expect(tagsIn(note.text), ['gym', 'zzbooks']);
    await tester.enterText(find.byType(TextField), 'Camping');
    await tester.pumpAndSettle();
    await tester.tap(find.text('New tag #camping'));
    await tester.pumpAndSettle();
    expect(tagsIn(note.text), contains('camping'));
  });

  test('projects keep tags; they count and show on the tag page', () async {
    final store = TaskStore(MemoryTaskRepository());
    await store.load(seed: false);
    final p = await store.addList('Garden', kind: ListKind.project);
    await store.setListTags(p.id, 'outside #Garden  #fun');
    expect(store.listTags(p.id), '#garden #fun');
    expect(store.tagged('fun').lists.single.name, 'Garden');
    expect(store.tags.map((e) => e.$1), contains('fun'));
  });
}
