import 'package:material_ui/material_ui.dart';

import '../../core/blocks.dart';
import '../../core/dates.dart';
import '../../data/project_extras.dart';
import '../store_scope.dart';
import 'project_screen.dart' show blockIcon, ensureBlock;

/// The words for each kind of item list (Questions, Milestones, Decisions).
class _Words {
  const _Words({
    required this.add,
    required this.one,
    required this.what,
    required this.hint,
    required this.note,
  });

  /// The add line: "Add a question".
  final String add;

  /// "Question": the form's title.
  final String one;
  final String what;
  final String hint;
  final String note;
}

_Words _wordsOf(BlockKind k) => switch (k) {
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
  ),
  _ => const _Words(
    add: 'Add a decision',
    one: 'Decision',
    what: 'What did you decide?',
    hint: 'Matte black, not gloss',
    note: 'Why (optional)',
  ),
};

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
  late DateTime? _day = widget.item?.day;

  @override
  void dispose() {
    _title.dispose();
    _note.dispose();
    super.dispose();
  }

  ProjectExtras get _x =>
      ProjectExtras(StoreScope.read(context), widget.listId);

  Future<void> _save() async {
    final title = _title.text.trim();
    if (title.isEmpty) return;
    final x = _x, item = widget.item;
    Navigator.pop(context);
    if (item == null) {
      await x.addItem(widget.kind, title, note: _note.text, day: _day);
    } else {
      await x.updateItem(
        widget.kind,
        ProjectItem(
          id: item.id,
          title: title,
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
    await ProjectExtras(
      StoreScope.read(context),
      widget.listId,
    ).addItem(widget.kind, t);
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
    final late = i.day != null && !i.done && daysBetween(now, i.day!) < 0;
    final days = i.day == null ? 0 : daysBetween(now, i.day!);
    final when = i.day == null
        ? null
        : days > 1 && !i.done
        ? '${relativeDay(i.day!, now)} · in $days days'
        : relativeDay(i.day!, now);
    return ListTile(
      key: ValueKey('${k.name}-${i.id}'),
      contentPadding: const EdgeInsets.only(left: 12, right: 4),
      leading: k != BlockKind.decisions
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
      subtitle: when == null && i.note.isEmpty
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
                if (i.note.isNotEmpty)
                  Text(i.note, maxLines: 4, overflow: TextOverflow.ellipsis),
              ],
            ),
      onTap: () => editItem(context, widget.listId, k, item: i),
    );
  }
}
