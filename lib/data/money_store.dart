import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:flutter/foundation.dart';

import '../core/money.dart';
import 'task_store.dart';

/// Talks to the server: POST [path] with a JSON body, JSON back, or an
/// [HttpException] with the error code.
typedef MoneyPost = Future<Map<String, Object?>> Function(
  Uri url,
  String key,
  Map<String, Object?> body,
);

/// Your money: the ledger, accounts and debts, from your own Plaid server
/// (pref `money_server` + `money_key`, never logged) and things you type
/// in. Banks' access tokens stay on the server; this phone only has the
/// server's address and your app key. Checked when Money opens, at most
/// every 6 hours (or when you pull down). Nothing runs in the background.
class MoneyStore extends ChangeNotifier {
  MoneyStore(this._store, {MoneyPost? post}) : _post = post ?? _httpPost;

  static final _forStore = Expando<MoneyStore>();
  static MoneyStore of(TaskStore store) =>
      _forStore[store] ??= MoneyStore(store);

  final TaskStore _store;
  final MoneyPost _post;

  /// Last problem ("Your bank needs you to sign in again").
  String? error;
  bool busy = false;

  // ------------------------------------------------------------ setup

  String get server => (_store.pref('money_server') ?? '').trim();
  String get _key => (_store.pref('money_key') ?? '').trim();
  bool get connected => server.startsWith('https://') && _key.length >= 32;

  Future<void> setServer(String url, String key) async {
    var u = url.trim();
    if (u.isNotEmpty && !u.startsWith('http')) u = 'https://$u';
    while (u.endsWith('/')) {
      u = u.substring(0, u.length - 1);
    }
    await _store.setPref('money_server', u);
    await _store.setPref('money_key', key.trim());
    error = null;
    notifyListeners();
  }

  /// A new random key (for APP_KEY, or the 32-byte ENC_KEY with [vault]).
  static String newKey({bool vault = false}) {
    final r = Random.secure();
    final bytes = List<int>.generate(32, (_) => r.nextInt(256));
    return vault
        ? base64.encode(bytes)
        : base64Url.encode(bytes).replaceAll('=', '');
  }

  Future<Map<String, Object?>> _call(String path, [Map<String, Object?>? b]) =>
      _post(Uri.parse('$server$path'), _key, b ?? const {});

  // ------------------------------------------------------------ banks

  List<({String id, String name, String? error})> get banks {
    try {
      final j = jsonDecode(_store.pref('money.items') ?? '[]');
      return [
        if (j is List)
          for (final x in j)
            if (x is Map && x['id'] is String)
              (
                id: x['id'] as String,
                name: '${x['name'] ?? 'Bank'}',
                error: x['error'] as String?,
              ),
      ];
    } catch (_) {
      return [];
    }
  }

  Future<void> _saveBanks(List<({String id, String name, String? error})> l) =>
      _store.setPref(
        'money.items',
        jsonEncode([
          for (final b in l) {'id': b.id, 'name': b.name, 'error': ?b.error},
        ]),
      );

  /// For Plaid Link; with [itemId], to sign in to that bank again.
  Future<String> linkToken({String? itemId}) async {
    final r = await _call('/link-token', {'item_id': ?itemId});
    return '${r['link_token']}';
  }

  /// After Link: the server keeps the bank's access; then it syncs.
  Future<void> linked(String publicToken, String institution) async {
    final r = await _call('/exchange', {
      'public_token': publicToken,
      'institution': institution,
    });
    final id = '${r['item_id']}';
    await _saveBanks([
      for (final b in banks)
        if (b.id != id) b,
      (id: id, name: institution, error: null),
    ]);
    await sync(force: true);
  }

  Future<void> removeBank(String itemId) async {
    await _call('/remove', {'item_id': itemId});
    final gone = {
      for (final a in accounts)
        if (a.item == itemId) a.id,
    };
    await _saveBanks([
      for (final b in banks)
        if (b.id != itemId) b,
    ]);
    await _saveAccounts([
      for (final a in accounts)
        if (!gone.contains(a.id)) a,
    ]);
    final c = _cursors..remove(itemId);
    await _store.setPref('money.cursors', jsonEncode(c));
    notifyListeners();
  }

  // ------------------------------------------------------------ ledger

  List<Txn>? _ledger;
  List<Txn> get ledger => _ledger ??= parseLedger(_store.pref('money.ledger'));

  Future<void> _saveLedger(List<Txn> l) async {
    l.sort((a, b) => b.date.compareTo(a.date));
    _ledger = l;
    await _store.setPref('money.ledger', encodeLedger(l));
    notifyListeners();
  }

  Map<String, String> get _cursors {
    try {
      final j = jsonDecode(_store.pref('money.cursors') ?? '{}');
      return {
        if (j is Map)
          for (final e in j.entries)
            if (e.value is String) '${e.key}': e.value as String,
      };
    } catch (_) {
      return {};
    }
  }

  /// "Always put this merchant in …" (pref `money.rules`).
  Map<String, MoneyCat> get rules {
    try {
      final j = jsonDecode(_store.pref('money.rules') ?? '{}');
      return {
        if (j is Map)
          for (final e in j.entries)
            if (catNamed('${e.value}') != null)
              '${e.key}': catNamed('${e.value}')!,
      };
    } catch (_) {
      return {};
    }
  }

  DateTime? get syncedAt =>
      DateTime.tryParse(_store.pref('money.synced') ?? '');

  /// New transactions and balances from every bank.
  Future<void> sync({bool force = false}) async {
    if (!connected || busy) return;
    final last = syncedAt;
    if (!force && last != null && _store.now.difference(last).inHours < 6) {
      return;
    }
    busy = true;
    error = null;
    notifyListeners();
    try {
      final r = await _call('/sync', {'cursors': _cursors});
      final rules = this.rules;
      var l = [...ledger];
      final cursors = _cursors;
      final next = <({String id, String name, String? error})>[];
      for (final it in (r['items'] as List? ?? const [])) {
        if (it is! Map) continue;
        final id = '${it['item_id']}';
        final err = it['error'] as String?;
        next.add((id: id, name: '${it['name'] ?? 'Bank'}', error: err));
        if (err != null) continue;
        List<Txn> txns(Object? x) => [
          if (x is List)
            for (final t in x)
              if (t is Map) ?Txn.fromPlaid(t, rules),
        ];
        l = mergeSync(
          l,
          added: txns(it['added']),
          modified: txns(it['modified']),
          removed: [
            if (it['removed'] case final List rm)
              for (final x in rm) '$x',
          ],
        );
        if (it['cursor'] is String) cursors[id] = it['cursor'] as String;
      }
      await _store.setPref('money.cursors', jsonEncode(cursors));
      await _saveBanks(next);
      await _saveLedger(l);
      await refreshAccounts();
      await _store.setPref('money.synced', _store.now.toIso8601String());
      final bad = next.where((b) => b.error != null).toList();
      if (bad.isNotEmpty) {
        error = bad.first.error == 'ITEM_LOGIN_REQUIRED'
            ? '${bad.first.name} needs you to sign in again'
            : 'Couldn’t update ${bad.first.name} (${bad.first.error})';
      }
    } on HttpException catch (e) {
      error = _explain(e.message);
    } catch (_) {
      error = 'Couldn’t reach your server: offline?';
    } finally {
      busy = false;
      notifyListeners();
    }
  }

  static String _explain(String code) => switch (code) {
    'unauthorized' => 'Your server didn’t accept the app key',
    'enc_key_invalid' => 'ENC_KEY on the server isn’t a vault key from the app',
    'INVALID_API_KEYS' => 'Plaid didn’t accept the keys on your server',
    _ => 'Server problem ($code)',
  };

  // ------------------------------------------------------------ accounts

  List<MoneyAccount> get accounts {
    try {
      final j = jsonDecode(_store.pref('money.accounts') ?? '[]');
      return [
        if (j is List)
          for (final x in j) ?MoneyAccount.fromJson(x),
      ];
    } catch (_) {
      return [];
    }
  }

  Future<void> _saveAccounts(List<MoneyAccount> l) => _store.setPref(
    'money.accounts',
    jsonEncode([for (final a in l) a.toJson()]),
  );

  Future<void> refreshAccounts() async {
    final r = await _call('/accounts');
    final debts = r['liabilities'] is Map ? r['liabilities'] as Map : const {};
    final list = <MoneyAccount>[];
    for (final a in (r['accounts'] as List? ?? const [])) {
      if (a is! Map) continue;
      final acc = MoneyAccount.fromJson(a, debt: debts[a['id']] as Map?);
      if (acc == null) continue;
      list.add(acc);
    }
    if (list.isNotEmpty || (r['errors'] as List? ?? const []).isEmpty) {
      await _saveAccounts(list);
    }
    notifyListeners();
  }

  // ------------------------------------------------------------ edits

  /// Something you type in (cash, Venmo…): negative = spent.
  Future<Txn> addManual({
    required String name,
    required double amount,
    required DateTime date,
    MoneyCat? cat,
    String note = '',
  }) async {
    final t = Txn(
      id: 'm${_store.now.microsecondsSinceEpoch}',
      date: date,
      name: name.trim(),
      amount: amount,
      cat:
          cat ??
          rules[merchantKey(name)] ??
          guessCat(name, incoming: amount > 0),
      note: note.trim(),
      manual: true,
    );
    await _saveLedger([t, ...ledger]);
    return t;
  }

  /// Changes one line (any field). Bank lines you edit keep your version.
  Future<void> update(Txn t) => _saveLedger([
    for (final x in ledger)
      if (x.id == t.id) t else x,
  ]);

  Future<void> delete(String id) => _saveLedger([
    for (final x in ledger)
      if (x.id != id) x,
  ]);

  /// Your category for one line; with [always], for that merchant's
  /// past and future lines too.
  Future<void> setCategory(Txn t, MoneyCat c, {bool always = false}) async {
    if (!always) {
      return update(t.copyWith(myCat: c));
    }
    final key = merchantKey(t.name);
    final r = {for (final e in rules.entries) e.key: e.value.name, key: c.name};
    await _store.setPref('money.rules', jsonEncode(r));
    await _saveLedger([
      for (final x in ledger)
        if (x.id == t.id || merchantKey(x.name) == key)
          x.copyWith(myCat: c)
        else
          x,
    ]);
  }

  // ------------------------------------------------------------ scores

  /// Credit scores you note down (no free service shares them).
  List<(DateTime, int)> get scores {
    try {
      final j = jsonDecode(_store.pref('money.scores') ?? '[]');
      return [
        if (j is List)
          for (final x in j)
            if (x is Map &&
                x['v'] is int &&
                DateTime.tryParse('${x['d']}') != null)
              (DateTime.parse('${x['d']}'), x['v'] as int),
      ]..sort((a, b) => a.$1.compareTo(b.$1));
    } catch (_) {
      return [];
    }
  }

  Future<void> addScore(int v) async {
    await _store.setPref(
      'money.scores',
      jsonEncode([
        for (final (d, s) in scores) {'d': d.toIso8601String(), 'v': s},
        {'d': _store.now.toIso8601String(), 'v': v.clamp(300, 850)},
      ]),
    );
    notifyListeners();
  }

  bool get locked => _store.pref('money.lock') == '1';
  Future<void> setLocked(bool v) async {
    await _store.setPref('money.lock', v ? '1' : '');
    notifyListeners();
  }
}

Future<Map<String, Object?>> _httpPost(
  Uri url,
  String key,
  Map<String, Object?> body,
) async {
  if (url.scheme != 'https') throw const HttpException('https_only');
  final client = HttpClient()..connectionTimeout = const Duration(seconds: 15);
  try {
    final req = await client.postUrl(url);
    req.headers
      ..set('Authorization', 'Bearer $key')
      ..contentType = ContentType.json;
    req.write(jsonEncode(body));
    final res = await req.close().timeout(const Duration(seconds: 60));
    final text = await res.transform(utf8.decoder).join();
    final j = jsonDecode(text);
    final map = j is Map<String, Object?> ? j : <String, Object?>{};
    if (res.statusCode >= 400) {
      throw HttpException('${map['error'] ?? res.statusCode}');
    }
    return map;
  } finally {
    client.close();
  }
}
