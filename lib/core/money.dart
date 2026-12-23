/// Money: a ledger of transactions (from your banks through your own
/// Plaid server, or typed in), categories (automatic, yours win), and the
/// numbers behind the Financial Health page. Pure Dart.
library;

import 'dart:convert';
import 'dart:math';

/// Your categories. Income first; Transfers don't count as spending.
enum MoneyCat {
  income('Income', 0xFF2E9E5B),
  groceries('Groceries', 0xFF4CAF50),
  dining('Dining', 0xFFE0883A),
  shopping('Shopping', 0xFF0071DC),
  housing('Housing', 0xFF6D5BD0),
  utilities('Utilities', 0xFF3A8FB7),
  transport('Transport', 0xFF8D6E63),
  health('Health', 0xFFD9534F),
  fun('Fun', 0xFFE05297),
  travel('Travel', 0xFF26A69A),
  subscriptions('Subscriptions', 0xFF7E57C2),
  hobbies('Hobbies', 0xFFF2A93B),
  personal('Personal care', 0xFFEC8FB0),
  debt('Debt payments', 0xFF795548),
  fees('Fees', 0xFF9E9E9E),
  giving('Gifts & giving', 0xFFAB47BC),
  transfer('Transfers', 0xFF90A4AE),
  other('Other', 0xFF78909C);

  const MoneyCat(this.label, this.color);
  final String label;
  final int color;

  /// Neither income nor spending (moving your own money around).
  bool get neutral => this == transfer;
}

MoneyCat? catNamed(String? name) =>
    MoneyCat.values.where((c) => c.name == name).firstOrNull;

/// Plaid's category → yours.
MoneyCat catFromPlaid(String? primary, String? detailed, {double amount = 0}) {
  final d = detailed ?? '';
  if (d == 'FOOD_AND_DRINK_GROCERIES') return MoneyCat.groceries;
  if (d.startsWith('GENERAL_SERVICES_') && d.contains('SUBSCRIPTION')) {
    return MoneyCat.subscriptions;
  }
  if (d == 'ENTERTAINMENT_TV_AND_MOVIES' ||
      d == 'ENTERTAINMENT_MUSIC_AND_AUDIO') {
    return MoneyCat.subscriptions;
  }
  if (d == 'GENERAL_MERCHANDISE_GIFTS_AND_NOVELTIES') return MoneyCat.giving;
  return switch (primary) {
    'INCOME' => MoneyCat.income,
    'TRANSFER_IN' || 'TRANSFER_OUT' => MoneyCat.transfer,
    'LOAN_PAYMENTS' => MoneyCat.debt,
    'BANK_FEES' => MoneyCat.fees,
    'ENTERTAINMENT' => MoneyCat.fun,
    'FOOD_AND_DRINK' => MoneyCat.dining,
    'GENERAL_MERCHANDISE' || 'HOME_IMPROVEMENT' => MoneyCat.shopping,
    'MEDICAL' => MoneyCat.health,
    'PERSONAL_CARE' => MoneyCat.personal,
    'RENT_AND_UTILITIES' =>
      d.contains('RENT') ? MoneyCat.housing : MoneyCat.utilities,
    'TRANSPORTATION' => MoneyCat.transport,
    'TRAVEL' => MoneyCat.travel,
    'GOVERNMENT_AND_NON_PROFIT' => MoneyCat.giving,
    'GENERAL_SERVICES' => MoneyCat.utilities,
    _ => amount < 0 ? MoneyCat.income : MoneyCat.other,
  };
}

/// A guess for things you type in: words in the name.
MoneyCat guessCat(String name, {bool incoming = false}) {
  if (incoming) return MoneyCat.income;
  final n = name.toLowerCase();
  bool has(List<String> w) => w.any(n.contains);
  if (has([
    'h-e-b',
    'heb',
    'kroger',
    'aldi',
    'grocer',
    'whole foods',
    'costco',
  ])) {
    return MoneyCat.groceries;
  }
  if (has([
    'coffee',
    'starbucks',
    'restaurant',
    'pizza',
    'taco',
    'burger',
    'cafe',
  ])) {
    return MoneyCat.dining;
  }
  if (has([
    'netflix',
    'spotify',
    'hulu',
    'subscription',
    'disney+',
    'youtube',
  ])) {
    return MoneyCat.subscriptions;
  }
  if (has(['rent', 'mortgage'])) return MoneyCat.housing;
  if (has(['electric', 'water bill', 'internet', 'phone bill', 'gas bill'])) {
    return MoneyCat.utilities;
  }
  if (has(['uber', 'lyft', 'gas', 'shell', 'exxon', 'parking', 'toll'])) {
    return MoneyCat.transport;
  }
  if (has(['doctor', 'pharmacy', 'cvs', 'walgreens', 'dentist'])) {
    return MoneyCat.health;
  }
  if (has(['michaels', 'hobby lobby', 'clay', 'filament', 'game'])) {
    return MoneyCat.hobbies;
  }
  if (has(['amazon', 'target', 'walmart', 'best buy'])) {
    return MoneyCat.shopping;
  }
  return MoneyCat.other;
}

/// One line in the ledger. [amount] is positive for money in and
/// negative for money out (the opposite of Plaid's sign).
class Txn {
  const Txn({
    required this.id,
    required this.date,
    required this.name,
    required this.amount,
    this.account = '',
    this.cat = MoneyCat.other,
    this.myCat,
    this.note = '',
    this.pending = false,
    this.manual = false,
    this.edited = false,
    this.plaidCat,
    this.logo,
  });

  final String id;
  final DateTime date;
  final String name;
  final double amount;
  final String account;

  /// The automatic category.
  final MoneyCat cat;

  /// Yours, when you changed it.
  final MoneyCat? myCat;
  final String note;
  final bool pending;

  /// Typed in by you (not from a bank).
  final bool manual;

  /// You changed the name, amount or date: bank updates don't overwrite it.
  final bool edited;
  final String? plaidCat;
  final String? logo;

  MoneyCat get category => myCat ?? cat;
  double get spent =>
      amount < 0 && !category.neutral && category != MoneyCat.income
      ? -amount
      : 0;
  double get earned => amount > 0 && !category.neutral ? amount : 0;

  Txn copyWith({
    DateTime? date,
    String? name,
    double? amount,
    MoneyCat? cat,
    MoneyCat? myCat,
    bool clearMyCat = false,
    String? note,
    bool? pending,
    bool? edited,
    String? account,
  }) => Txn(
    id: id,
    date: date ?? this.date,
    name: name ?? this.name,
    amount: amount ?? this.amount,
    account: account ?? this.account,
    cat: cat ?? this.cat,
    myCat: clearMyCat ? null : myCat ?? this.myCat,
    note: note ?? this.note,
    pending: pending ?? this.pending,
    manual: manual,
    edited: edited ?? this.edited,
    plaidCat: plaidCat,
    logo: logo,
  );

  Map<String, Object?> toJson() => {
    'id': id,
    'd': _day(date),
    'n': name,
    'a': amount,
    if (account.isNotEmpty) 'ac': account,
    'c': cat.name,
    if (myCat != null) 'mc': myCat!.name,
    if (note.isNotEmpty) 'no': note,
    if (pending) 'p': true,
    if (manual) 'm': true,
    if (edited) 'e': true,
    'pc': ?plaidCat,
    'lg': ?logo,
  };

  static Txn? fromJson(Object? j) {
    if (j is! Map || j['id'] is! String || j['a'] is! num) return null;
    final d = DateTime.tryParse('${j['d']}');
    if (d == null) return null;
    return Txn(
      id: j['id'] as String,
      date: d,
      name: '${j['n'] ?? ''}',
      amount: (j['a'] as num).toDouble(),
      account: '${j['ac'] ?? ''}',
      cat: catNamed(j['c'] as String?) ?? MoneyCat.other,
      myCat: catNamed(j['mc'] as String?),
      note: '${j['no'] ?? ''}',
      pending: j['p'] == true,
      manual: j['m'] == true,
      edited: j['e'] == true,
      plaidCat: j['pc'] as String?,
      logo: j['lg'] as String?,
    );
  }

  /// From the server's slim Plaid transaction.
  static Txn? fromPlaid(Map j, Map<String, MoneyCat> rules) {
    final id = j['id'],
        amt = j['amount'],
        date = DateTime.tryParse('${j['date']}');
    if (id is! String || amt is! num || date == null) return null;
    final name = '${j['name'] ?? ''}'.trim();
    final amount = -amt.toDouble();
    final auto = catFromPlaid(
      j['cat'] as String?,
      j['sub'] as String?,
      amount: amt.toDouble(),
    );
    return Txn(
      id: id,
      date: date,
      name: name.isEmpty ? 'Transaction' : name,
      amount: amount,
      account: '${j['account'] ?? ''}',
      cat: rules[merchantKey(name)] ?? auto,
      pending: j['pending'] == true,
      plaidCat: j['sub'] as String?,
      logo: j['logo'] is String ? j['logo'] as String : null,
    );
  }
}

String _day(DateTime d) =>
    '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

/// The key "always put this merchant in …" rules are kept under.
String merchantKey(String name) => name
    .toLowerCase()
    .replaceAll(RegExp(r'[#*]\S*'), '')
    .replaceAll(RegExp(r'\d+'), '')
    .replaceAll(RegExp(r'\s+'), ' ')
    .trim();

List<Txn> parseLedger(String? raw) {
  try {
    final j = jsonDecode(raw ?? '[]');
    return [
      if (j is List)
        for (final x in j) ?Txn.fromJson(x),
    ];
  } catch (_) {
    return [];
  }
}

String encodeLedger(List<Txn> l) => jsonEncode([for (final t in l) t.toJson()]);

/// Folds a bank's changes into the ledger: new ones added, changed ones
/// updated (keeping your category, note and edits), removed ones gone.
List<Txn> mergeSync(
  List<Txn> ledger, {
  required List<Txn> added,
  required List<Txn> modified,
  required List<String> removed,
}) {
  final byId = {for (final t in ledger) t.id: t};
  for (final t in [...added, ...modified]) {
    final old = byId[t.id];
    byId[t.id] = old == null
        ? t
        : old.edited
        ? old.copyWith(pending: t.pending)
        : t.copyWith(myCat: old.myCat, note: old.note);
  }
  for (final id in removed) {
    byId.remove(id);
  }
  return byId.values.toList()..sort((a, b) => b.date.compareTo(a.date));
}

/// A bank account (as of the last check).
class MoneyAccount {
  const MoneyAccount({
    required this.id,
    required this.name,
    this.mask = '',
    this.type = '',
    this.subtype = '',
    this.bank = '',
    this.item = '',
    this.current,
    this.available,
    this.limit,
    this.apr,
    this.minimum,
    this.due,
  });

  final String id;
  final String name;
  final String mask;

  /// depository, credit, loan, investment
  final String type;
  final String subtype;
  final String bank;

  /// The linked bank (Plaid item) it came from.
  final String item;
  final double? current;
  final double? available;
  final double? limit;

  /// Debts: interest rate, minimum payment, next due date.
  final double? apr;
  final double? minimum;
  final DateTime? due;

  bool get isDebt => type == 'credit' || type == 'loan';
  bool get isCash => type == 'depository';

  Map<String, Object?> toJson() => {
    'id': id,
    'n': name,
    if (mask.isNotEmpty) 'm': mask,
    't': type,
    if (subtype.isNotEmpty) 'st': subtype,
    if (bank.isNotEmpty) 'b': bank,
    if (item.isNotEmpty) 'it': item,
    'c': ?current,
    'av': ?available,
    'l': ?limit,
    'apr': ?apr,
    'min': ?minimum,
    if (due != null) 'due': _day(due!),
  };

  static MoneyAccount? fromJson(Object? j, {Map? debt}) {
    if (j is! Map || j['id'] is! String) return null;
    double? n(Object? v) => v is num ? v.toDouble() : null;
    final dj = debt ?? j;
    return MoneyAccount(
      id: j['id'] as String,
      name: '${j['n'] ?? j['name'] ?? 'Account'}',
      mask: '${j['m'] ?? j['mask'] ?? ''}',
      type: '${j['t'] ?? j['type'] ?? ''}',
      subtype: '${j['st'] ?? j['subtype'] ?? ''}',
      bank: '${j['b'] ?? j['bank'] ?? ''}',
      item: '${j['it'] ?? j['item_id'] ?? ''}',
      current: n(j['c'] ?? j['current']),
      available: n(j['av'] ?? j['available']),
      limit: n(j['l'] ?? j['limit']),
      apr: n(dj['apr']),
      minimum: n(dj['min'] ?? dj['minimum']),
      due: DateTime.tryParse('${dj['due'] ?? ''}'),
    );
  }
}

/// One month's totals.
class MonthSums {
  const MonthSums(this.income, this.spent, this.byCat);
  final double income;
  final double spent;
  final Map<MoneyCat, double> byCat;
  double get net => income - spent;

  /// Saved share of income (0–1); null with no income.
  double? get savingsRate => income <= 0 ? null : (net / income);
}

MonthSums monthSums(List<Txn> ledger, int year, int month) {
  var inc = 0.0, out = 0.0;
  final by = <MoneyCat, double>{};
  for (final t in ledger) {
    if (t.date.year != year || t.date.month != month) continue;
    inc += t.earned;
    final s = t.spent;
    if (s > 0) {
      out += s;
      by[t.category] = (by[t.category] ?? 0) + s;
    }
  }
  final sorted = Map.fromEntries(
    by.entries.toList()..sort((a, b) => b.value.compareTo(a.value)),
  );
  return MonthSums(inc, out, sorted);
}

/// The three things the health page watches, each 0–1 (1 = great).
class Health {
  const Health({
    this.savings,
    this.cushionMonths,
    this.utilization,
    required this.cash,
    required this.debt,
  });

  /// Saved share of income, averaged over the last 3 months.
  final double? savings;

  /// How many months of spending your cash would cover.
  final double? cushionMonths;

  /// Credit card balances / limits.
  final double? utilization;
  final double cash;
  final double debt;

  /// 0–100, from whatever is known.
  int? get score {
    final parts = <double>[
      if (savings != null) (savings! / 0.2).clamp(0, 1).toDouble(),
      if (cushionMonths != null) (cushionMonths! / 3).clamp(0, 1).toDouble(),
      if (utilization != null)
        (1 - (utilization! - 0.1) / 0.5).clamp(0, 1).toDouble(),
    ];
    if (parts.isEmpty) return null;
    return (parts.reduce((a, b) => a + b) / parts.length * 100).round();
  }
}

Health healthOf(List<Txn> ledger, List<MoneyAccount> accounts, DateTime now) {
  final months = [
    for (var i = 1; i <= 3; i++) DateTime(now.year, now.month - i),
  ];
  final sums = [for (final m in months) monthSums(ledger, m.year, m.month)];
  final withIncome = sums.where((s) => s.income > 0).toList();
  final avgSpent = sums.isEmpty
      ? 0.0
      : sums.map((s) => s.spent).reduce((a, b) => a + b) / sums.length;
  final cash = accounts
      .where((a) => a.isCash)
      .fold(0.0, (s, a) => s + (a.available ?? a.current ?? 0));
  final debt = accounts
      .where((a) => a.isDebt)
      .fold(0.0, (s, a) => s + (a.current ?? 0).abs());
  final cards = accounts.where((a) => a.type == 'credit' && (a.limit ?? 0) > 0);
  final limit = cards.fold(0.0, (s, a) => s + a.limit!);
  final used = cards.fold(0.0, (s, a) => s + (a.current ?? 0).abs());
  return Health(
    savings: withIncome.isEmpty
        ? null
        : withIncome.map((s) => s.savingsRate!).reduce((a, b) => a + b) /
              withIncome.length,
    cushionMonths: accounts.any((a) => a.isCash) && avgSpent > 0
        ? cash / avgSpent
        : null,
    utilization: limit > 0 ? used / limit : null,
    cash: cash,
    debt: debt,
  );
}

/// Things that come back every month at about the same amount
/// (subscriptions, bills): merchant → typical amount.
Map<String, double> recurring(List<Txn> ledger, DateTime now) {
  final by = <String, List<Txn>>{};
  for (final t in ledger) {
    if (t.amount >= 0 || now.difference(t.date).inDays > 125) continue;
    by.putIfAbsent(merchantKey(t.name), () => []).add(t);
  }
  final out = <String, double>{};
  for (final e in by.entries) {
    final l = e.value;
    final months = {for (final t in l) t.date.year * 12 + t.date.month};
    if (months.length < 3 || e.key.isEmpty) continue;
    final amts = l.map((t) => -t.amount).toList()..sort();
    final mid = amts[amts.length ~/ 2];
    if (amts.every((a) => (a - mid).abs() <= max(2, mid * 0.15))) {
      out[l.first.name] = mid;
    }
  }
  return out;
}
