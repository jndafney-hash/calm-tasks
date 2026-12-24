import 'package:calm_tasks/core/gaming.dart';
import 'package:calm_tasks/core/models.dart';
import 'package:calm_tasks/data/task_repository.dart';
import 'package:calm_tasks/data/task_store.dart';
import 'package:calm_tasks/ui/projects/gaming_look.dart';
import 'package:calm_tasks/ui/projects/gaming_ui.dart';
import 'package:calm_tasks/ui/projects/gaming_widgets.dart';
import 'package:calm_tasks/ui/store_scope.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('pinned top, retro/modern looks with their own picks', (
    tester,
  ) async {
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
        const GamingData(
          devices: [Device(id: 'go', name: 'Legion Go', maker: 'Lenovo')],
        ),
      ),
    );
    await tester.pumpWidget(
      StoreScope(
        store: store,
        child: MaterialApp(
          home: Scaffold(
            body: Builder(
              builder: (context) => ListenableBuilder(
                listenable: store,
                builder: (context, _) => CustomScrollView(
                  slivers: [
                    ...gamingSlivers(context, l!.id),
                    const SliverToBoxAdapter(child: SizedBox(height: 2000)),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 600));
    expect(find.byKey(const ValueKey('gaming-devices')), findsOneWidget);
    // Retro by default (Emulation): the retro scheme.
    var look = tester.widget<GamingLook>(find.byType(GamingLook).first);
    expect(look.retro, isTrue);
    expect(look.hud.id, 'plum'); // build 286 default
    // Scrolled: the top stays pinned and turns compact.
    await tester.drag(find.byType(CustomScrollView), const Offset(0, -600));
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.byKey(const ValueKey('mini-device-go')), findsOneWidget);
    expect(find.byKey(const ValueKey('gaming-mode')), findsOneWidget);
    await tester.drag(find.byType(CustomScrollView), const Offset(0, 900));
    await tester.pump(const Duration(milliseconds: 400));
    // Pick retro colors + pattern in Gaming looks.
    await tester.tap(find.byKey(const ValueKey('gaming-hud-pick')));
    await tester.pumpAndSettle(const Duration(milliseconds: 100));
    expect(find.byKey(const ValueKey('gaming-looks')), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('look-pal-pocket')));
    await tester.pump();
    await tester.scrollUntilVisible(
      find.byKey(const ValueKey('look-pat-dither')),
      200,
      scrollable: find.byType(Scrollable).last,
    );
    await tester.tap(find.byKey(const ValueKey('look-pat-dither')));
    await tester.pump();
    expect(paletteOf(store, retro: true).id, 'pocket');
    expect(patternOf(store, retro: true), LookPattern.dither);
    // Modern keeps its own picks.
    expect(paletteOf(store, retro: false).id, 'indigo');
    await tester.dragUntilVisible(
      find.byKey(const ValueKey('looks-mode')),
      find.byType(Scrollable).last,
      const Offset(0, 300),
    );
    await tester.drag(find.byType(Scrollable).last, const Offset(0, 2000));
    await tester.pump();
    await tester.tap(find.text('🎮 Modern'));
    await tester.pump(const Duration(milliseconds: 400));
    await tester.scrollUntilVisible(
      find.byKey(const ValueKey('look-pal-ember')),
      200,
      scrollable: find.byType(Scrollable).last,
    );
    await tester.tap(find.byKey(const ValueKey('look-pal-ember')));
    await tester.pump();
    expect(paletteOf(store, retro: false).id, 'ember');
    expect(paletteOf(store, retro: true).id, 'pocket');
    // Switching the page to Modern uses the HUD scheme.
    await tester.runAsync(() => setModernMode(store, l!.id, true));
    await tester.pageBack();
    await tester.pump(const Duration(milliseconds: 600));
    look = tester.widget<GamingLook>(find.byType(GamingLook).first);
    expect(look.retro, isFalse);
    expect(look.hud.id, 'ember');
    expect(look.pattern, LookPattern.grid);
  });
}
