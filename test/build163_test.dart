import 'package:calm_tasks/app.dart';
import 'package:calm_tasks/core/parcels.dart';
import 'package:calm_tasks/data/task_repository.dart';
import 'package:calm_tasks/data/task_store.dart';
import 'package:calm_tasks/platform/app_updater.dart';
import 'package:calm_tasks/platform/home_widget_bridge.dart';
import 'package:calm_tasks/platform/parcel_tracker.dart';
import 'package:calm_tasks/ui/tools/packages_screen.dart';
import 'package:calm_tasks/ui/tools/shopping_screen.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

var _now = DateTime(2026, 12, 23, 9);

Future<TaskStore> _store() async {
  _now = DateTime(2026, 12, 23, 9);
  final store = TaskStore(MemoryTaskRepository(), clock: () => _now);
  await store.load(seed: false);
  return store;
}

Future<NavigatorState> _app(WidgetTester tester, TaskStore store) async {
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
  return Navigator.of(tester.element(find.byType(Scaffold).first));
}

Parcel _p(String id, {String shop = '', String who = '', int day = 20}) =>
    Parcel(
      id: id,
      number: '1Z999AA1012345678$id',
      label: 'Item $id',
      carrier: Carrier.ups,
      added: DateTime(2026, 12, day),
      shop: shop,
      forWho: who,
    );

void main() {
  test('story fields survive saving; story keeps it after delivery', () {
    final p = _p('1', shop: 'Target', who: 'Mom').copyWith(
      notes: 'Her birthday, wrap it',
      photos: ['/x/a.png'],
      manualAt: DateTime(2026, 12, 22),
      events: [
        ParcelEvent(DateTime(2026, 12, 22), 'Seller is late', null, mine: true),
      ],
    );
    final back = parseParcels(encodeParcels([p])).single;
    expect(back.shop, 'Target');
    expect(back.forWho, 'Mom');
    expect(back.notes, 'Her birthday, wrap it');
    expect(back.photos, ['/x/a.png']);
    expect(back.manualAt, DateTime(2026, 12, 22));
    expect(back.events.single.mine, isTrue);
    expect(back.hasStory, isTrue);
    expect(_p('2').hasStory, isFalse);
  });

  test('grouping by store and by who it is for', () {
    final list = [
      _p('1', shop: 'Target', who: 'Mom'),
      _p('2', shop: 'Amazon', who: 'Me'),
      _p('3', who: 'Charles'),
    ];
    final byShop = groupParcels(list, ParcelSort.shop);
    expect(byShop.map((g) => g.$1), ['Amazon', 'Target', 'No store']);
    final byWho = groupParcels(list, ParcelSort.who);
    expect(byWho.map((g) => g.$1), ['For Me', 'For Charles', 'For Mom']);
  });

  test('a status you set stays until the carrier posts newer news', () {
    final before = _p('1').copyWith(
      stage: ParcelStage.delivered,
      manualAt: DateTime(2026, 12, 22, 12),
      events: [
        ParcelEvent(
          DateTime(2026, 12, 22, 12),
          'Marked delivered',
          null,
          mine: true,
        ),
      ],
    );
    final older = before.copyWith(
      stage: ParcelStage.inTransit,
      events: [ParcelEvent(DateTime(2026, 12, 21), 'Departed', 'Austin, TX')],
    );
    final kept = keepMine(before, older);
    expect(kept.stage, ParcelStage.delivered);
    expect(kept.events.length, 2);
    final newer = before.copyWith(
      stage: ParcelStage.outForDelivery,
      events: [
        ParcelEvent(DateTime(2026, 12, 23, 8), 'Out for delivery', null),
      ],
    );
    expect(keepMine(before, newer).stage, ParcelStage.outForDelivery);
  });

  test('progress moves along with the stage and the arrival day', () {
    final now = DateTime(2026, 12, 23);
    expect(parcelProgress(_p('1'), now), lessThan(0.1));
    final going = _p('1')
        .copyWith(stage: ParcelStage.inTransit, eta: DateTime(2026, 12, 26));
    final f = parcelProgress(going, now);
    expect(f, greaterThan(0.3));
    expect(f, lessThan(0.78));
    expect(
      parcelProgress(_p('1').copyWith(stage: ParcelStage.delivered), now),
      1,
    );
  });

  testWidgets('Shopping has List | Packages tabs; Packages opens on its tab', (
    tester,
  ) async {
    final store = await _store();
    final t = ParcelTracker.of(store);
    await t.add('1Z999AA10123456784', 'Lamp', shop: 'Target', forWho: 'Mom');
    final nav = await _app(tester, store);
    nav.push(ShoppingScreen.route());
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('shop-tab')), findsOneWidget);
    expect(find.text('Packages · 1'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('shop-tab-packages')));
    await tester.pumpAndSettle();
    expect(find.text('Lamp'), findsOneWidget);
    expect(find.text('For Mom · from Target'), findsOneWidget);
    // Sort by who it's for: a heading per person.
    await tester.ensureVisible(find.byKey(const ValueKey('parcel-sort-who')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('parcel-sort-who')));
    await tester.pumpAndSettle();
    expect(find.text('For Mom'), findsOneWidget);
    nav.pop();
    await tester.pumpAndSettle();
    nav.push(PackagesScreen.route());
    await tester.pumpAndSettle();
    expect(find.text('Lamp'), findsOneWidget);
  });

  testWidgets('package page: for, from, notes, status, own update', (
    tester,
  ) async {
    final store = await _store();
    final t = ParcelTracker.of(store);
    final p = (await t.add('1Z999AA10123456784', 'Lamp'))!;
    final nav = await _app(tester, store);
    nav.push(PackagesScreen.route());
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(ValueKey('parcel-card-${p.id}')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('parcel-add-photo')), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('parcel-for-Me')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('parcel-for-new')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const ValueKey('parcel-ask')), 'Charles');
    await tester.tap(find.byKey(const ValueKey('parcel-ask-save')));
    await tester.pumpAndSettle();
    expect(t.parcels.single.forWho, 'Charles');
    Future<void> see(String k) => tester.scrollUntilVisible(
      find.byKey(ValueKey(k)),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    await see('parcel-shop-Target');
    await tester.tap(find.byKey(const ValueKey('parcel-shop-Target')));
    await see('parcel-notes');
    await tester.enterText(
      find.byKey(const ValueKey('parcel-notes')),
      'For the den',
    );
    await tester.pumpAndSettle();
    final stage = find.byKey(const ValueKey('parcel-stage-outForDelivery'));
    await see('parcel-stage-outForDelivery');
    await tester.tap(stage);
    await tester.pumpAndSettle();
    final upd = find.byKey(const ValueKey('parcel-update'));
    await see('parcel-update');
    await tester.enterText(upd, 'Driver called');
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pumpAndSettle();
    final x = t.parcels.single;
    expect(x.shop, 'Target');
    expect(x.notes, 'For the den');
    expect(x.stage, ParcelStage.outForDelivery);
    expect(x.manualAt, isNotNull);
    expect(x.events.map((e) => e.text), contains('Driver called'));
    expect(find.text('Driver called'), findsOneWidget);
    expect(t.people.take(2), ['Me', 'Charles']);
  });
}
