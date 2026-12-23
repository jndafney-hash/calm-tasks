import 'dart:io';

import 'package:calm_tasks/app.dart';
import 'package:calm_tasks/core/money.dart';
import 'package:calm_tasks/data/money_store.dart';
import 'package:calm_tasks/data/task_repository.dart';
import 'package:calm_tasks/data/task_store.dart';
import 'package:calm_tasks/platform/app_updater.dart';
import 'package:calm_tasks/platform/home_widget_bridge.dart';
import 'package:calm_tasks/ui/money/money_screen.dart';
import 'package:calm_tasks/ui/tools/tools_bar.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

Future<TaskStore> _store() async {
  final store = TaskStore(
    MemoryTaskRepository(),
    clock: () => DateTime(2026, 12, 23, 9),
  );
  await store.load(seed: false);
  return store;
}

Txn _t(
  String id,
  DateTime d,
  String name,
  double a, [
  MoneyCat c = MoneyCat.other,
]) => Txn(id: id, date: d, name: name, amount: a, cat: c);

void main() {
  test('Plaid categories map to yours', () {
    expect(
      catFromPlaid('FOOD_AND_DRINK', 'FOOD_AND_DRINK_GROCERIES'),
      MoneyCat.groceries,
    );
    expect(
      catFromPlaid('FOOD_AND_DRINK', 'FOOD_AND_DRINK_COFFEE'),
      MoneyCat.dining,
    );
    expect(catFromPlaid('INCOME', 'INCOME_WAGES'), MoneyCat.income);
    expect(
      catFromPlaid('RENT_AND_UTILITIES', 'RENT_AND_UTILITIES_RENT'),
      MoneyCat.housing,
    );
    expect(catFromPlaid('TRANSFER_OUT', null), MoneyCat.transfer);
    expect(guessCat('Starbucks'), MoneyCat.dining);
    expect(guessCat('Mom', incoming: true), MoneyCat.income);
    expect(merchantKey('SQ *COFFEE #1234'), merchantKey('SQ *COFFEE #99'));
  });

  test('Plaid sign flips; a sync keeps your edits, category and note', () {
    final t = Txn.fromPlaid({
      'id': 'a',
      'amount': 12.5,
      'date': '2026-12-20',
      'name': 'Coffee Co',
      'cat': 'FOOD_AND_DRINK',
      'sub': 'FOOD_AND_DRINK_COFFEE',
    }, const {})!;
    expect(t.amount, -12.5);
    expect(t.spent, 12.5);
    final mine = t.copyWith(myCat: MoneyCat.fun, note: 'with Sam');
    final edited = _t(
      'b',
      DateTime(2026, 12, 1),
      'Rent',
      -900,
    ).copyWith(name: 'Rent (Dec)', edited: true);
    final out = mergeSync(
      [mine, edited],
      added: [
        Txn.fromPlaid({
          'id': 'c',
          'amount': -2000,
          'date': '2026-12-15',
          'name': 'Payroll',
          'cat': 'INCOME',
        }, const {})!,
      ],
      modified: [
        t.copyWith(pending: false, name: 'Coffee Company'),
        _t('b', DateTime(2026, 12, 1), 'RENT', -900),
      ],
      removed: const [],
    );
    final byId = {for (final x in out) x.id: x};
    expect(byId['a']!.category, MoneyCat.fun);
    expect(byId['a']!.note, 'with Sam');
    expect(byId['b']!.name, 'Rent (Dec)');
    expect(byId['c']!.earned, 2000);
    expect(
      mergeSync(
        out,
        added: const [],
        modified: const [],
        removed: ['c'],
      ).length,
      2,
    );
    // Round trip.
    expect(
      parseLedger(encodeLedger(out)).map((x) => x.toJson()).toList(),
      out.map((x) => x.toJson()).toList(),
    );
  });

  test('health: savings, cushion, card use, recurring bills', () {
    final now = DateTime(2026, 12, 23);
    final l = <Txn>[
      for (var m = 9; m <= 11; m++) ...[
        _t('in$m', DateTime(2026, m, 1), 'Payroll', 4000, MoneyCat.income),
        _t('rent$m', DateTime(2026, m, 2), 'Rent', -2000, MoneyCat.housing),
        _t(
          'nf$m',
          DateTime(2026, m, 5),
          'Netflix',
          -15.49,
          MoneyCat.subscriptions,
        ),
        _t(
          'tr$m',
          DateTime(2026, m, 6),
          'To savings',
          -1000,
          MoneyCat.transfer,
        ),
      ],
    ];
    final h = healthOf(l, const [
      MoneyAccount(
        id: 'c',
        name: 'Checking',
        type: 'depository',
        current: 6000,
      ),
      MoneyAccount(
        id: 'v',
        name: 'Card',
        type: 'credit',
        current: 500,
        limit: 5000,
      ),
    ], now);
    expect(h.savings, closeTo((4000 - 2015.49) / 4000, 0.001));
    expect(h.cushionMonths, closeTo(6000 / 2015.49, 0.01));
    expect(h.utilization, closeTo(0.1, 0.001));
    expect(h.score, 100);
    expect(recurring(l, now).keys, containsAll(['Rent', 'Netflix']));
    expect(monthSums(l, 2026, 11).spent, closeTo(2015.49, 0.001));
  });

  test('MoneyStore: sync through your server, rules, sign in again', () async {
    final store = await _store();
    final calls = <String>[];
    var keyUsed = '';
    final m = MoneyStore(
      store,
      post: (url, key, body) async {
        calls.add(url.path);
        keyUsed = key;
        return switch (url.path) {
          '/sync' => {
            'items': [
              {
                'item_id': 'i1',
                'name': 'Chase',
                'cursor': 'c1',
                'added': [
                  {
                    'id': 't1',
                    'amount': 4.5,
                    'date': '2026-12-20',
                    'name': 'Blue Bottle',
                    'cat': 'FOOD_AND_DRINK',
                  },
                  {
                    'id': 't2',
                    'amount': 6,
                    'date': '2026-12-21',
                    'name': 'Blue Bottle',
                    'cat': 'FOOD_AND_DRINK',
                  },
                ],
                'modified': [],
                'removed': [],
              },
              {'item_id': 'i2', 'name': 'Amex', 'error': 'ITEM_LOGIN_REQUIRED'},
            ],
          },
          '/accounts' => {
            'accounts': [
              {
                'id': 'a1',
                'name': 'Card',
                'type': 'credit',
                'current': 300,
                'limit': 1000,
                'item_id': 'i1',
              },
            ],
            'liabilities': {
              'a1': {'apr': 24.9, 'minimum': 35, 'due': '2027-01-05'},
            },
          },
          _ => {'ok': true},
        };
      },
    );
    expect(m.connected, false);
    await m.sync();
    expect(calls, isEmpty);
    await m.setServer('calm-money.me.workers.dev/', 'k' * 43);
    expect(m.server, 'https://calm-money.me.workers.dev');
    await m.sync();
    expect(keyUsed, 'k' * 43);
    expect(m.ledger.length, 2);
    expect(m.error, 'Amex needs you to sign in again');
    expect(m.accounts.single.apr, 24.9);
    expect(m.accounts.single.item, 'i1');
    // Twice within 6 h: no new call.
    calls.clear();
    await m.sync();
    expect(calls, isEmpty);
    // "Always" re-files past and future ones from that merchant.
    await m.setCategory(m.ledger.first, MoneyCat.fun, always: true);
    expect(m.ledger.every((t) => t.category == MoneyCat.fun), true);
    expect(m.rules[merchantKey('Blue Bottle')], MoneyCat.fun);
    final added = await m.addManual(
      name: 'Blue Bottle',
      amount: -3,
      date: DateTime(2026, 12, 22),
    );
    expect(added.category, MoneyCat.fun);
    await m.removeBank('i1');
    expect(m.accounts, isEmpty);
    expect(m.ledger.length, 3);
    expect(MoneyStore.newKey().length, greaterThanOrEqualTo(43));
    expect(MoneyStore.newKey(vault: true).length, 44);
  });

  testWidgets('Money pill opens Health; add and change a ledger line', (
    tester,
  ) async {
    final store = await _store();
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
    await tester.scrollUntilVisible(
      find.text('Money'),
      120,
      scrollable: find.descendant(
        of: find.byType(ToolsBar),
        matching: find.byType(Scrollable),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Money'));
    await tester.pumpAndSettle();
    expect(find.text('Financial health'), findsOneWidget);
    expect(find.byKey(const ValueKey('money-connect')), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('money-tab-ledger')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('money-add')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const ValueKey('txn-name')), 'Michaels');
    await tester.enterText(find.byKey(const ValueKey('txn-amount')), '24.99');
    await tester.ensureVisible(find.byKey(const ValueKey('txn-save')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('txn-save')));
    await tester.pumpAndSettle();
    final m = MoneyStore.of(store);
    expect(m.ledger.single.amount, -24.99);
    expect(m.ledger.single.category, MoneyCat.hobbies);
    expect(find.text('-\$24.99'), findsOneWidget);
    await tester.tap(find.byKey(ValueKey('txn-${m.ledger.single.id}')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const ValueKey('txn-amount')), '30');
    await tester.ensureVisible(find.byKey(const ValueKey('txn-cat-shopping')));
    await tester.tap(find.byKey(const ValueKey('txn-cat-shopping')));
    await tester.enterText(find.byKey(const ValueKey('txn-note')), 'Clay');
    await tester.ensureVisible(find.byKey(const ValueKey('txn-save')));
    await tester.tap(find.byKey(const ValueKey('txn-save')));
    await tester.pumpAndSettle();
    expect(m.ledger.single.amount, -30);
    expect(m.ledger.single.category, MoneyCat.shopping);
    expect(m.ledger.single.note, 'Clay');
    await tester.tap(find.byKey(const ValueKey('money-tab-health')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('money-stat-Out')), findsOneWidget);
    expect(find.text('\$30'), findsWidgets);
    expect(Platform.environment.containsKey('FLUTTER_TEST'), true);
  });

  testWidgets('Setup: copy keys fills the app key; save needs https', (
    tester,
  ) async {
    final store = await _store();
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
    Navigator.of(tester.element(find.byType(Scaffold).first))
        .push(MoneyScreen.route());
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('money-setup')));
    await tester.pumpAndSettle();
    expect(find.text('Get Plaid keys'), findsOneWidget);
    await tester.ensureVisible(find.byKey(const ValueKey('copy-app-key')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('copy-app-key')));
    await tester.pumpAndSettle();
    expect(
      tester
          .widget<TextField>(find.byKey(const ValueKey('money-key')))
          .controller!
          .text
          .length,
      greaterThanOrEqualTo(43),
    );
    await tester.ensureVisible(find.byKey(const ValueKey('money-save')));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byKey(const ValueKey('money-server')),
      'http://x.dev',
    );
    await tester.tap(find.byKey(const ValueKey('money-save')));
    await tester.pumpAndSettle();
    expect(MoneyStore.of(store).connected, false);
    await tester.enterText(
      find.byKey(const ValueKey('money-server')),
      'calm.me.workers.dev',
    );
    await tester.tap(find.byKey(const ValueKey('money-save')));
    await tester.pumpAndSettle();
    expect(MoneyStore.of(store).connected, true);
    expect(store.pref('money_server'), 'https://calm.me.workers.dev');
    await tester.scrollUntilVisible(
      find.byKey(const ValueKey('money-lock')),
      200,
      scrollable: find
          .descendant(
            of: find.byType(ListView).last,
            matching: find.byType(Scrollable),
          )
          .first,
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('money-lock')));
    await tester.pumpAndSettle();
    expect(MoneyStore.of(store).locked, true);
  });
}
