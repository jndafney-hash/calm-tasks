import 'package:material_ui/material_ui.dart';

import '../../core/vibe.dart';
import '../../data/vibe_sync.dart';

import '../../core/dates.dart';
import '../../core/models.dart';
import '../../data/task_store.dart';
import '../../data/project_extras.dart';
import '../../platform/links.dart';
import '../store_scope.dart';
import 'idea_page.dart';
import 'question_box.dart';
import 'render_review.dart';
import 'vibe_panel.dart' show runFor, readyButtons;
import '../../core/testrun.dart';
import '../../data/test_run.dart';
import '../settings/build_changelog.dart' show ChangelogScreen;
import '../settings/build_verdict.dart' show showBuildVerdict;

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
  // Ideas get their own page, with questions to think it through.
  if (kind == 'ideas') {
    await Navigator.of(context).push(ProjectIdeaPage.route(listId));
    return;
  }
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
            subtitle: kind == 'ideas'
                ? _ideaLine(context, e)
                : e.detail.isEmpty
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
              if (kind == 'ideas') {
                await Navigator.of(context)
                    .push(ProjectIdeaPage.route(listId, e.id));
                return;
              }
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

// Summary and status ---------------------------------------------------

Color statusColor(ProjectStatus s) => switch (s) {
  ProjectStatus.green => const Color(0xFF3DA35D),
  ProjectStatus.yellow => const Color(0xFFE0A526),
  ProjectStatus.red => const Color(0xFFD9534F),
};

String statusLabel(ProjectStatus s) => switch (s) {
  ProjectStatus.green => 'On track',
  ProjectStatus.yellow => 'Waiting on me',
  ProjectStatus.red => 'On hold',
};

/// Edits the short summary under a project's name.
Future<void> editProjectSummary(BuildContext context, int listId) async {
  final x = ProjectExtras(StoreScope.read(context), listId);
  final c = TextEditingController(text: x.summary);
  final v = await showDialog<String>(
    context: context,
    builder: (d) => AlertDialog(
      title: const Text('Summary'),
      content: TextField(
        key: const ValueKey('summary-text'),
        controller: c,
        minLines: 1,
        maxLines: null,
        maxLength: 160,
        textCapitalization: TextCapitalization.sentences,
        decoration: const InputDecoration(
          hintText: 'Turning the spare room into an office',
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(d),
          child: const Text('Cancel'),
        ),
        FilledButton(
          key: const ValueKey('summary-save'),
          onPressed: () => Navigator.pop(d, c.text),
          child: const Text('Save'),
        ),
      ],
    ),
  );
  if (v != null) await x.setSummary(v);
}

/// The project's open tasks, its lists included.
List<TaskItem> openTasksOf(TaskStore store, int projectId) {
  final index = store.index;
  return [
    for (final id in [
      projectId,
      for (final s in index.sectionsOf(projectId)) s.id,
    ])
      ...index.tasksInList(id, store.now).where((t) => !t.isDone),
  ];
}

/// Green / yellow (pick the task) / red (say why).
Future<void> editProjectStatus(BuildContext context, int listId) async {
  final store = StoreScope.read(context);
  final x = ProjectExtras(store, listId);
  final now = x.status;
  var noteOnly = false;
  final pick = await showModalBottomSheet<ProjectStatus>(
    context: context,
    showDragHandle: true,
    builder: (c) => SafeArea(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Padding(
            padding: EdgeInsets.fromLTRB(24, 0, 24, 8),
            child: Text(
              'How is it going?',
              style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700),
            ),
          ),
          if (now.reason.isNotEmpty || now.status != ProjectStatus.red)
            ListTile(
              key: const ValueKey('status-note'),
              leading: const Icon(Icons.edit_note_rounded),
              title: Text(now.reason.isEmpty ? 'Add a note' : 'Edit the note'),
              subtitle: now.reason.isEmpty
                  ? const Text('Context for where it stands')
                  : Text(now.reason, maxLines: 2),
              onTap: () {
                noteOnly = true;
                Navigator.pop(c, now.status);
              },
            ),
          for (final s in ProjectStatus.values)
            ListTile(
              key: ValueKey('status-${s.name}'),
              leading: Icon(Icons.circle, color: statusColor(s)),
              title: Text(statusLabel(s)),
              subtitle: Text(switch (s) {
                ProjectStatus.green => "We're good: nothing holding it up.",
                ProjectStatus.yellow =>
                  'Paused until one of its tasks is done.',
                ProjectStatus.red =>
                  'Paused by something outside your control.',
              }),
              trailing: now.status == s
                  ? const Icon(Icons.check_rounded)
                  : null,
              onTap: () => Navigator.pop(c, s),
            ),
          const SizedBox(height: 12),
        ],
      ),
    ),
  );
  if (pick == null || !context.mounted) return;
  await statusDetails(context, listId, pick, keepTask: noteOnly);
}

/// One card for every status: green = a note; yellow / red = "What's the
/// hold up?" (the project's open tasks) plus a note; red also asks when
/// to check back. [keepTask] = only editing the note of the current one.
Future<void> statusDetails(
  BuildContext context,
  int listId,
  ProjectStatus status, {
  bool keepTask = false,
}) async {
  final store = StoreScope.read(context);
  final x = ProjectExtras(store, listId);
  final h = x.hold;
  final same = h.status == status;
  final held = status != ProjectStatus.green;
  final tasks = held ? openTasksOf(store, listId) : const <TaskItem>[];
  final note = TextEditingController(text: same || keepTask ? h.reason : '');
  int? taskId = same && tasks.any((t) => t.id == h.taskId) ? h.taskId : null;
  int? backDays = status == ProjectStatus.red && same && h.back != null
      ? h.back!.difference(store.now).inDays.clamp(1, 90)
      : null;
  final color = statusColor(status);
  final ok = await showModalBottomSheet<bool>(
    context: context,
    showDragHandle: true,
    isScrollControlled: true,
    builder: (c) => StatefulBuilder(
      builder: (c, set) => Padding(
        padding: EdgeInsets.fromLTRB(
          20,
          0,
          20,
          16 + MediaQuery.viewInsetsOf(c).bottom,
        ),
        child: SafeArea(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Icon(Icons.circle, size: 14, color: color),
                  const SizedBox(width: 8),
                  Text(
                    statusLabel(status),
                    style: const TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              Flexible(
                child: SingleChildScrollView(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      if (held) ...[
                        const Text(
                          "What's the hold up?",
                          style: TextStyle(fontWeight: FontWeight.w700),
                        ),
                        Text(
                          status == ProjectStatus.yellow
                              ? 'Pick the task it waits on: it turns green '
                                    'again once that task is done.'
                              : 'Pick a task if one is stuck, or just say '
                                    'why below.',
                          style: TextStyle(
                            fontSize: 12.5,
                            color: Theme.of(c).colorScheme.onSurfaceVariant,
                          ),
                        ),
                        const SizedBox(height: 4),
                        if (tasks.isEmpty)
                          const Padding(
                            padding: EdgeInsets.symmetric(vertical: 8),
                            child: Text('No open tasks in this project.'),
                          ),
                        for (final t in tasks)
                          ListTile(
                            key: ValueKey('hold-task-${t.id}'),
                            dense: true,
                            contentPadding: EdgeInsets.zero,
                            leading: Icon(
                              taskId == t.id
                                  ? Icons.radio_button_checked_rounded
                                  : Icons.radio_button_unchecked_rounded,
                              color: taskId == t.id ? color : null,
                            ),
                            title: Text(t.title),
                            onTap: () => set(
                              () => taskId = taskId == t.id ? null : t.id,
                            ),
                          ),
                        const SizedBox(height: 8),
                      ],
                      TextField(
                        key: const ValueKey('status-note-text'),
                        controller: note,
                        minLines: 1,
                        maxLines: 5,
                        textCapitalization: TextCapitalization.sentences,
                        decoration: InputDecoration(
                          labelText: 'Note',
                          hintText: status == ProjectStatus.red
                              ? 'Waiting on the landlord to approve'
                              : 'Optional: what’s going on, what’s next',
                        ),
                      ),
                      if (status == ProjectStatus.red) ...[
                        const SizedBox(height: 14),
                        const Text('Check back'),
                        const SizedBox(height: 6),
                        Wrap(
                          spacing: 6,
                          runSpacing: 6,
                          children: [
                            for (final (label, days) in [
                              ('No date', null),
                              ('3 days', 3),
                              ('1 week', 7),
                              ('2 weeks', 14),
                              ('1 month', 30),
                            ])
                              ChoiceChip(
                                key: ValueKey('hold-back-${days ?? 0}'),
                                label: Text(label),
                                selected: backDays == days,
                                onSelected: (_) => set(() => backDays = days),
                              ),
                          ],
                        ),
                      ],
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 12),
              Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  TextButton(
                    onPressed: () => Navigator.pop(c, false),
                    child: const Text('Cancel'),
                  ),
                  const SizedBox(width: 8),
                  FilledButton(
                    key: const ValueKey('status-note-save'),
                    style: FilledButton.styleFrom(backgroundColor: color),
                    onPressed: () => Navigator.pop(c, true),
                    child: Text(switch (status) {
                      ProjectStatus.green => 'Save',
                      ProjectStatus.yellow => 'Mark waiting',
                      ProjectStatus.red => 'Put on hold',
                    }),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    ),
  );
  final text = note.text.trim();
  Future<void>.delayed(const Duration(seconds: 1), note.dispose);
  if (ok != true) return;
  final today = DateTime(store.now.year, store.now.month, store.now.day);
  await x.setHold(
    ProjectHold(
      status,
      reason: text,
      taskId: held ? taskId : null,
      back: status == ProjectStatus.red && backDays != null
          ? today.add(Duration(days: backDays!))
          : null,
    ),
  );
}

/// A colored status pill: dot and label. Tap to change.
class StatusPill extends StatelessWidget {
  const StatusPill({super.key, required this.listId, this.onTap});
  final int listId;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final h = ProjectExtras(StoreScope.of(context), listId).status;
    final c = statusColor(h.status);
    return Material(
      color: c.withValues(alpha: 0.14),
      shape: const StadiumBorder(),
      child: InkWell(
        key: ValueKey('status-pill-$listId'),
        customBorder: const StadiumBorder(),
        onTap: onTap ?? () => editProjectStatus(context, listId),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(8, 4, 10, 4),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.circle, size: 10, color: c),
              const SizedBox(width: 6),
              Text(
                statusLabel(h.status),
                style: TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w700,
                  color: Color.lerp(c, Colors.black, 0.25),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// A project's status dot: big enough to tap (44 px), with a soft halo,
/// and a little pop when its color changes.
class StatusDot extends StatelessWidget {
  const StatusDot({
    super.key,
    required this.status,
    required this.onTap,
    this.question = false,
    this.onLongPress,
  });
  final ProjectStatus status;
  final VoidCallback onTap;
  final VoidCallback? onLongPress;

  /// Claude is waiting on an answer: blue, with a waving hand.
  final bool question;

  @override
  Widget build(BuildContext context) {
    final c = question ? askColor : statusColor(status);
    return Tooltip(
      message: question
          ? 'Claude has a question · tap to answer'
          : '${statusLabel(status)} · tap to change',
      child: InkResponse(
        onTap: onTap,
        onLongPress: onLongPress,
        radius: 22,
        child: SizedBox(
          width: 40,
          height: 40,
          child: Center(
            child: TweenAnimationBuilder<double>(
              key: ValueKey((status, question)),
              tween: Tween(begin: 0.6, end: 1),
              duration: const Duration(milliseconds: 420),
              curve: Curves.elasticOut,
              builder: (context, k, child) =>
                  Transform.scale(scale: k, child: child),
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 260),
                width: question ? 22 : 16,
                height: question ? 22 : 16,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: c,
                  shape: BoxShape.circle,
                  boxShadow: [
                    BoxShadow(
                      color: c.withValues(alpha: 0.25),
                      spreadRadius: 5,
                    ),
                  ],
                ),
                child: question
                    ? const WavingHand(size: 13, color: Colors.white)
                    : null,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Yellow / red: what it's waiting on, in a soft colored box. Nothing
/// when green.
class HoldupBanner extends StatefulWidget {
  const HoldupBanner({super.key, required this.listId, this.dense = false});
  final int listId;
  final bool dense;

  @override
  State<HoldupBanner> createState() => _HoldupBannerState();
}

class _HoldupBannerState extends State<HoldupBanner> {
  var _open = false;
  var _allCases = false;

  @override
  Widget build(BuildContext context) {
    final listId = widget.listId;
    final dense = widget.dense;
    final store = StoreScope.of(context);
    final h = ProjectExtras(store, listId).status;
    if (h.status == ProjectStatus.green && h.reason.isEmpty) {
      return const SizedBox.shrink();
    }
    // Claude's question: its own blue box (the page pins it at the top).
    if (h.auto?.kind == VibeKind.question) {
      return dense
          ? QuestionBox(listId: listId, dense: true)
          : const SizedBox.shrink();
    }
    if (h.auto?.kind == VibeKind.render) {
      return dense
          ? RenderPeek(listId: listId, dense: true)
          : const SizedBox.shrink();
    }
    final c = statusColor(h.status);
    final task = h.taskId == null ? null : store.index.task(h.taskId!);
    final days = h.since == null
        ? 0
        : store.now.difference(h.since!).inHours ~/ 24;
    final overdue = h.back != null && !store.now.isBefore(h.back!);
    final what = [
      if (task != null)
        '${h.status == ProjectStatus.red ? 'Held up by' : 'Waiting on'}: ${task.title}',
      if (h.reason.isNotEmpty) h.reason,
      if (h.auto == null && days >= 1)
        '${h.status == ProjectStatus.red ? 'Blocked' : 'Waiting'} '
            '$days ${days == 1 ? 'day' : 'days'}',
      if (h.back != null)
        overdue
            ? 'Still blocked? Tap to update'
            : 'Check back ${h.back!.month}/${h.back!.day}',
    ].join(' · ');
    // A build to test: ▾ opens what changed in it.
    final ready =
        dense &&
        h.status != ProjectStatus.red &&
        h.auto?.kind == VibeKind.ready &&
        (h.auto?.build ?? 0) > 0;
    final run = ready ? runFor(store, listId) : null;
    Widget rowNow() => Row(
      children: [
        Icon(
          h.status == ProjectStatus.red
              ? Icons.front_hand_outlined
              : switch (h.auto?.kind) {
                  VibeKind.question => Icons.chat_bubble_outline_rounded,
                  VibeKind.render => Icons.image_outlined,
                  VibeKind.failed => Icons.error_outline_rounded,
                  VibeKind.ready => Icons.system_update_rounded,
                  _ => Icons.hourglass_top_rounded,
                },
          size: dense ? 16 : 18,
          color: c,
        ),
        const SizedBox(width: 8),
        Expanded(
          // Build 245: the title opens How did it go, like ▶ Start test.
          child: GestureDetector(
            key: ValueKey('ready-title-$listId'),
            onTap: ready ? () => _startTest(run!, h.auto!.build) : null,
            child: Text(
              what.isEmpty ? statusLabel(h.status) : what,
              maxLines: dense ? 2 : null,
              overflow: dense ? TextOverflow.ellipsis : null,
              style: TextStyle(
                fontSize: ready ? 14.5 : (dense ? 12.5 : 14),
                fontWeight: ready ? FontWeight.w800 : null,
                decoration: ready ? TextDecoration.underline : null,
                decorationColor: c.withValues(alpha: 0.6),
              ),
            ),
          ),
        ),
        // Build 239: ▶ Start test right next to the title.
        if (ready)
          Padding(
            padding: const EdgeInsets.only(right: 6),
            child: FilledButton.icon(
              key: ValueKey('ready-start-$listId'),
              style: FilledButton.styleFrom(
                backgroundColor: Color.lerp(c, Colors.black, 0.12),
                foregroundColor: Colors.white,
                visualDensity: VisualDensity.compact,
                padding: const EdgeInsets.symmetric(horizontal: 12),
                textStyle: const TextStyle(
                  fontWeight: FontWeight.w800,
                  fontSize: 12.5,
                ),
              ),
              onPressed: () => _startTest(run!, h.auto!.build),
              icon: const Icon(Icons.play_arrow_rounded, size: 18),
              label: const Text('Start test'),
            ),
          ),
        if (ready && _toCheck(store, run!, h.auto!.build) > 0)
          Container(
            key: ValueKey('ready-tocheck-$listId'),
            margin: const EdgeInsets.only(right: 6),
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
            decoration: BoxDecoration(
              color: c.withValues(alpha: 0.22),
              borderRadius: BorderRadius.circular(99),
            ),
            child: Text(
              '${_toCheck(store, run, h.auto!.build)} to check',
              style: TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w600,
                color: Color.lerp(c, Colors.black, 0.4),
              ),
            ),
          ),
        if (ready)
          InkResponse(
            key: ValueKey('ready-changes-$listId'),
            radius: 20,
            onTap: () => setState(() => _open = !_open),
            child: Container(
              width: 28,
              height: 28,
              decoration: BoxDecoration(
                color: c.withValues(alpha: 0.18),
                shape: BoxShape.circle,
              ),
              child: AnimatedRotation(
                turns: _open ? 0.5 : 0,
                duration: const Duration(milliseconds: 220),
                child: Icon(Icons.expand_more_rounded, size: 20, color: c),
              ),
            ),
          ),
      ],
    );
    final box = Container(
      key: ValueKey('holdup-$listId'),
      width: double.infinity,
      padding: EdgeInsets.symmetric(horizontal: 12, vertical: dense ? 7 : 10),
      decoration: BoxDecoration(
        color: c.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: c.withValues(alpha: 0.45)),
      ),
      child: rowNow(),
    );
    if (!ready) return box;
    // The project's cases load in the background: redraw when they do.
    return ListenableBuilder(
      listenable: run!,
      builder: (context, _) =>
          _readyBox(context, c, rowNow(), run, h.auto!.build),
    );
  }

  Widget _readyBox(
    BuildContext context,
    Color c,
    Widget row,
    TestRun run,
    int build,
  ) {
    final listId = widget.listId;
    final dense = widget.dense;
    // Everything since the build you're on (or tried last), newest first.
    final since = VibeSync.of(StoreScope.read(context)).testedOf(listId);
    final groups = changesSince(run, since, build);
    final lines = [for (final g in groups) ...g.$2];
    final behind = groups.length > 1;
    // Its test cases as a checklist, with Download and Tested it (217).
    final cases = _casesFor(StoreScope.read(context), run, build);
    final results = run.results;
    final showCases = _open || _allCases ? cases : cases.take(3).toList();
    final checklist = cases.isEmpty
        ? null
        : Column(
            key: ValueKey('ready-checklist-$listId'),
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              for (final t in showCases)
                InkWell(
                  key: ValueKey('ready-case-${t.id}'),
                  borderRadius: BorderRadius.circular(8),
                  onTap: () => run.mark(
                    t.id,
                    results[t.id]?.verdict == Verdict.works
                        ? null
                        : Verdict.works,
                  ),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 4),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        _ReadyCheck(v: results[t.id]?.verdict, color: c),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Text(
                            t.title,
                            style: const TextStyle(fontSize: 13.5),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              // Build 245: tap to see them all, tap again to fold.
              if (cases.length > 3 && !_open)
                InkWell(
                  key: ValueKey('ready-more-$listId'),
                  borderRadius: BorderRadius.circular(8),
                  onTap: () => setState(() => _allCases = !_allCases),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 6),
                    child: Text(
                      _allCases
                          ? 'Show less ▴'
                          : '+${cases.length - showCases.length} more ▾',
                      style: TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w700,
                        color: Color.lerp(c, Colors.black, 0.35),
                      ),
                    ),
                  ),
                ),
            ],
          );
    final buttons = Padding(
      padding: const EdgeInsets.only(top: 8),
      child: Wrap(
        spacing: 8,
        runSpacing: 6,
        children: readyButtons(context, listId, build),
      ),
    );
    return Container(
      key: ValueKey('holdup-$listId'),
      width: double.infinity,
      padding: EdgeInsets.fromLTRB(12, dense ? 7 : 10, 8, dense ? 8 : 10),
      decoration: BoxDecoration(
        color: c.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: c.withValues(alpha: 0.45)),
      ),
      child: AnimatedSize(
        duration: const Duration(milliseconds: 240),
        curve: Curves.easeOutCubic,
        alignment: Alignment.topLeft,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            row,
            if (checklist != null)
              Padding(
                padding: const EdgeInsets.fromLTRB(2, 6, 4, 0),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [_buildLink(context, run, build, c), checklist],
                ),
              )
            else
              Padding(
                padding: const EdgeInsets.fromLTRB(26, 3, 4, 0),
                child: lines.isEmpty
                    ? Text(
                        'No change list for this build yet',
                        style: TextStyle(
                          fontSize: 12,
                          color: Theme.of(context).colorScheme.onSurfaceVariant,
                        ),
                      )
                    : !_open
                    // Build 251: tap the line to read every change.
                    ? InkWell(
                        key: ValueKey('ready-summary-$listId'),
                        borderRadius: BorderRadius.circular(8),
                        onTap: () => setState(() => _open = true),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(vertical: 4),
                          child: Row(
                            children: [
                              Expanded(
                                child: Text(
                                  '${behind ? 'New since $since' : 'New'}: '
                                  '${lines.map(shortChange).join(', ')}',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    fontSize: 12.5,
                                    color: Color.lerp(c, Colors.black, 0.35),
                                  ),
                                ),
                              ),
                              Text(
                                ' Read all ▾',
                                style: TextStyle(
                                  fontSize: 12.5,
                                  fontWeight: FontWeight.w700,
                                  color: Color.lerp(c, Colors.black, 0.35),
                                ),
                              ),
                            ],
                          ),
                        ),
                      )
                    : Column(
                        key: ValueKey('ready-list-$listId'),
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          for (final g in groups) ...[
                            _buildLink(context, run, g.$1, c),
                            // Checkboxes, not dots (build 239).
                            for (final (i, l) in g.$2.indexed)
                              InkWell(
                                key: ValueKey('ready-line-$listId-${g.$1}-$i'),
                                borderRadius: BorderRadius.circular(8),
                                onTap: () => _toggleLine(g.$1, i),
                                child: Padding(
                                  padding: const EdgeInsets.symmetric(
                                    vertical: 3,
                                  ),
                                  child: Row(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      _ReadyCheck(
                                        v: _lineChecked(g.$1, i)
                                            ? Verdict.works
                                            : null,
                                        color: c,
                                      ),
                                      const SizedBox(width: 10),
                                      Expanded(
                                        child: Text(
                                          summarizeChange(l),
                                          style: const TextStyle(fontSize: 13),
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                          ],
                          InkWell(
                            key: ValueKey('ready-less-$listId'),
                            borderRadius: BorderRadius.circular(8),
                            onTap: () => setState(() => _open = false),
                            child: Padding(
                              padding: const EdgeInsets.symmetric(vertical: 6),
                              child: Text(
                                'Show less ▴',
                                style: TextStyle(
                                  fontSize: 12.5,
                                  fontWeight: FontWeight.w700,
                                  color: Color.lerp(c, Colors.black, 0.35),
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
              ),
            if (dense) buttons,
          ],
        ),
      ),
    );
  }

  /// "Build 79 ↗": opens that build in the changelog.
  Widget _buildLink(BuildContext context, TestRun run, int b, Color c) {
    final store = StoreScope.read(context);
    final color = Color.lerp(c, Colors.black, 0.45)!;
    return InkWell(
      key: ValueKey('ready-build-${widget.listId}-$b'),
      borderRadius: BorderRadius.circular(6),
      onTap: () => Navigator.of(context).push(
        ChangelogScreen.route(
          run,
          store.index.list(widget.listId)?.name ?? 'Project',
          focusBuild: b,
          listId: widget.listId,
        ),
      ),
      child: Padding(
        padding: const EdgeInsets.only(top: 6, bottom: 2),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              'Build $b',
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w800,
                color: color,
                decoration: TextDecoration.underline,
                decorationColor: color,
              ),
            ),
            const SizedBox(width: 2),
            Icon(Icons.north_east_rounded, size: 14, color: color),
          ],
        ),
      ),
    );
  }

  /// Change lines you checked off (no test cases for the build), pref
  /// `ready.lines.<id>.<build>` = line numbers.
  Set<int> _lines(int b) => {
    for (final x
        in (StoreScope.read(context).pref('ready.lines.${widget.listId}.$b') ??
                '')
            .split(','))
      ?int.tryParse(x),
  };

  bool _lineChecked(int b, int i) => _lines(b).contains(i);

  Future<void> _toggleLine(int b, int i) async {
    final l = _lines(b);
    if (!l.remove(i)) l.add(i);
    await StoreScope.read(context)
        .setPref('ready.lines.${widget.listId}.$b', l.join(','));
  }

  /// ▶ Start test (or the title): the full How did it go screen for the
  /// build, starting at the first case left to check (build 245; it used
  /// to open the small floating player).
  Future<void> _startTest(TestRun run, int build) async {
    final results = run.results;
    final cases = [
      for (final c in run.cases)
        if (c.build == build) c,
    ];
    final next = cases.where((c) => results[c.id]?.verdict == null).firstOrNull;
    await showBuildVerdict(
      context,
      run: run,
      build: build,
      listId: widget.listId,
      startAt: next?.id,
    );
  }

  /// Cases of the builds since the one you tested, most important first.
  List<TestCase> _casesFor(TaskStore store, TestRun run, int build) {
    final since = VibeSync.of(store).testedOf(widget.listId);
    return [
      for (final c in run.cases)
        if (c.build == build || (c.build > since && c.build <= build)) c,
    ]..sort((a, b) => a.priority.compareTo(b.priority));
  }

  int _toCheck(TaskStore store, TestRun run, int build) {
    final r = run.results;
    return _casesFor(
      store,
      run,
      build,
    ).where((c) => r[c.id]?.verdict == null).length;
  }
}

/// The ready box's check: empty, ✓ green, or − / ✗ when it didn't work.
class _ReadyCheck extends StatelessWidget {
  const _ReadyCheck({required this.v, required this.color});
  final Verdict? v;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final (fill, icon) = switch (v) {
      Verdict.works => (const Color(0xFF4F9A62), Icons.check_rounded),
      Verdict.partly => (const Color(0xFFE0A21E), Icons.remove_rounded),
      Verdict.problem => (const Color(0xFFD9534F), Icons.close_rounded),
      null => (null, null),
    };
    return AnimatedContainer(
      duration: const Duration(milliseconds: 220),
      curve: Curves.easeOutCubic,
      width: 20,
      height: 20,
      margin: const EdgeInsets.only(top: 1),
      decoration: BoxDecoration(
        color: fill,
        borderRadius: BorderRadius.circular(6),
        border: Border.all(color: fill ?? color, width: 2),
      ),
      child: icon == null ? null : Icon(icon, size: 14, color: Colors.white),
    );
  }
}

/// Under an idea: stars, size, stage, how far it's thought through.
Widget? _ideaLine(BuildContext context, ProjectEntry e) {
  final done = ideaQuestions
      .where((q) => (e.answers[q.$1] ?? '').trim().isNotEmpty)
      .length;
  final bits = [
    if (e.stars > 0) '★' * e.stars,
    if (e.effort.isNotEmpty)
      switch (e.effort) {
        'quick' => 'Quick win',
        'weekend' => 'A weekend',
        _ => 'Big project',
      },
    if (e.stage.isNotEmpty)
      ideaStages.firstWhere((s) => s.$1 == e.stage, orElse: () => ('', '')).$2,
    if (done > 0) '$done/${ideaQuestions.length} thought through',
    if (e.detail.isNotEmpty) e.detail,
  ];
  return bits.isEmpty
      ? null
      : Text(bits.join(' · '), maxLines: 2, overflow: TextOverflow.ellipsis);
}

/// A note on the status (optional): null = cancelled.
Future<String?> askStatusNote(BuildContext context, String initial) async {
  final c = TextEditingController(text: initial);
  final v = await showDialog<String>(
    context: context,
    builder: (d) => AlertDialog(
      title: const Text('A note on the status'),
      content: TextField(
        key: const ValueKey('status-note-text'),
        controller: c,
        minLines: 1,
        maxLines: null,
        textCapitalization: TextCapitalization.sentences,
        decoration: const InputDecoration(
          hintText: 'Optional: what’s going on, what’s next',
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(d),
          child: const Text('Cancel'),
        ),
        FilledButton(
          key: const ValueKey('status-note-save'),
          onPressed: () => Navigator.pop(d, c.text.trim()),
          child: const Text('Save'),
        ),
      ],
    ),
  );
  Future<void>.delayed(const Duration(seconds: 1), c.dispose);
  return v;
}

/// Mark a project task as waiting (yellow) or blocked (red), with a note.
Future<void> flagTask(BuildContext context, int taskId) async {
  final store = StoreScope.read(context);
  final now = taskFlag(store, taskId);
  final c = TextEditingController(text: now?.$2 ?? '');
  var pick = now?.$1;
  final ok = await showModalBottomSheet<bool>(
    context: context,
    showDragHandle: true,
    isScrollControlled: true,
    builder: (s) => StatefulBuilder(
      builder: (s, set) => Padding(
        padding: EdgeInsets.fromLTRB(
          20,
          0,
          20,
          20 + MediaQuery.viewInsetsOf(s).bottom,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Text(
              'Is this task stopping the project?',
              style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 12),
            Wrap(
              spacing: 8,
              children: [
                for (final (st, label) in [
                  (null, 'No'),
                  (ProjectStatus.yellow, 'Waiting on me'),
                  (ProjectStatus.red, 'Blocked'),
                ])
                  ChoiceChip(
                    key: ValueKey('flag-${st?.name ?? 'none'}'),
                    avatar: st == null
                        ? null
                        : Icon(Icons.circle, size: 14, color: statusColor(st)),
                    label: Text(label),
                    selected: pick == st,
                    onSelected: (_) => set(() => pick = st),
                  ),
              ],
            ),
            const SizedBox(height: 12),
            TextField(
              key: const ValueKey('flag-note'),
              controller: c,
              minLines: 1,
              maxLines: null,
              textCapitalization: TextCapitalization.sentences,
              decoration: const InputDecoration(
                labelText: 'Note',
                hintText: 'Why it’s stuck, what it needs…',
              ),
            ),
            const SizedBox(height: 14),
            FilledButton(
              key: const ValueKey('flag-save'),
              onPressed: () => Navigator.pop(s, true),
              child: const Text('Save'),
            ),
          ],
        ),
      ),
    ),
  );
  final note = c.text;
  Future<void>.delayed(const Duration(seconds: 1), c.dispose);
  if (ok == true) await setTaskFlag(store, taskId, pick, note: note);
}

/// A change's title cut to a few words, for the one-line "New:" summary.
String shortChange(String t) {
  final w = summarizeChange(t).split(RegExp(r'\s+'));
  return w.length <= 4 ? w.join(' ') : '${w.take(4).join(' ')}…';
}

/// A change as a short point: no "(…)" asides, nothing after a colon or
/// dash explanation, at most 8 words.
/// "Fitness card: the circles are the summary" → "Fitness card: the
/// circles are the summary"; "Loading bar learns each game's launch time
/// (launching unchanged)" → "Loading bar learns each game's launch time".
String summarizeChange(String t) {
  var s = t.replaceAll(RegExp(r'\s*\([^)]*\)'), '').trim();
  s = s.split(RegExp(r'\s+[—–-]\s+')).first.trim();
  final w = s.split(RegExp(r'\s+'));
  return w.length <= 8 ? s : '${w.take(8).join(' ')}…';
}

/// Builds after [since] up to [build] that have changes, newest first,
/// each with its change list (only [build] when [since] is unknown;
/// at most 30 builds back).
List<(int, List<String>)> changesSince(TestRun run, int since, int build) {
  final from = since <= 0 || since >= build
      ? build
      : (since + 1).clamp(build - 30, build);
  return [
    for (var b = build; b >= from; b--)
      if (run.changesIn(b) case final l when l.isNotEmpty) (b, l),
  ];
}
