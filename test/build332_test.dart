import 'dart:math';

import 'package:calm_tasks/core/daily_lines.dart';
import 'package:calm_tasks/core/vault.dart';
import 'package:calm_tasks/data/daily_picks.dart';
import 'package:calm_tasks/data/saved_lines.dart';
import 'package:calm_tasks/data/task_repository.dart';
import 'package:calm_tasks/data/task_store.dart';
import 'package:calm_tasks/data/typing_net.dart';
import 'package:calm_tasks/data/vault_store.dart';
import 'package:calm_tasks/platform/secure_window.dart';
import 'package:calm_tasks/platform/vault_key.dart';
import 'package:calm_tasks/ui/bugs/bug_report.dart' show grabScreen;
import 'package:calm_tasks/ui/drafts/typing_watch.dart';
import 'package:calm_tasks/ui/notes/jokes_quotes.dart';
import 'package:calm_tasks/ui/projects/page_sections.dart';
import 'package:calm_tasks/ui/store_scope.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

Future<TaskStore> _store(WidgetTester t) async {
  final s = TaskStore(
    MemoryTaskRepository(),
    clock: () => DateTime(2026, 12, 25, 9),
  );
  await t.runAsync(() => s.load(seed: false));
  return s;
}

void main() {
  setUp(() {
    // Small Argon2id settings so tests run fast (the app uses 19 MiB).
    VaultStore.kdfMemory = 64;
    VaultStore.kdfIterations = 1;
  });

  testWidgets('Vault: encrypted at rest, right password opens it', (t) async {
    final s = await _store(t);
    final v = VaultStore.of(s);
    await t.runAsync(() async {
      await v.create('correct horse battery');
      await v.put(
        VaultItem(
          id: 'a',
          kind: VaultKind.login,
          title: 'Steam',
          fields: const [
            VaultField('Username or email', 'gamer@example.com'),
            VaultField('Password', 'hunter2-SECRET', secret: true),
          ],
          changed: s.now,
        ),
      );
    });
    final raw = s.pref('vault.v1')!;
    expect(raw.contains('hunter2'), isFalse);
    expect(raw.contains('Steam'), isFalse);
    expect(raw.contains('gamer@'), isFalse);
    expect(raw.contains('correct horse'), isFalse);
    v.lock();
    expect(v.unlocked, isFalse);
    expect(v.items, isEmpty);
    expect(await t.runAsync(() => v.unlock('wrong one')), isFalse);
    expect(v.unlocked, isFalse);
    expect(await t.runAsync(() => v.unlock('correct horse battery')), isTrue);
    expect(v.items.single.field('Password'), 'hunter2-SECRET');
    // A new master password; the old one stops working.
    expect(
      await t.runAsync(
        () => v.changePassword('correct horse battery', 'new long phrase 42'),
      ),
      isTrue,
    );
    v.lock();
    expect(await t.runAsync(() => v.unlock('correct horse battery')), isFalse);
    expect(await t.runAsync(() => v.unlock('new long phrase 42')), isTrue);
    expect(v.items.single.title, 'Steam');
  });

  testWidgets('Vault: tampered data is refused', (t) async {
    final s = await _store(t);
    final v = VaultStore.of(s);
    await t.runAsync(() async {
      await v.create('a long password!');
      await v.put(
        VaultItem(id: 'x', kind: VaultKind.note, title: 'n', changed: s.now),
      );
    });
    v.lock();
    final raw = s.pref('vault.v1')!;
    // Flip one character of the encrypted data.
    final i = raw.indexOf('"d":"') + 10;
    final bad =
        raw.substring(0, i) +
        (raw[i] == 'A' ? 'B' : 'A') +
        raw.substring(i + 1);
    await t.runAsync(() => s.setQuietPref('vault.v1', bad));
    expect(await t.runAsync(() => v.unlock('a long password!')), isFalse);
  });

  testWidgets('Vault: 5 wrong tries make you wait', (t) async {
    final s = await _store(t);
    final v = VaultStore.of(s);
    await t.runAsync(() => v.create('a long password!'));
    v.lock();
    for (var i = 0; i < 5; i++) {
      await t.runAsync(() => v.unlock('nope $i'));
    }
    expect(v.waitLeft, isNotNull);
    // Even the right one waits.
    expect(await t.runAsync(() => v.unlock('a long password!')), isFalse);
  });

  testWidgets('Vault: fingerprint unlock wraps the key on the phone', (
    t,
  ) async {
    final box = <String, String>{};
    VaultKey.testCall = (m, text) async {
      switch (m) {
        case 'vaultWrap':
          box['k'] = text;
          return 'sealed';
        case 'vaultUnwrap':
          return text == 'sealed' ? box['k'] : 'error';
      }
      return null;
    };
    addTearDown(() => VaultKey.testCall = null);
    final s = await _store(t);
    final v = VaultStore.of(s);
    await t.runAsync(() async {
      await v.create('a long password!');
      await v.put(
        VaultItem(id: 'c', kind: VaultKind.card, title: 'Visa', changed: s.now),
      );
      expect(await v.setFingerprint(true), isTrue);
    });
    expect(v.canFingerprint, isTrue);
    v.lock();
    expect(await t.runAsync(() => v.unlockWithPhone()), 'ok');
    expect(v.items.single.title, 'Visa');
  });

  test('Passwords, cards and strength', () {
    final p = generatePassword(length: 24, random: Random(1));
    expect(p.length, 24);
    expect(p, matches(RegExp('[A-Z]')));
    expect(p, matches(RegExp('[a-z]')));
    expect(p, matches(RegExp(r'\d')));
    expect(p, matches(RegExp(r'[^A-Za-z0-9]')));
    expect(passwordStrength('password'), 0);
    expect(passwordStrength(p), 4);
    expect(luhnOk('4111 1111 1111 1111'), isTrue);
    expect(luhnOk('4111 1111 1111 1112'), isFalse);
    expect(cardBrand('4111'), 'Visa');
    final card = VaultItem(
      id: 'c',
      kind: VaultKind.card,
      title: 'Chase',
      fields: const [
        VaultField('Card number', '4111111111111111', secret: true),
      ],
      changed: DateTime(2026),
    );
    expect(card.subtitle, 'Visa •••• 1111');
    // Secrets are never searched.
    expect(card.matches('4111'), isFalse);
  });

  testWidgets('Jokes & Quotes: save from Today, old likes move in', (t) async {
    final s = await _store(t);
    final jk = dadJokes.first;
    await t.runAsync(() => DailyPicks(s).rate(jk.id, 1));
    final saved = SavedLines(s);
    // Before anything is saved: your thumbs-ups.
    expect(saved.all.single.from, jk.id);
    final q = dailyQuotes.first;
    expect(await t.runAsync(() => saved.toggle('q', q)), isTrue);
    expect(saved.isSaved(q), isTrue);
    expect(saved.all.length, 2);
    expect(await t.runAsync(() => saved.toggle('q', q)), isFalse);
    expect(saved.isSaved(q), isFalse);
    expect(saved.find(jk.text.split(' ').first).isNotEmpty, isTrue);
  });

  testWidgets('Jokes & Quotes page: add your own joke', (t) async {
    final s = await _store(t);
    await t.pumpWidget(
      StoreScope(
        store: s,
        child: const MaterialApp(home: JokesQuotesScreen()),
      ),
    );
    await t.tap(find.byKey(const ValueKey('jq-add')));
    await t.pumpAndSettle();
    await t.enterText(
      find.byKey(const ValueKey('jq-text')),
      'Why did the scarecrow win an award?',
    );
    await t.enterText(
      find.byKey(const ValueKey('jq-more')),
      'He was outstanding in his field.',
    );
    await t.enterText(find.byKey(const ValueKey('jq-tags')), '#family');
    await t.tap(find.byKey(const ValueKey('jq-save')));
    await t.pumpAndSettle();
    final mine = SavedLines(s).all.single;
    expect(mine.mine, isTrue);
    expect(mine.tags, ['family']);
    expect(find.text('Tap for the punchline'), findsOneWidget);
    await t.tap(find.text('Why did the scarecrow win an award?'));
    await t.pumpAndSettle();
    expect(find.text('He was outstanding in his field.'), findsOneWidget);
  });

  test('Page fields keep your order and put new ones in place', () {
    expect(PageSections.ordered(['a', 'b', 'c'], ['c', 'a']), ['c', 'a', 'b']);
    expect(PageSections.ordered(['a', 'b', 'c', 'd'], ['b', 'a', 'c']), [
      'b',
      'a',
      'c',
      'd',
    ]);
    expect(PageSections.ordered(['x', 'a'], ['a']), ['x', 'a']);
  });

  testWidgets('Nothing typed in the Vault reaches Recently typed', (t) async {
    final s = await _store(t);
    final watch = TypingWatch(s)..start();
    addTearDown(watch.stop);
    final c = TextEditingController();
    final f = FocusNode();
    addTearDown(f.dispose);
    await t.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: NoTypingNet(
            child: TextField(
              key: const ValueKey('v'),
              controller: c,
              focusNode: f,
            ),
          ),
        ),
      ),
    );
    await t.tap(find.byKey(const ValueKey('v')));
    await t.pump();
    await t.enterText(
      find.byKey(const ValueKey('v')),
      'my bank recovery words go here',
    );
    f.unfocus();
    await t.pump();
    expect(TypingNet(s).all, isEmpty);
    await t.pumpWidget(const SizedBox());
    c.dispose();
  });

  test('No bug screenshot while a private screen is open', () async {
    SecureWindow.hold();
    addTearDown(SecureWindow.release);
    expect(await grabScreen(), isNull);
  });
}
