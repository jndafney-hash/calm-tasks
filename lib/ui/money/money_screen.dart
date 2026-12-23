import 'dart:io';

import 'package:material_ui/material_ui.dart';

import '../../core/money.dart';
import '../../data/money_store.dart';
import '../../data/shopping_list.dart';
import '../tools/shopping_screen.dart';
import '../../platform/note_lock.dart';
import '../../platform/plaid_connect.dart';
import '../settings/test_run_link.dart';
import '../store_scope.dart';
import '../widgets/bubble_card.dart';
import '../widgets/copy_text.dart';
import 'money_setup.dart';

const moneyGreen = Color(0xFF2E9E5B);
const moneyRed = Color(0xFFD9534F);

/// "$1,234" / "-$12.50" (cents only when there are any).
String cash(double v, {bool sign = false}) {
  final neg = v < 0;
  final a = v.abs();
  final whole = a.truncate();
  final cents = ((a - whole) * 100).round();
  final s = whole.toString().replaceAllMapped(
    RegExp(r'\B(?=(\d{3})+(?!\d))'),
    (_) => ',',
  );
  final body = cents == 0 ? '\$$s' : '\$$s.${cents.toString().padLeft(2, '0')}';
  return neg ? '-$body' : (sign && v > 0 ? '+$body' : body);
}

const _months = [
  'January',
  'February',
  'March',
  'April',
  'May',
  'June',
  'July',
  'August',
  'September',
  'October',
  'November',
  'December',
];

/// Money: Financial Health first, then the ledger and your accounts.
class MoneyScreen extends StatefulWidget {
  const MoneyScreen({super.key, this.tab = 0});
  final int tab;

  static Route<void> route({int tab = 0}) =>
      MaterialPageRoute(builder: (_) => MoneyScreen(tab: tab));

  /// Opens Money, asking for the phone's lock first if you turned that on.
  static Future<void> open(BuildContext context) async {
    final m = MoneyStore.of(StoreScope.read(context));
    if (m.locked &&
        !await NoteLock.instance.unlock(context, reason: 'Open Money')) {
      return;
    }
    if (context.mounted) await Navigator.of(context).push(route());
  }

  @override
  State<MoneyScreen> createState() => _MoneyScreenState();
}

class _MoneyScreenState extends State<MoneyScreen> {
  late int _tab = widget.tab;
  late final MoneyStore _m = MoneyStore.of(StoreScope.read(context));

  @override
  void initState() {
    super.initState();
    _m.sync();
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: _m,
      builder: (context, _) => Scaffold(
        appBar: AppBar(
          title: const Text('Money'),
          actions: [
            if (_m.connected)
              IconButton(
                key: const ValueKey('money-sync'),
                tooltip: 'Update from your banks',
                onPressed: _m.busy ? null : () => _m.sync(force: true),
                icon: _m.busy
                    ? const SizedBox(
                        width: 20,
                        height: 20,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Icon(Icons.sync_rounded),
              ),
            IconButton(
              key: const ValueKey('money-setup'),
              tooltip: 'Banks and settings',
              onPressed: () =>
                  Navigator.of(context).push(MoneySetupScreen.route()),
              icon: const Icon(Icons.settings_outlined),
            ),
          ],
          bottom: PreferredSize(
            preferredSize: const Size.fromHeight(56),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 10),
              child: SegmentedButton<int>(
                key: const ValueKey('money-tab'),
                showSelectedIcon: false,
                segments: const [
                  ButtonSegment(
                    value: 0,
                    label: Text('Health', key: ValueKey('money-tab-health')),
                  ),
                  ButtonSegment(
                    value: 1,
                    label: Text('Ledger', key: ValueKey('money-tab-ledger')),
                  ),
                  ButtonSegment(
                    value: 2,
                    label: Text(
                      'Accounts',
                      key: ValueKey('money-tab-accounts'),
                    ),
                  ),
                ],
                selected: {_tab},
                onSelectionChanged: (s) => setState(() => _tab = s.first),
              ),
            ),
          ),
        ),
        floatingActionButton: _tab == 1
            ? FloatingActionButton.extended(
                key: const ValueKey('money-add'),
                shape: const StadiumBorder(),
                onPressed: () => editTxn(context, null),
                icon: const Icon(Icons.add_rounded),
                label: const Text('Add'),
              )
            : null,
        body: RefreshIndicator(
          onRefresh: () => _m.sync(force: true),
          child: switch (_tab) {
            1 => const _Ledger(),
            2 => const _Accounts(),
            _ => const _HealthPage(),
          },
        ),
      ),
    );
  }
}

/// Connect, or what went wrong last time.
class _Banner extends StatelessWidget {
  const _Banner();

  @override
  Widget build(BuildContext context) {
    final m = MoneyStore.of(StoreScope.of(context));
    final scheme = Theme.of(context).colorScheme;
    if (!m.connected) {
      return BubbleCard(
        tint: moneyGreen,
        child: ListTile(
          key: const ValueKey('money-connect'),
          leading: const Icon(Icons.account_balance_rounded, color: moneyGreen),
          title: const Text('Connect your bank'),
          subtitle: const Text(
            'Through your own private server. Until then, add things by '
            'hand in the Ledger.',
          ),
          onTap: () => Navigator.of(context).push(MoneySetupScreen.route()),
        ),
      );
    }
    if (m.error == null) return const SizedBox.shrink();
    return BubbleCard(
      tint: scheme.error,
      child: ListTile(
        leading: Icon(Icons.error_outline_rounded, color: scheme.error),
        title: Text(m.error!),
        subtitle: const Text('Tap to see your banks'),
        onTap: () => Navigator.of(context).push(MoneySetupScreen.route()),
      ),
    );
  }
}

// ------------------------------------------------------------- Health

class _HealthPage extends StatelessWidget {
  const _HealthPage();

  @override
  Widget build(BuildContext context) {
    final store = StoreScope.of(context);
    final m = MoneyStore.of(store);
    final now = store.now;
    final text = Theme.of(context).textTheme;
    final scheme = Theme.of(context).colorScheme;
    final ledger = m.ledger;
    final month = monthSums(ledger, now.year, now.month);
    final h = healthOf(ledger, m.accounts, now);
    final bills = recurring(ledger, now);
    final debts = m.accounts.where((a) => a.isDebt).toList();
    final scores = m.scores;
    Widget gap() => const SizedBox(height: 14);
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 40),
      children: [
        const _Banner(),
        gap(),
        // Score ring.
        BubbleCard(
          tint: moneyGreen,
          child: Padding(
            padding: const EdgeInsets.all(18),
            child: Row(
              children: [
                _Ring(
                  value: (h.score ?? 0) / 100,
                  label: h.score?.toString() ?? '–',
                ),
                const SizedBox(width: 18),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('Financial health', style: text.titleMedium),
                      const SizedBox(height: 4),
                      Text(
                        h.score == null
                            ? 'Connect a bank or add a month of income and '
                                  'spending to see it.'
                            : h.score! >= 75
                            ? 'Looking strong. Keep the cushion growing.'
                            : h.score! >= 50
                            ? 'Steady. One thing below would lift it.'
                            : 'Tight right now. Start with the first tip below.',
                        style: TextStyle(color: scheme.onSurfaceVariant),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
        gap(),
        Text('${_months[now.month - 1]} so far', style: text.titleSmall),
        const SizedBox(height: 8),
        Row(
          children: [
            _Stat('In', cash(month.income), moneyGreen),
            const SizedBox(width: 8),
            _Stat('Out', cash(month.spent), moneyRed),
            const SizedBox(width: 8),
            _Stat(
              'Left',
              cash(month.net, sign: true),
              month.net >= 0 ? moneyGreen : moneyRed,
            ),
          ],
        ),
        if (month.byCat.isNotEmpty) ...[
          gap(),
          Text('Where it went', style: text.titleSmall),
          const SizedBox(height: 8),
          for (final e in month.byCat.entries.take(8))
            _CatBar(cat: e.key, value: e.value, of: month.spent),
        ],
        gap(),
        Text('Checkup', style: text.titleSmall),
        const SizedBox(height: 8),
        _Gauge(
          key: const ValueKey('gauge-savings'),
          icon: Icons.savings_outlined,
          title: 'Saving',
          value: h.savings == null ? null : (h.savings! / 0.2).clamp(0, 1),
          reading: h.savings == null
              ? 'No income seen yet'
              : '${(h.savings! * 100).round()}% of income kept (3 months)',
          tip: 'Aim for 20%. Even 5% a month adds up.',
        ),
        _Gauge(
          key: const ValueKey('gauge-cushion'),
          icon: Icons.bed_outlined,
          title: 'Cushion',
          value: h.cushionMonths == null
              ? null
              : (h.cushionMonths! / 3).clamp(0, 1),
          reading: h.cushionMonths == null
              ? 'Needs a checking or savings account'
              : '${h.cushionMonths!.toStringAsFixed(1)} months of spending '
                    'in cash (${cash(h.cash)})',
          tip: 'Three months of spending is a comfortable emergency fund.',
        ),
        _Gauge(
          key: const ValueKey('gauge-cards'),
          icon: Icons.credit_card_rounded,
          title: 'Card use',
          value: h.utilization == null
              ? null
              : (1 - (h.utilization! - 0.1) / 0.5).clamp(0, 1),
          reading: h.utilization == null
              ? 'No credit cards connected'
              : '${(h.utilization! * 100).round()}% of your limits used',
          tip: 'Under 30% helps your credit score; under 10% is best.',
        ),
        if (debts.isNotEmpty) ...[
          gap(),
          Text('Debts · ${cash(h.debt)}', style: text.titleSmall),
          const SizedBox(height: 6),
          for (final d
              in debts..sort((a, b) => (b.apr ?? 0).compareTo(a.apr ?? 0)))
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: const Icon(Icons.trending_down_rounded, color: moneyRed),
              title: Text('${d.name}${d.mask.isEmpty ? '' : ' ··${d.mask}'}'),
              subtitle: Text(
                [
                  if (d.apr != null) '${d.apr!.toStringAsFixed(1)}% APR',
                  if (d.minimum != null) 'min ${cash(d.minimum!)}',
                  if (d.due != null) 'due ${d.due!.month}/${d.due!.day}',
                ].join(' · '),
              ),
              trailing: Text(
                cash((d.current ?? 0).abs()),
                style: const TextStyle(fontWeight: FontWeight.w700),
              ),
            ),
          if (debts.length > 1)
            Text(
              'Highest interest first: paying that one down saves the most.',
              style: TextStyle(color: scheme.onSurfaceVariant, fontSize: 12.5),
            ),
        ],
        if (bills.isNotEmpty) ...[
          gap(),
          Text(
            'Every month · ${cash(bills.values.fold(0.0, (a, b) => a + b))}',
            style: text.titleSmall,
          ),
          const SizedBox(height: 6),
          for (final e in bills.entries)
            ListTile(
              dense: true,
              contentPadding: EdgeInsets.zero,
              leading: const Icon(Icons.autorenew_rounded),
              title: Text(e.key),
              trailing: Text(cash(e.value)),
            ),
        ],
        ...() {
          // Your shopping list, priced from the listings you picked.
          final shop = ShoppingList.of(store);
          final priced = [
            for (final i in shop.items)
              if (!i.done && i.offer?.price != null) i,
          ];
          if (priced.isEmpty) return const <Widget>[];
          final total = priced.fold(
            0.0,
            (s, i) => s + i.offer!.price! * (i.qty < 1 ? 1 : i.qty),
          );
          return [
            gap(),
            BubbleCard(
              tint: const Color(0xFF0071DC),
              child: ListTile(
                key: const ValueKey('money-shopping'),
                leading: const Icon(Icons.shopping_basket_outlined),
                title: Text('Shopping list · about ${cash(total)}'),
                subtitle: Text(
                  '${priced.length} priced item${priced.length == 1 ? '' : 's'}'
                  '${month.income > 0 ? ' · ${cash(month.net)} left this month' : ''}',
                ),
                onTap: () => Navigator.of(context).push(ShoppingScreen.route()),
              ),
            ),
          ];
        }(),
        gap(),
        BubbleCard(
          child: ListTile(
            key: const ValueKey('money-score'),
            leading: const Icon(Icons.speed_rounded),
            title: Text(
              scores.isEmpty
                  ? 'Credit score'
                  : 'Credit score · ${scores.last.$2}',
            ),
            subtitle: Text(
              scores.isEmpty
                  ? 'No free service shares it with apps: note it from your '
                        'card’s app or Credit Karma.'
                  : scores.length > 1
                  ? '${scores.last.$2 - scores[scores.length - 2].$2 >= 0 ? '▲' : '▼'} '
                        '${(scores.last.$2 - scores[scores.length - 2].$2).abs()} '
                        'since ${scores[scores.length - 2].$1.month}/${scores[scores.length - 2].$1.day}'
                  : 'Noted ${scores.last.$1.month}/${scores.last.$1.day}',
            ),
            trailing: const Icon(Icons.add_rounded),
            onTap: () => _noteScore(context, m),
          ),
        ),
        TestRunLink(page: 'Money'),
      ],
    );
  }

  Future<void> _noteScore(BuildContext context, MoneyStore m) async {
    final c = TextEditingController();
    final v = await showDialog<int>(
      context: context,
      builder: (d) => AlertDialog(
        title: const Text('Your credit score'),
        content: TextField(
          key: const ValueKey('score-text'),
          controller: c,
          autofocus: true,
          keyboardType: TextInputType.number,
          decoration: const InputDecoration(hintText: '300–850'),
        ),
        actions: [
          FilledButton(
            key: const ValueKey('score-save'),
            onPressed: () => Navigator.pop(d, int.tryParse(c.text.trim())),
            child: const Text('Save'),
          ),
        ],
      ),
    );
    Future<void>.delayed(const Duration(seconds: 1), c.dispose);
    if (v != null && v >= 300 && v <= 850) await m.addScore(v);
  }
}

/// The score as a ring that fills once.
class _Ring extends StatelessWidget {
  const _Ring({required this.value, required this.label});
  final double value;
  final String label;

  @override
  Widget build(BuildContext context) => TweenAnimationBuilder<double>(
    tween: Tween(begin: 0, end: value),
    duration: const Duration(milliseconds: 900),
    curve: Curves.easeOutCubic,
    builder: (context, v, _) => SizedBox(
      width: 78,
      height: 78,
      child: Stack(
        alignment: Alignment.center,
        children: [
          SizedBox.expand(
            child: CircularProgressIndicator(
              value: v,
              strokeWidth: 9,
              strokeCap: StrokeCap.round,
              backgroundColor: moneyGreen.withValues(alpha: 0.15),
              color: Color.lerp(moneyRed, moneyGreen, v),
            ),
          ),
          Text(
            label,
            key: const ValueKey('money-score-value'),
            style: const TextStyle(fontSize: 24, fontWeight: FontWeight.w800),
          ),
        ],
      ),
    ),
  );
}

class _Stat extends StatelessWidget {
  const _Stat(this.label, this.value, this.color);
  final String label;
  final String value;
  final Color color;

  @override
  Widget build(BuildContext context) => Expanded(
    child: BubbleCard(
      tint: color,
      strength: 0.5,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              label,
              style: TextStyle(color: color, fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 2),
            FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(
                value,
                key: ValueKey('money-stat-$label'),
                style: const TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ),
          ],
        ),
      ),
    ),
  );
}

class _CatBar extends StatelessWidget {
  const _CatBar({required this.cat, required this.value, required this.of});
  final MoneyCat cat;
  final double value;
  final double of;

  @override
  Widget build(BuildContext context) {
    final c = Color(cat.color);
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Row(
        children: [
          SizedBox(
            width: 110,
            child: Text(cat.label, overflow: TextOverflow.ellipsis),
          ),
          Expanded(
            child: TweenAnimationBuilder<double>(
              tween: Tween(begin: 0, end: of <= 0 ? 0 : value / of),
              duration: const Duration(milliseconds: 700),
              curve: Curves.easeOutCubic,
              builder: (context, v, _) => ClipRRect(
                borderRadius: BorderRadius.circular(6),
                child: LinearProgressIndicator(
                  value: v,
                  minHeight: 10,
                  color: c,
                  backgroundColor: c.withValues(alpha: 0.12),
                ),
              ),
            ),
          ),
          const SizedBox(width: 8),
          SizedBox(
            width: 72,
            child: Text(cash(value), textAlign: TextAlign.end),
          ),
        ],
      ),
    );
  }
}

class _Gauge extends StatelessWidget {
  const _Gauge({
    super.key,
    required this.icon,
    required this.title,
    required this.value,
    required this.reading,
    required this.tip,
  });
  final IconData icon;
  final String title;
  final double? value;
  final String reading;
  final String tip;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final v = value;
    final c = v == null ? scheme.outline : Color.lerp(moneyRed, moneyGreen, v)!;
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: BubbleCard(
        tint: c,
        strength: 0.4,
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(icon, color: c),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: const TextStyle(fontWeight: FontWeight.w700),
                    ),
                    Text(reading),
                    if (v != null && v < 0.9)
                      Text(
                        tip,
                        style: TextStyle(
                          color: scheme.onSurfaceVariant,
                          fontSize: 12.5,
                        ),
                      ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// ------------------------------------------------------------- Ledger

class _Ledger extends StatefulWidget {
  const _Ledger();

  @override
  State<_Ledger> createState() => _LedgerState();
}

class _LedgerState extends State<_Ledger> {
  late DateTime _month = () {
    final n = StoreScope.read(context).now;
    return DateTime(n.year, n.month);
  }();

  /// null = both, true = income, false = spending.
  bool? _side;
  String _q = '';

  @override
  Widget build(BuildContext context) {
    final m = MoneyStore.of(StoreScope.of(context));
    final scheme = Theme.of(context).colorScheme;
    final rows = [
      for (final t in m.ledger)
        if (t.date.year == _month.year &&
            t.date.month == _month.month &&
            (_side == null || (_side! ? t.earned > 0 : t.spent > 0)) &&
            (_q.isEmpty ||
                t.name.toLowerCase().contains(_q) ||
                t.note.toLowerCase().contains(_q) ||
                t.category.label.toLowerCase().contains(_q)))
          t,
    ];
    final sums = monthSums(m.ledger, _month.year, _month.month);
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 96),
      children: [
        Row(
          children: [
            IconButton(
              key: const ValueKey('ledger-prev'),
              onPressed: () => setState(
                () => _month = DateTime(_month.year, _month.month - 1),
              ),
              icon: const Icon(Icons.chevron_left_rounded),
            ),
            Expanded(
              child: Text(
                '${_months[_month.month - 1]} ${_month.year}',
                textAlign: TextAlign.center,
                style: Theme.of(context).textTheme.titleMedium,
              ),
            ),
            IconButton(
              key: const ValueKey('ledger-next'),
              onPressed: () => setState(
                () => _month = DateTime(_month.year, _month.month + 1),
              ),
              icon: const Icon(Icons.chevron_right_rounded),
            ),
          ],
        ),
        Wrap(
          spacing: 6,
          children: [
            for (final (v, label) in [
              (null, 'All'),
              (true, 'Income · ${cash(sums.income)}'),
              (false, 'Spending · ${cash(sums.spent)}'),
            ])
              ChoiceChip(
                key: ValueKey('ledger-side-$v'),
                shape: const StadiumBorder(),
                showCheckmark: false,
                label: Text(label),
                selected: _side == v,
                onSelected: (_) => setState(() => _side = v),
              ),
          ],
        ),
        const SizedBox(height: 8),
        TextField(
          key: const ValueKey('ledger-search'),
          decoration: const InputDecoration(
            hintText: 'Search the ledger',
            prefixIcon: Icon(Icons.search_rounded),
          ),
          onChanged: (v) => setState(() => _q = v.trim().toLowerCase()),
        ),
        const SizedBox(height: 8),
        if (rows.isEmpty)
          Padding(
            padding: const EdgeInsets.all(32),
            child: Text(
              'Nothing here yet. Tap Add to note cash, Venmo or anything '
              'your bank doesn’t show.',
              textAlign: TextAlign.center,
              style: TextStyle(color: scheme.onSurfaceVariant),
            ),
          ),
        for (final (i, t) in rows.indexed) ...[
          if (i == 0 || rows[i - 1].date.day != t.date.day)
            Padding(
              padding: const EdgeInsets.only(top: 10, bottom: 4),
              child: Text(
                '${_months[t.date.month - 1].substring(0, 3)} ${t.date.day}',
                style: TextStyle(
                  fontWeight: FontWeight.w700,
                  color: scheme.onSurfaceVariant,
                ),
              ),
            ),
          TxnRow(txn: t),
        ],
      ],
    );
  }
}

class TxnRow extends StatelessWidget {
  const TxnRow({super.key, required this.txn});
  final Txn txn;

  @override
  Widget build(BuildContext context) {
    final t = txn;
    final c = Color(t.category.color);
    final scheme = Theme.of(context).colorScheme;
    return InkWell(
      key: ValueKey('txn-${t.id}'),
      borderRadius: BorderRadius.circular(14),
      onTap: () => editTxn(context, t),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 6),
        child: Row(
          children: [
            CircleAvatar(
              radius: 18,
              backgroundColor: c.withValues(alpha: 0.16),
              child: Text(
                t.name.isEmpty ? '?' : t.name.characters.first.toUpperCase(),
                style: TextStyle(color: c, fontWeight: FontWeight.w800),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(t.name, maxLines: 1, overflow: TextOverflow.ellipsis),
                  Text(
                    [
                      t.category.label,
                      if (t.pending) 'pending',
                      if (t.manual) 'added by you',
                      if (t.note.isNotEmpty) t.note,
                    ].join(' · '),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 12.5,
                      color: scheme.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
            ),
            Text(
              cash(t.amount, sign: true),
              style: TextStyle(
                fontWeight: FontWeight.w700,
                color: t.amount > 0 ? moneyGreen : null,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Add ([t] null) or change a ledger line: every field, the category
/// (just this one, or always for this merchant), a note.
Future<void> editTxn(BuildContext context, Txn? t) async {
  final m = MoneyStore.of(StoreScope.read(context));
  final now = StoreScope.read(context).now;
  final name = TextEditingController(text: t?.name ?? '');
  final amount = TextEditingController(
    text: t == null ? '' : t.amount.abs().toStringAsFixed(2),
  );
  final note = TextEditingController(text: t?.note ?? '');
  var incoming = (t?.amount ?? -1) > 0;
  var date = t?.date ?? DateTime(now.year, now.month, now.day);
  MoneyCat? cat = t?.category;
  var always = false;
  final action = await showModalBottomSheet<String>(
    context: context,
    showDragHandle: true,
    isScrollControlled: true,
    builder: (c) => StatefulBuilder(
      builder: (c, set) => Padding(
        padding: EdgeInsets.fromLTRB(
          20,
          0,
          20,
          20 + MediaQuery.viewInsetsOf(c).bottom,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Flexible(
              child: SingleChildScrollView(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    SegmentedButton<bool>(
                      showSelectedIcon: false,
                      segments: const [
                        ButtonSegment(value: false, label: Text('Spent')),
                        ButtonSegment(value: true, label: Text('Got paid')),
                      ],
                      selected: {incoming},
                      onSelectionChanged: (s) => set(() => incoming = s.first),
                    ),
                    const SizedBox(height: 10),
                    TextField(
                      key: const ValueKey('txn-name'),
                      controller: name,
                      textCapitalization: TextCapitalization.words,
                      decoration: const InputDecoration(
                        labelText: 'What / where',
                      ),
                      onChanged: (v) {
                        if (t == null) set(() => cat = null);
                      },
                    ),
                    TextField(
                      key: const ValueKey('txn-amount'),
                      controller: amount,
                      keyboardType: const TextInputType.numberWithOptions(
                        decimal: true,
                      ),
                      decoration: const InputDecoration(
                        labelText: 'Amount',
                        prefixText: '\$',
                      ),
                    ),
                    const SizedBox(height: 6),
                    Row(
                      children: [
                        const Text('Date'),
                        const Spacer(),
                        TextButton(
                          key: const ValueKey('txn-date'),
                          onPressed: () async {
                            final d = await showDatePicker(
                              context: c,
                              initialDate: date,
                              firstDate: DateTime(now.year - 5),
                              lastDate: DateTime(now.year + 1),
                            );
                            if (d != null) set(() => date = d);
                          },
                          child: Text('${date.month}/${date.day}/${date.year}'),
                        ),
                      ],
                    ),
                    const Text('Category'),
                    const SizedBox(height: 6),
                    Wrap(
                      spacing: 6,
                      runSpacing: 6,
                      children: [
                        for (final k in MoneyCat.values)
                          ChoiceChip(
                            key: ValueKey('txn-cat-${k.name}'),
                            shape: const StadiumBorder(),
                            showCheckmark: false,
                            avatar: Icon(
                              Icons.circle,
                              size: 12,
                              color: Color(k.color),
                            ),
                            label: Text(k.label),
                            selected:
                                (cat ??
                                    guessCat(name.text, incoming: incoming)) ==
                                k,
                            onSelected: (_) => set(() => cat = k),
                          ),
                      ],
                    ),
                    if (t != null && !t.manual)
                      SwitchListTile(
                        key: const ValueKey('txn-always'),
                        contentPadding: EdgeInsets.zero,
                        title: Text('Always for “${t.name}”'),
                        subtitle: const Text('Past and future ones too'),
                        value: always,
                        onChanged: (v) => set(() => always = v),
                      ),
                    TextField(
                      key: const ValueKey('txn-note'),
                      controller: note,
                      textCapitalization: TextCapitalization.sentences,
                      decoration: const InputDecoration(labelText: 'Note'),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 10),
            Row(
              children: [
                if (t != null)
                  TextButton.icon(
                    key: const ValueKey('txn-delete'),
                    onPressed: () => Navigator.pop(c, 'delete'),
                    icon: const Icon(Icons.delete_outline_rounded),
                    label: Text(t.manual ? 'Delete' : 'Hide'),
                  ),
                const Spacer(),
                FilledButton(
                  key: const ValueKey('txn-save'),
                  onPressed: () => Navigator.pop(c, 'save'),
                  child: const Text('Save'),
                ),
              ],
            ),
          ],
        ),
      ),
    ),
  );
  final n = name.text.trim(), nt = note.text.trim();
  final a = double.tryParse(
    amount.text.trim().replaceAll(',', '').replaceAll('\$', ''),
  );
  Future<void>.delayed(const Duration(seconds: 1), () {
    name.dispose();
    amount.dispose();
    note.dispose();
  });
  if (action == 'delete' && t != null) return m.delete(t.id);
  if (action != 'save' || n.isEmpty || a == null) return;
  final signed = incoming ? a.abs() : -a.abs();
  if (t == null) {
    await m.addManual(name: n, amount: signed, date: date, cat: cat, note: nt);
    return;
  }
  final changed = n != t.name || signed != t.amount || date != t.date;
  var next = t.copyWith(
    name: n,
    amount: signed,
    date: date,
    note: nt,
    edited: t.edited || (!t.manual && changed),
  );
  if (cat != null && cat != t.category) {
    await m.update(next);
    await m.setCategory(next, cat!, always: always);
  } else {
    await m.update(next);
  }
}

// ------------------------------------------------------------ Accounts

class _Accounts extends StatelessWidget {
  const _Accounts();

  @override
  Widget build(BuildContext context) {
    final m = MoneyStore.of(StoreScope.of(context));
    final text = Theme.of(context).textTheme;
    final groups = [
      ('Cash', m.accounts.where((a) => a.isCash).toList()),
      ('Credit cards', m.accounts.where((a) => a.type == 'credit').toList()),
      ('Loans', m.accounts.where((a) => a.type == 'loan').toList()),
      ('Investments', m.accounts.where((a) => a.type == 'investment').toList()),
    ];
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 40),
      children: [
        const _Banner(),
        if (m.syncedAt != null)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Text(
              'Updated ${m.syncedAt!.month}/${m.syncedAt!.day} '
              '${m.syncedAt!.hour}:${m.syncedAt!.minute.toString().padLeft(2, '0')} · pull down to update',
              style: TextStyle(
                fontSize: 12.5,
                color: Theme.of(context).colorScheme.onSurfaceVariant,
              ),
            ),
          ),
        for (final (label, list) in groups)
          if (list.isNotEmpty) ...[
            const SizedBox(height: 14),
            Text(
              '$label · ${cash(list.fold(0.0, (s, a) => s + (a.current ?? 0)))}',
              style: text.titleSmall,
            ),
            for (final a in list)
              ListTile(
                key: ValueKey('account-${a.id}'),
                contentPadding: EdgeInsets.zero,
                title: Text('${a.name}${a.mask.isEmpty ? '' : ' ··${a.mask}'}'),
                subtitle: Text(
                  [
                    a.bank,
                    if (a.limit != null) 'limit ${cash(a.limit!)}',
                    if (a.available != null && a.isCash)
                      '${cash(a.available!)} available',
                  ].where((s) => s.isNotEmpty).join(' · '),
                ),
                trailing: Text(
                  cash(a.current ?? 0),
                  style: const TextStyle(fontWeight: FontWeight.w700),
                ),
              ),
          ],
        const SizedBox(height: 16),
        if (m.connected)
          OutlinedButton.icon(
            onPressed: () => connectBank(context),
            icon: const Icon(Icons.add_card_rounded),
            label: const Text('Connect another bank'),
          ),
      ],
    );
  }
}

/// Plaid Link: get a link token from your server, sign in to the bank on
/// Plaid's screens, then the server keeps the access. [itemId] = sign in
/// again to a bank that asks for it.
Future<void> connectBank(BuildContext context, {String? itemId}) async {
  final m = MoneyStore.of(StoreScope.read(context));
  final messenger = ScaffoldMessenger.of(context);
  if (Platform.environment.containsKey('FLUTTER_TEST')) return;
  try {
    final token = await m.linkToken(itemId: itemId);
    final r = await openPlaidLink(token);
    if (r == null) return;
    if (itemId != null) {
      await m.sync(force: true);
    } else {
      await m.linked(r.$1, r.$2);
    }
    messenger.showSnackBar(SnackBar(content: Text('${r.$2} connected')));
  } on HttpException catch (e) {
    messenger.showSnackBar(
      SnackBar(content: Text('Your server said: ${e.message}')),
    );
  } catch (e) {
    messenger.showSnackBar(
      const SnackBar(
        content: Text('Couldn’t open Plaid. Check the server address.'),
      ),
    );
  }
}

/// Copies [text] (keys for the server).
Future<void> copyKey(BuildContext context, String text, String what) =>
    copyText(context, text, what: what);
