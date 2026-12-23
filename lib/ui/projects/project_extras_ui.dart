import 'package:material_ui/material_ui.dart';

import '../../core/dates.dart';
import '../../data/project_extras.dart';
import '../../platform/links.dart';
import '../store_scope.dart';

/// Asks for a research link / finding. Returns (title, url, note).
Future<(String, String, String)?> askResearch(BuildContext context) {
  final title = TextEditingController();
  final url = TextEditingController();
  final note = TextEditingController();
  return showDialog<(String, String, String)>(
    context: context,
    builder: (d) => AlertDialog(
      title: const Text('Add research'),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              key: const ValueKey('research-title'),
              controller: title,
              autofocus: true,
              textCapitalization: TextCapitalization.sentences,
              decoration: const InputDecoration(
                labelText: 'What is it?',
                hintText: 'Best primer for PLA',
              ),
            ),
            TextField(
              key: const ValueKey('research-url'),
              controller: url,
              keyboardType: TextInputType.url,
              decoration: const InputDecoration(
                labelText: 'Link (optional)',
                hintText: 'https://…',
              ),
            ),
            TextField(
              controller: note,
              minLines: 1,
              maxLines: 4,
              textCapitalization: TextCapitalization.sentences,
              decoration: const InputDecoration(
                labelText: 'What you found (optional)',
              ),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(d),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: () {
            if (title.text.trim().isEmpty && url.text.trim().isEmpty) return;
            Navigator.pop(d, (title.text, url.text, note.text));
          },
          child: const Text('Add'),
        ),
      ],
    ),
  );
}

/// Asks for a cost. Returns (label, amount).
Future<(String, double)?> askExpense(BuildContext context) {
  final label = TextEditingController();
  final amount = TextEditingController();
  return showDialog<(String, double)>(
    context: context,
    builder: (d) => AlertDialog(
      title: const Text('Add a cost'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          TextField(
            key: const ValueKey('expense-label'),
            controller: label,
            autofocus: true,
            textCapitalization: TextCapitalization.sentences,
            decoration: const InputDecoration(
              labelText: 'For',
              hintText: 'Paint, parts, a class…',
            ),
          ),
          TextField(
            key: const ValueKey('expense-amount'),
            controller: amount,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            decoration: const InputDecoration(
              labelText: 'Amount',
              prefixText: '\$',
            ),
          ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(d),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: () {
            final a = double.tryParse(
              amount.text.replaceAll(RegExp(r'[^0-9.]'), ''),
            );
            if (label.text.trim().isEmpty || a == null) return;
            Navigator.pop(d, (label.text, a));
          },
          child: const Text('Add'),
        ),
      ],
    ),
  );
}

/// Asks for a progress update.
Future<String?> askLog(BuildContext context) {
  final c = TextEditingController();
  return showDialog<String>(
    context: context,
    builder: (d) => AlertDialog(
      title: const Text('Progress update'),
      content: TextField(
        key: const ValueKey('log-text'),
        controller: c,
        autofocus: true,
        minLines: 2,
        maxLines: 5,
        textCapitalization: TextCapitalization.sentences,
        decoration: const InputDecoration(
          hintText: 'What did you get done? What did you learn?',
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(d),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: () {
            if (c.text.trim().isEmpty) return;
            Navigator.pop(d, c.text);
          },
          child: const Text('Add'),
        ),
      ],
    ),
  );
}

Future<void> addResearchTo(BuildContext context, int listId) async {
  final x = ProjectExtras(StoreScope.read(context), listId);
  final r = await askResearch(context);
  if (r != null) await x.addResearch(r.$1, url: r.$2, note: r.$3);
}

Future<void> addExpenseTo(BuildContext context, int listId) async {
  final x = ProjectExtras(StoreScope.read(context), listId);
  final r = await askExpense(context);
  if (r != null) await x.addExpense(r.$1, r.$2);
}

Future<void> addLogTo(BuildContext context, int listId) async {
  final x = ProjectExtras(StoreScope.read(context), listId);
  final r = await askLog(context);
  if (r != null) await x.addLog(r);
}

Widget _addRow(
  BuildContext context,
  String label,
  VoidCallback onTap, {
  Key? key,
}) {
  final scheme = Theme.of(context).colorScheme;
  return Padding(
    padding: const EdgeInsets.fromLTRB(8, 0, 16, 0),
    child: Align(
      alignment: Alignment.centerLeft,
      child: TextButton.icon(
        key: key,
        onPressed: onTap,
        icon: Icon(Icons.add_rounded, color: scheme.primary),
        label: Text(label),
      ),
    ),
  );
}

/// Research: links and findings, tick when looked into.
class ResearchSliver extends StatelessWidget {
  const ResearchSliver({super.key, required this.listId});
  final int listId;

  @override
  Widget build(BuildContext context) {
    final x = ProjectExtras(StoreScope.of(context), listId);
    final scheme = Theme.of(context).colorScheme;
    final items = x.research;
    return SliverList.list(
      children: [
        for (final r in items)
          ListTile(
            key: ValueKey('research-${r.id}'),
            contentPadding: const EdgeInsets.only(left: 12, right: 4),
            leading: Checkbox(
              value: r.done,
              shape: const CircleBorder(),
              onChanged: (_) => x.toggleResearch(r.id),
            ),
            title: Text(
              r.title,
              style: TextStyle(
                fontWeight: FontWeight.w600,
                decoration: r.done ? TextDecoration.lineThrough : null,
                color: r.done ? scheme.onSurfaceVariant : null,
              ),
            ),
            subtitle: r.note.isEmpty && r.url.isEmpty
                ? null
                : Text(
                    [
                      if (r.note.isNotEmpty) r.note,
                      if (r.url.isNotEmpty) Uri.tryParse(r.url)?.host ?? r.url,
                    ].join('\n'),
                    maxLines: 3,
                    overflow: TextOverflow.ellipsis,
                  ),
            onTap: r.url.isEmpty
                ? null
                : () {
                    final u = Uri.tryParse(
                      r.url.contains('://') ? r.url : 'https://${r.url}',
                    );
                    if (u != null) Links.open(u);
                  },
            trailing: IconButton(
              tooltip: 'Remove',
              icon: const Icon(Icons.close_rounded, size: 18),
              onPressed: () => x.removeResearch(r.id),
            ),
          ),
        _addRow(
          context,
          'Add a link or finding',
          () => addResearchTo(context, listId),
          key: const ValueKey('add-research'),
        ),
      ],
    );
  }
}

/// Budget: costs with a running total against an optional cap.
class BudgetSliver extends StatelessWidget {
  const BudgetSliver({super.key, required this.listId, required this.color});
  final int listId;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final x = ProjectExtras(StoreScope.of(context), listId);
    final scheme = Theme.of(context).colorScheme;
    final items = x.expenses;
    final t = budgetTotals(items, x.cap);
    final cap = t.cap;
    final over = cap != null && t.planned > cap;
    return SliverList.list(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 6, 16, 4),
          child: Container(
            key: const ValueKey('budget-total'),
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: color.withValues(alpha: 0.1),
              borderRadius: BorderRadius.circular(18),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Text(
                      money(t.planned),
                      style: const TextStyle(
                        fontSize: 22,
                        fontWeight: FontWeight.w900,
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        cap == null
                            ? 'planned · ${money(t.paid)} paid'
                            : 'of ${money(cap)} · ${money(t.paid)} paid',
                        style: TextStyle(color: scheme.onSurfaceVariant),
                      ),
                    ),
                    TextButton(
                      onPressed: () async {
                        final c = TextEditingController(
                          text: cap == null ? '' : cap.toStringAsFixed(0),
                        );
                        final v = await showDialog<String>(
                          context: context,
                          builder: (d) => AlertDialog(
                            title: const Text('Budget'),
                            content: TextField(
                              controller: c,
                              autofocus: true,
                              keyboardType:
                                  const TextInputType.numberWithOptions(
                                    decimal: true,
                                  ),
                              decoration: const InputDecoration(
                                prefixText: '\$',
                                hintText: 'No limit',
                              ),
                            ),
                            actions: [
                              TextButton(
                                onPressed: () => Navigator.pop(d),
                                child: const Text('Cancel'),
                              ),
                              FilledButton(
                                onPressed: () => Navigator.pop(d, c.text),
                                child: const Text('Save'),
                              ),
                            ],
                          ),
                        );
                        if (v != null) {
                          await x.setCap(double.tryParse(v.trim()));
                        }
                      },
                      child: Text(cap == null ? 'Set budget' : 'Change'),
                    ),
                  ],
                ),
                if (cap != null && cap > 0) ...[
                  const SizedBox(height: 8),
                  ClipRRect(
                    borderRadius: BorderRadius.circular(6),
                    child: LinearProgressIndicator(
                      value: (t.planned / cap).clamp(0, 1),
                      minHeight: 8,
                      color: over ? scheme.error : color,
                      backgroundColor: color.withValues(alpha: 0.15),
                    ),
                  ),
                  if (over)
                    Padding(
                      padding: const EdgeInsets.only(top: 6),
                      child: Text(
                        '${money(t.planned - cap)} over',
                        style: TextStyle(
                          color: scheme.error,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                ],
              ],
            ),
          ),
        ),
        for (final e in items)
          ListTile(
            key: ValueKey('expense-${e.id}'),
            contentPadding: const EdgeInsets.only(left: 12, right: 4),
            leading: Checkbox(
              value: e.paid,
              shape: const CircleBorder(),
              onChanged: (_) => x.togglePaid(e.id),
            ),
            title: Text(e.label),
            subtitle: e.paid ? const Text('Paid') : null,
            trailing: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  money(e.amount),
                  style: const TextStyle(fontWeight: FontWeight.w700),
                ),
                IconButton(
                  tooltip: 'Remove',
                  icon: const Icon(Icons.close_rounded, size: 18),
                  onPressed: () => x.removeExpense(e.id),
                ),
              ],
            ),
          ),
        _addRow(
          context,
          'Add a cost',
          () => addExpenseTo(context, listId),
          key: const ValueKey('add-expense'),
        ),
      ],
    );
  }
}

/// Progress log: dated updates, newest first.
class LogSliver extends StatelessWidget {
  const LogSliver({super.key, required this.listId, required this.color});
  final int listId;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final store = StoreScope.of(context);
    final x = ProjectExtras(store, listId);
    final scheme = Theme.of(context).colorScheme;
    final items = x.log;
    return SliverList.list(
      children: [
        _addRow(
          context,
          'Add an update',
          () => addLogTo(context, listId),
          key: const ValueKey('add-log'),
        ),
        for (final e in items)
          Padding(
            key: ValueKey('log-${e.id}'),
            padding: const EdgeInsets.fromLTRB(24, 0, 8, 0),
            child: IntrinsicHeight(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  // A small timeline.
                  Column(
                    children: [
                      const SizedBox(height: 6),
                      Container(
                        width: 10,
                        height: 10,
                        decoration: BoxDecoration(
                          color: color,
                          shape: BoxShape.circle,
                        ),
                      ),
                      Expanded(
                        child: Container(
                          width: 2,
                          color: color.withValues(alpha: 0.3),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Padding(
                      padding: const EdgeInsets.only(bottom: 14),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            relativeDay(e.at, store.now),
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w700,
                              color: scheme.onSurfaceVariant,
                            ),
                          ),
                          Text(e.text),
                        ],
                      ),
                    ),
                  ),
                  IconButton(
                    tooltip: 'Remove',
                    visualDensity: VisualDensity.compact,
                    icon: const Icon(Icons.close_rounded, size: 16),
                    onPressed: () => x.removeLog(e.id),
                  ),
                ],
              ),
            ),
          ),
      ],
    );
  }
}
