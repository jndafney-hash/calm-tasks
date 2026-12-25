import 'package:calm_tasks/core/clay.dart';
import 'package:calm_tasks/core/models.dart';
import 'package:calm_tasks/data/task_repository.dart';
import 'package:calm_tasks/data/task_store.dart';
import 'package:calm_tasks/ui/projects/clay_ui.dart';
import 'package:calm_tasks/ui/projects/page_theme_ui.dart';
import 'package:calm_tasks/ui/store_scope.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  test('clay data round-trips and the bake timer pauses and adds time', () {
    final now = DateTime(2026, 12, 24, 9);
    final t = BakeTimer(
      label: 'Frog',
      total: const Duration(minutes: 30),
      endsAt: now.add(const Duration(minutes: 30)),
    );
    final later = now.add(const Duration(minutes: 10));
    final p = t.pause(later);
    expect(p.running, isFalse);
    expect(p.remaining(later), const Duration(minutes: 20));
    expect(
      p.plus(const Duration(minutes: 5), later).remaining(later),
      const Duration(minutes: 25),
    );
    final r = p.resume(later);
    expect(r.remaining(later), const Duration(minutes: 20));
    final d = ClayData(
      pieces: const [ClayPiece(id: 'a', name: 'Mug', stage: 2, pottery: true)],
      stash: const [ClayColor('Mint', 0xFF7CC4B8, low: true)],
      recipes: const [ColorRecipe('2 Mustard + 1 Mint', 'Sage')],
      molds: const ['Hearts'],
      skills: const {'Centering': 5},
      classes: [ClayClass('Wheel II', now)],
      glazes: const [ClayColor('Blue', 0xFF8FA9C9, note: 'pools')],
      bake: r,
    );
    final back = ClayData.fromJson(d.toJson());
    expect(back.pieces.single.stageLabel, 'Bisque');
    expect(back.stash.single.low, isTrue);
    expect(back.recipes.single.result, 'Sage');
    expect(back.skills['Centering'], 5);
    expect(back.glazes.single.note, 'pools');
    expect(back.bake!.running, isTrue);
    expect(skillLabel(0), 'Not yet');
    expect(bakeTimeFor(2), const Duration(minutes: 30));
  });

  testWidgets('Clay panel: switch modes, add a piece, move it along', (
    tester,
  ) async {
    final store = TaskStore(
      MemoryTaskRepository(),
      clock: () => DateTime(2026, 12, 24, 9),
    );
    await store.load();
    final l = await store.addList('Clay', kind: ListKind.project);
    expect(showsClay(store, l.id), isTrue);
    tester.view.physicalSize = const Size(1080, 4000);
    tester.view.devicePixelRatio = 2.75;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      StoreScope(
        store: store,
        child: MaterialApp(
          home: Scaffold(
            body: SingleChildScrollView(child: ClayPanel(listId: l.id)),
          ),
        ),
      ),
    );
    expect(find.byKey(const ValueKey('clay-card-bake')), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('clay-add-piece')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const ValueKey('clay-ask')), 'Frog');
    await tester.tap(find.byKey(const ValueKey('clay-ask-ok')));
    await tester.pumpAndSettle();
    // Build 355: what kind of piece it is.
    await tester.tap(find.byKey(const ValueKey('clay-kind-other')));
    await tester.pumpAndSettle();
    final id = clayOf(store, l.id).pieces.single.id;
    await tester.tap(find.byKey(ValueKey('clay-next-$id')));
    await tester.pumpAndSettle();
    expect(clayOf(store, l.id).pieces.single.stageLabel, 'Shaped');
    // Pottery: the wheel theme and its own cards.
    await tester.tap(find.text('🏺 Pottery'));
    await tester.pumpAndSettle();
    expect(potteryMode(store, l.id), isTrue);
    expect(find.byKey(const ValueKey('clay-card-skills')), findsOneWidget);
    expect(find.byKey(const ValueKey('clay-card-bake')), findsNothing);
    await tester.tap(find.byKey(const ValueKey('clay-skill-Centering')));
    await tester.pumpAndSettle();
    expect(clayOf(store, l.id).skills['Centering'], 1);
  });
}
