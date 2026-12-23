import 'package:material_ui/material_ui.dart';

import '../../core/blocks.dart';
import '../../core/dates.dart';
import '../../data/project_extras.dart';
import '../../platform/links.dart';
import '../store_scope.dart';
import 'project_screen.dart' show blockIcon, ensureBlock;

/// The words for each kind of item list (Research, Ideas, Questions…).
class _Words {
  const _Words({
    required this.add,
    required this.one,
    required this.what,
    required this.hint,
    required this.note,
    this.link = 'Link (optional)',
  });

  /// The add line: "Something to look up".
  final String add;

  /// "Research", "Idea": the form's title.
  final String one;
  final String what;
  final String hint;
  final String note;

  /// null = no link box.
  final String? link;
}

_Words _wordsOf(BlockKind k) => switch (k) {
  BlockKind.ideas => const _Words(
    add: 'Add an idea',
    one: 'Idea',
    what: 'The idea',
    hint: 'Glow-in-the-dark version',
    note: 'More about it (optional)',
  ),
  BlockKind.questions => const _Words(
    add: 'Add a question',
    one: 'Question',
    what: 'What do you need to know?',
    hint: 'Does the glue hold on PETG?',
    note: 'The answer',
  ),
  BlockKind.milestones => const _Words(
    add: 'Add a milestone',
    one: 'Milestone',
    what: 'What will be done?',
    hint: 'First prototype works',
    note: 'Notes (optional)',
    link: null,
  ),
  BlockKind.decisions => const _Words(
    add: 'Add a decision',
    one: 'Decision',
    what: 'What did you decide?',
    hint: 'Matte black, not gloss',
    note: 'Why (optional)',
  ),
  BlockKind.people => const _Words(
    add: 'Add a person',
    one: 'Person',
    what: 'Name',
    hint: 'Sam at the print shop',
    note: 'What they help with (optional)',
    link: 'Phone, email or website (optional)',
  ),
  BlockKind.facts => const _Words(
    add: 'Add key info, like Nozzle: 205 °C',
    one: 'Key info',
    what: 'What is it?',
    hint: 'Nozzle temperature',
    note: 'Value',
  ),
  _ => const _Words(
    add: 'Something to look up',
    one: 'Research',
    what: 'What do you need to look up?',
    hint: 'Best primer for PLA',
    note: 'What you found (optional)',
  ),
};

/// Where an item's link goes: an email, a phone number, else a web page.
Uri? itemLink(String s) {
  final t = s.trim();
  if (t.isEmpty) return null;
  if (t.contains('://')) return Uri.tryParse(t);
  if (RegExp(r'^[^\s@/]+@[^\s@/]+\.[^\s@/]+$').hasMatch(t)) {
    return Uri(scheme: 'mailto', path: t);
  }
  if (RegExp(r'^\+?[\d\s().-]{7,}$').hasMatch(t)) {
    return Uri(scheme: 'tel', path: t.replaceAll(RegExp(r'[^\d+]'), ''));
  }
  return Uri.tryParse('https://$t');
}

/// "Nozzle: 205 °C" → ("Nozzle", "205 °C"). A link's "https:" is no label.
(String, String) splitFact(String s) {
  final i = s.indexOf(':');
  if (i <= 0 || s.startsWith('//', i + 1)) return (s.trim(), '');
  return (s.substring(0, i).trim(), s.substring(i + 1).trim());
}

/// The form for a new item (or [item], to edit it), saved to the project.
Future<void> editItem(
  BuildContext context,
  int listId,
  BlockKind kind, {
  ProjectItem? item,
}) => showDialog<void>(
  context: context,
  builder: (_) => _ItemDialog(listId: listId, kind: kind, item: item),
);

/// From a project card's +: the form, then its section shows on the page.
Future<void> addItemTo(BuildContext context, int listId, BlockKind kind) async {
  await ensureBlock(StoreScope.read(context), listId, kind);
  if (context.mounted) await editItem(context, listId, kind);
}

class _ItemDialog extends StatefulWidget {
  const _ItemDialog({required this.listId, required this.kind, this.item});
  final int listId;
  final BlockKind kind;
  final ProjectItem? item;

  @override
  State<_ItemDialog> createState() => _ItemDialogState();
}

class _ItemDialogState extends State<_ItemDialog> {
  late final _title = TextEditingController(text: widget.item?.title);
  late final _note = TextEditingController(text: widget.item?.note);
  late final _url = TextEditingController(text: widget.item?.url);
  late DateTime? _day = widget.item?.day;

  @override
  void dispose() {
    _title.dispose();
    _note.dispose();
    _url.dispose();
    super.dispose();
  }

  ProjectExtras get _x =>
      ProjectExtras(StoreScope.read(context), widget.listId);

  Future<void> _save() async {
    final title = _title.text.trim(), url = _url.text.trim();
    if (title.isEmpty && url.isEmpty) return;
    final x = _x, item = widget.item;
    Navigator.pop(context);
    if (item == null) {
      await x.addItem(
        widget.kind,
        title,
        url: url,
        note: _note.text,
        day: _day,
      );
    } else {
      await x.updateItem(
        widget.kind,
        ProjectItem(
          id: item.id,
          title: title.isEmpty ? url : title,
          url: url,
          note: _note.text.trim(),
          done: item.done,
          day: _day,
        ),
      );
    }
  }

  Future<void> _delete() async {
    final x = _x, item = widget.item!;
    final messenger = ScaffoldMessenger.of(context);
    Navigator.pop(context);
    await x.removeItem(widget.kind, item.id);
    messenger.showSnackBar(
      SnackBar(
        content: Text('Deleted “${item.title}”'),
        persist: false,
        duration: const Duration(seconds: 10),
        action: SnackBarAction(
          label: 'Undo',
          onPressed: () => x.putBack(widget.kind, item),
        ),
      ),
    );
  }

  /// The idea becomes a task here, and is ticked off as used.
  Future<void> _makeTask() async {
    final store = StoreScope.read(context);
    final x = _x, item = widget.item!;
    final messenger = ScaffoldMessenger.of(context);
    Navigator.pop(context);
    final t = await store.addTask(title: item.title, listId: widget.listId);
    final note = [item.note, item.url].where((s) => s.isNotEmpty).join('\n');
    if (note.isNotEmpty) await store.updateTask(t.copyWith(note: note));
    await x.toggleItem(widget.kind, item.id);
    messenger.showSnackBar(
      SnackBar(content: Text('“${item.title}” is now a task')),
    );
  }

  Future<void> _pickDay() async {
    final now = StoreScope.read(context).now;
    final d = await showDatePicker(
      context: context,
      initialDate: _day ?? now,
      firstDate: DateTime(2000),
      lastDate: DateTime(now.year + 30),
    );
    if (d != null && mounted) setState(() => _day = d);
  }

  @override
  Widget build(BuildContext context) {
    final w = _wordsOf(widget.kind);
    final item = widget.item;
    return AlertDialog(
      title: Text(w.one),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            TextField(
              key: const ValueKey('item-title'),
              controller: _title,
              autofocus: item == null,
              minLines: 1,
              maxLines: 4,
              textCapitalization: TextCapitalization.sentences,
              decoration: InputDecoration(labelText: w.what, hintText: w.hint),
            ),
            TextField(
              key: const ValueKey('item-note'),
              controller: _note,
              minLines: 1,
              maxLines: 6,
              textCapitalization: TextCapitalization.sentences,
              decoration: InputDecoration(labelText: w.note),
            ),
            if (w.link != null)
              TextField(
                key: const ValueKey('item-url'),
                controller: _url,
                keyboardType: TextInputType.url,
                decoration: InputDecoration(labelText: w.link),
              ),
            if (widget.kind == BlockKind.milestones)
              Padding(
                padding: const EdgeInsets.only(top: 12),
                child: Row(
                  children: [
                    Expanded(
                      child: OutlinedButton.icon(
                        key: const ValueKey('item-day'),
                        onPressed: _pickDay,
                        icon: const Icon(Icons.event_rounded),
                        label: Text(
                          _day == null
                              ? 'Pick a date'
                              : relativeDay(
                                  _day!,
                                  StoreScope.read(context).now,
                                ),
                        ),
                      ),
                    ),
                    if (_day != null)
                      IconButton(
                        tooltip: 'No date',
                        onPressed: () => setState(() => _day = null),
                        icon: const Icon(Icons.close_rounded),
                      ),
                  ],
                ),
              ),
            if (widget.kind == BlockKind.ideas && item != null && !item.done)
              Padding(
                padding: const EdgeInsets.only(top: 12),
                child: OutlinedButton.icon(
                  onPressed: _makeTask,
                  icon: const Icon(Icons.check_circle_outline_rounded),
                  label: const Text('Make it a task'),
                ),
              ),
          ],
        ),
      ),
      actions: [
        if (item != null)
          TextButton(
            onPressed: _delete,
            child: Text(
              'Delete',
              style: TextStyle(color: Theme.of(context).colorScheme.error),
            ),
          ),
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: _save,
          child: Text(item == null ? 'Add' : 'Save'),
        ),
      ],
    );
  }
}

/// A project section kept as a list of items: type a line and press enter
/// to add, tap the circle to tick it off, tap the line to add details.
class ItemsSliver extends StatefulWidget {
  const ItemsSliver({super.key, required this.listId, required this.kind});
  final int listId;
  final BlockKind kind;

  @override
  State<ItemsSliver> createState() => _ItemsSliverState();
}

class _ItemsSliverState extends State<ItemsSliver> {
  final _c = TextEditingController();
  final _focus = FocusNode();

  @override
  void dispose() {
    _c.dispose();
    _focus.dispose();
    super.dispose();
  }

  Future<void> _add() async {
    final t = _c.text.trim();
    if (t.isEmpty) return;
    _c.clear();
    _focus.requestFocus();
    final (title, note) = widget.kind == BlockKind.facts
        ? splitFact(t)
        : (t, '');
    await ProjectExtras(
      StoreScope.read(context),
      widget.listId,
    ).addItem(widget.kind, title, note: note);
  }

  @override
  Widget build(BuildContext context) {
    final store = StoreScope.of(context);
    final x = ProjectExtras(store, widget.listId);
    final scheme = Theme.of(context).colorScheme;
    final k = widget.kind;
    return SliverList.list(
      children: [
        for (final i in x.items(k)) _row(context, x, i, store.now),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 0),
          child: Row(
            children: [
              SizedBox(
                width: 44,
                height: 44,
                child: Icon(Icons.add_rounded, color: scheme.primary),
              ),
              Expanded(
                child: TextField(
                  key: ValueKey('add-${k.name}'),
                  controller: _c,
                  focusNode: _focus,
                  textCapitalization: TextCapitalization.sentences,
                  textInputAction: TextInputAction.done,
                  onSubmitted: (_) => _add(),
                  decoration: InputDecoration(
                    hintText: _wordsOf(k).add,
                    hintStyle: TextStyle(
                      color: scheme.primary,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _row(
    BuildContext context,
    ProjectExtras x,
    ProjectItem i,
    DateTime now,
  ) {
    final scheme = Theme.of(context).colorScheme;
    final k = widget.kind;
    final link = itemLink(i.url);
    final late = i.day != null && !i.done && daysBetween(now, i.day!) < 0;
    final days = i.day == null ? 0 : daysBetween(now, i.day!);
    final when = i.day == null
        ? null
        : days > 1 && !i.done
        ? '${relativeDay(i.day!, now)} · in $days days'
        : relativeDay(i.day!, now);
    final under = [
      if (i.note.isNotEmpty) i.note,
      if (link != null && link.toString() != i.title)
        link.scheme.startsWith('http') ? link.host : i.url,
    ].join('\n');
    return ListTile(
      key: ValueKey('${k.name}-${i.id}'),
      contentPadding: const EdgeInsets.only(left: 12, right: 4),
      leading: k.checkable
          ? Checkbox(
              value: i.done,
              shape: const CircleBorder(),
              onChanged: (_) => x.toggleItem(k, i.id),
            )
          : SizedBox(
              width: 48,
              child: Icon(blockIcon(k), size: 20, color: scheme.primary),
            ),
      title: Text(
        i.title,
        style: TextStyle(
          fontWeight: FontWeight.w600,
          decoration: i.done ? TextDecoration.lineThrough : null,
          color: i.done ? scheme.onSurfaceVariant : null,
        ),
      ),
      subtitle: when == null && under.isEmpty
          ? null
          : Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (when != null)
                  Text(
                    when,
                    style: TextStyle(
                      fontWeight: FontWeight.w600,
                      color: late ? scheme.error : scheme.primary,
                    ),
                  ),
                if (under.isNotEmpty)
                  Text(under, maxLines: 4, overflow: TextOverflow.ellipsis),
              ],
            ),
      onTap: () => editItem(context, widget.listId, k, item: i),
      trailing: link == null
          ? null
          : IconButton(
              tooltip: switch (link.scheme) {
                'tel' => 'Call',
                'mailto' => 'Email',
                _ => 'Open link',
              },
              icon: Icon(switch (link.scheme) {
                'tel' => Icons.call_outlined,
                'mailto' => Icons.mail_outline_rounded,
                _ => Icons.open_in_new_rounded,
              }),
              onPressed: () => Links.open(link),
            ),
    );
  }
}
