import 'package:material_ui/material_ui.dart';

import '../../core/dates.dart';
import '../../data/project_extras.dart';
import '../../platform/links.dart';
import '../store_scope.dart';

/// Asks for a research link / finding. Returns (title, url, note).
Future<(String, String, String)?> askResearch(
  BuildContext context, {
  ResearchItem? editing,
}) {
  final title = TextEditingController(text: editing?.title ?? '');
  final url = TextEditingController(text: editing?.url ?? '');
  final note = TextEditingController(text: editing?.note ?? '');
  return showDialog<(String, String, String)>(
    context: context,
    builder: (d) => AlertDialog(
      title: Text(editing == null ? 'Something to look up' : 'Research'),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              key: const ValueKey('research-title'),
              controller: title,
              autofocus: editing == null,
              textCapitalization: TextCapitalization.sentences,
              decoration: const InputDecoration(
                labelText: 'What do you need to look up?',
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
              key: const ValueKey('research-note'),
              controller: note,
              autofocus: editing != null,
              minLines: 1,
              maxLines: null,
              textCapitalization: TextCapitalization.sentences,
              decoration: const InputDecoration(
                labelText: 'What you found (optional)',
                hintText: 'The answer, a price, a part number…',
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
          child: Text(editing == null ? 'Add' : 'Save'),
        ),
      ],
    ),
  );
}

/// A web search for [q], to look something up.
Uri searchUri(String q) =>
    Uri.https('www.google.com', '/search', {'q': q.trim()});

/// What a simple list asks for, per kind.
({
  String title,
  String text,
  String textHint,
  String detail,
  String detailHint,
  String add,
  IconData icon,
})
entryWords(String kind) => switch (kind) {
  'contacts' => (
    title: 'Contact',
    text: 'Name',
    textHint: 'Mike the electrician',
    detail: 'Phone, email or link',
    detailHint: '555-0123',
    add: 'Add a contact',
    icon: Icons.person_outline_rounded,
  ),
  'specs' => (
    title: 'Spec or measurement',
    text: 'What',
    textHint: 'Wall width, paint color…',
    detail: 'Value',
    detailHint: '112 in · SW 7015',
    add: 'Add a spec or measurement',
    icon: Icons.straighten_rounded,
  ),
  _ => (
    title: 'Idea',
    text: 'Idea',
    textHint: 'Built-in shelf by the window',
    detail: 'More about it (optional)',
    detailHint: '',
    add: 'Add an idea',
    icon: Icons.lightbulb_outline_rounded,
  ),
};

/// Asks for a simple list entry. Returns (text, detail).
Future<(String, String)?> askEntry(
  BuildContext context,
  String kind, {
  ProjectEntry? editing,
}) {
  final w = entryWords(kind);
  final text = TextEditingController(text: editing?.text ?? '');
  final detail = TextEditingController(text: editing?.detail ?? '');
  return showDialog<(String, String)>(
    context: context,
    builder: (d) => AlertDialog(
      title: Text(w.title),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              key: const ValueKey('entry-text'),
              controller: text,
              autofocus: true,
              minLines: 1,
              maxLines: null,
              textCapitalization: TextCapitalization.sentences,
              decoration: InputDecoration(
                labelText: w.text,
                hintText: w.textHint,
              ),
            ),
            TextField(
              key: const ValueKey('entry-detail'),
              controller: detail,
              minLines: 1,
              maxLines: null,
              keyboardType: kind == 'contacts'
                  ? TextInputType.emailAddress
                  : TextInputType.text,
              textCapitalization: kind == 'contacts'
                  ? TextCapitalization.none
                  : TextCapitalization.sentences,
              decoration: InputDecoration(
                labelText: w.detail,
                hintText: w.detailHint.isEmpty ? null : w.detailHint,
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
          key: const ValueKey('entry-save'),
          onPressed: () {
            if (text.text.trim().isEmpty && detail.text.trim().isEmpty) {
              return;
            }
            Navigator.pop(d, (text.text, detail.text));
          },
          child: Text(editing == null ? 'Add' : 'Save'),
        ),
      ],
    ),
  );
}

Future<void> addEntryTo(BuildContext context, int listId, String kind) async {
  final x = ProjectExtras(StoreScope.read(context), listId);
  final r = await askEntry(context, kind);
  if (r != null) await x.addEntry(kind, r.$1, detail: r.$2);
}

/// Where a contact's detail goes: a call, an email or a web page.
Uri? contactUri(String detail) {
  final d = detail.trim();
  if (d.isEmpty) return null;
  if (RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$').hasMatch(d)) {
    return Uri(scheme: 'mailto', path: d);
  }
  final digits = d.replaceAll(RegExp(r'[^0-9+]'), '');
  if (digits.length >= 7 && RegExp(r'^[0-9+()\-.\s]+$').hasMatch(d)) {
    return Uri(scheme: 'tel', path: digits);
  }
  if (d.contains('.') && !d.contains(' ')) {
    return Uri.tryParse(d.contains('://') ? d : 'https://$d');
  }
  return null;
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
    // Still to look up first, then what you found.
    final items = [
      ...x.research.where((r) => !r.done),
      ...x.research.where((r) => r.done),
    ];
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
            // Tap to write what you found (or fix it).
            onTap: () async {
              final e = await askResearch(context, editing: r);
              if (e != null) {
                await x.updateResearch(
                  r.id,
                  title: e.$1,
                  url: e.$2,
                  note: e.$3,
                );
              }
            },
            trailing: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (r.url.isNotEmpty)
                  IconButton(
                    tooltip: 'Open link',
                    icon: const Icon(Icons.open_in_new_rounded, size: 18),
                    onPressed: () {
                      final u = Uri.tryParse(
                        r.url.contains('://') ? r.url : 'https://${r.url}',
                      );
                      if (u != null) Links.open(u);
                    },
                  )
                else if (!r.done && r.title.isNotEmpty)
                  IconButton(
                    key: ValueKey('research-search-${r.id}'),
                    tooltip: 'Look it up',
                    icon: const Icon(Icons.search_rounded, size: 20),
                    onPressed: () => Links.open(searchUri(r.title)),
                  ),
                IconButton(
                  tooltip: 'Remove',
                  icon: const Icon(Icons.close_rounded, size: 18),
                  onPressed: () => x.removeResearch(r.id),
                ),
              ],
            ),
          ),
        _addRow(
          context,
          'Add something to look up',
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

/// Ideas, contacts or specs: a simple list, tap a line to edit it.
class EntrySliver extends StatelessWidget {
  const EntrySliver({
    super.key,
    required this.listId,
    required this.kind,
    required this.color,
  });
  final int listId;

  /// BlockKind name: ideas, contacts or specs.
  final String kind;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final x = ProjectExtras(StoreScope.of(context), listId);
    final scheme = Theme.of(context).colorScheme;
    final w = entryWords(kind);
    return SliverList.list(
      children: [
        for (final e in x.entries(kind))
          ListTile(
            key: ValueKey('entry-${e.id}'),
            contentPadding: const EdgeInsets.only(left: 16, right: 4),
            leading: Icon(w.icon, color: color),
            title: Text(
              e.text,
              style: const TextStyle(fontWeight: FontWeight.w600),
            ),
            subtitle: e.detail.isEmpty
                ? null
                : Text(
                    e.detail,
                    style: kind == 'specs'
                        ? TextStyle(
                            color: scheme.onSurface,
                            fontWeight: FontWeight.w700,
                          )
                        : null,
                  ),
            onTap: () async {
              final r = await askEntry(context, kind, editing: e);
              if (r != null) {
                await x.updateEntry(kind, e.id, text: r.$1, detail: r.$2);
              }
            },
            trailing: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (kind == 'contacts' && contactUri(e.detail) != null)
                  IconButton(
                    tooltip: 'Call, email or open',
                    icon: Icon(switch (contactUri(e.detail)!.scheme) {
                      'tel' => Icons.call_outlined,
                      'mailto' => Icons.mail_outline_rounded,
                      _ => Icons.open_in_new_rounded,
                    }, size: 20),
                    onPressed: () => Links.open(contactUri(e.detail)!),
                  ),
                IconButton(
                  tooltip: 'Remove',
                  icon: const Icon(Icons.close_rounded, size: 18),
                  onPressed: () => x.removeEntry(kind, e.id),
                ),
              ],
            ),
          ),
        _addRow(
          context,
          w.add,
          () => addEntryTo(context, listId, kind),
          key: ValueKey('add-$kind'),
        ),
      ],
    );
  }
}
