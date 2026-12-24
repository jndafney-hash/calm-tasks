import 'package:calm_tasks/app.dart';
import 'package:calm_tasks/data/api_limits.dart';
import 'package:calm_tasks/data/task_repository.dart';
import 'package:calm_tasks/data/task_store.dart';
import 'package:calm_tasks/platform/app_updater.dart';
import 'package:calm_tasks/platform/home_widget_bridge.dart';
import 'package:calm_tasks/platform/price_search.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  testWidgets('running low: one notification, a banner on Today', (
    tester,
  ) async {
    final store = TaskStore(
      MemoryTaskRepository(),
      clock: () => DateTime(2026, 12, 24, 9),
    );
    await store.load();
    final notes = <String>[];
    final ps =
        PriceSearch(
            store,
            get: (u) async => u.path == '/account.json'
                ? {'plan_searches_left': 12, 'searches_per_month': 250}
                : {
                    'shopping_results': [
                      {
                        'title': 'Clay',
                        'source': 'Michaels',
                        'extracted_price': 3,
                      },
                    ],
                  },
          )
          ..notify = (t, b) async {
            notes.add('$t | $b');
            return true;
          };
    await ps.setKey('abc');
    await ps.search('clay');
    final q = ApiLimits.all(store).single;
    expect(q.exact, isTrue);
    expect(q.left, 12);
    expect(q.low, isTrue);
    expect(notes, hasLength(1));
    expect(notes.single, startsWith('Running low: SerpApi price searches'));
    expect(notes.single, contains('12 of 250 left this month'));
    // Only once a month.
    await ps.search('glaze');
    expect(notes, hasLength(1));

    tester.view.physicalSize = const Size(1080, 2340);
    tester.view.devicePixelRatio = 2.75;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      CalmTasksApp(
        store: store,
        widgets: HomeWidgetBridge(),
        updater: AppUpdater(),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('api-low-serpApi')), findsOneWidget);
    expect(find.text('Running low'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('api-low-x-serpApi')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('api-low-serpApi')), findsNothing);
    await tester.pump(const Duration(seconds: 2));
  });

  test('plenty left: no warning', () async {
    final store = TaskStore(
      MemoryTaskRepository(),
      clock: () => DateTime(2026, 12, 24, 9),
    );
    await store.load();
    await store.setPref('serp_key', 'abc');
    await ApiLimits.saveExact(store, 'serpApi', left: 200, total: 250);
    var n = 0;
    await ApiLimits.check(
      store,
      notify: (_, _) async {
        n++;
        return true;
      },
    );
    expect(n, 0);
    expect(ApiLimits.shown(store), isEmpty);
  });
}
