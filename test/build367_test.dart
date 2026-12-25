import 'package:calm_tasks/core/gaming.dart';
import 'package:calm_tasks/core/models.dart';
import 'package:calm_tasks/data/task_repository.dart';
import 'package:calm_tasks/data/task_store.dart';
import 'package:calm_tasks/ui/projects/device_hero.dart';
import 'package:calm_tasks/ui/projects/gaming_ui.dart';
import 'package:calm_tasks/ui/projects/gaming_widgets.dart';
import 'package:calm_tasks/ui/store_scope.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  testWidgets('device page: light rise-and-fade, intro waits for it', (
    tester,
  ) async {
    final store = TaskStore(MemoryTaskRepository());
    await tester.runAsync(() => store.load(seed: false));
    final l = await tester.runAsync(
      () => store.addList('Gaming', kind: ListKind.project),
    );
    // A photo is set, so the page doesn't look one up.
    DeviceHero.tried.add('deck');
    await tester.runAsync(
      () => saveGaming(
        store,
        l!.id,
        const GamingData(
          devices: [Device(id: 'deck', name: 'Steam Deck OLED')],
        ),
      ),
    );
    late BuildContext ctx;
    await tester.pumpWidget(
      StoreScope(
        store: store,
        child: MaterialApp(
          home: Builder(
            builder: (c) {
              ctx = c;
              return const Scaffold();
            },
          ),
        ),
      ),
    );
    final route = deviceRoute(l!.id, 'deck');
    expect(route, isA<PageRouteBuilder<void>>());
    expect(
      (route as PageRouteBuilder).transitionDuration,
      const Duration(milliseconds: 320),
    );
    final sw = Stopwatch()..start();
    openDevice(ctx, l.id, 'deck');
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    // Mid-transition the page is fading in.
    final fade = tester.widget<FadeTransition>(
      find
          .ancestor(
            of: find.byKey(const ValueKey('device-hero')),
            matching: find.byType(FadeTransition),
          )
          .first,
    );
    expect(fade.opacity.value, inExclusiveRange(0.0, 1.0));
    await tester.pump(const Duration(milliseconds: 400));
    sw.stop();
    expect(find.text('Steam Deck OLED'), findsWidgets);
    // ignore: avoid_print
    print('device page open: ${sw.elapsedMilliseconds} ms');
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
  });
}
