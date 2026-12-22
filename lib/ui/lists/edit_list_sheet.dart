import 'package:material_ui/material_ui.dart';

import '../../core/models.dart';
import '../../core/palette.dart';
import '../store_scope.dart';
import '../widgets/check_circle.dart';

/// Create or edit a list, folder or project: type, name, colour, and
/// what it sits inside.
Future<void> showEditList(
  BuildContext context, {
  TaskList? list,
  int? parentId,
}) => showModalBottomSheet<void>(
  context: context,
  isScrollControlled: true,
  builder: (_) => Padding(
    padding: EdgeInsets.only(bottom: MediaQuery.of(context).viewInsets.bottom),
    child: _EditList(list: list, parentId: parentId ?? list?.parentId),
  ),
);

class _EditList extends StatefulWidget {
  const _EditList({this.list, this.parentId});

  final TaskList? list;
  final int? parentId;

  @override
  State<_EditList> createState() => _EditListState();
}

class _EditListState extends State<_EditList> {
  late final _name = TextEditingController(text: widget.list?.name ?? '');
  late int _color = widget.list?.color ?? listColors.first;
  late int? _parent = widget.parentId;
  late ListKind _kind = widget.list?.kind ?? ListKind.list;

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final name = _name.text.trim();
    if (name.isEmpty) return;
    final store = StoreScope.read(context);
    final l = widget.list;
    if (l == null) {
      await store.addList(name, color: _color, parentId: _parent, kind: _kind);
    } else {
      await store.updateList(
        l.copyWith(name: name, color: _color, parentId: _parent, kind: _kind),
      );
    }
    if (mounted) Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    final store = StoreScope.of(context);
    final scheme = Theme.of(context).colorScheme;
    final text = Theme.of(context).textTheme;
    // A list can't sit inside itself or one of its own sub-lists.
    final blocked = widget.list == null
        ? <int>{}
        : store.index.listAndDescendants(widget.list!.id);
    final parents = [
      for (final (l, d) in store.index.listTree())
        if (!l.isProject || _kind != ListKind.project)
          if (!blocked.contains(l.id)) (l, d),
    ];

    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(24, 0, 24, 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              '${widget.list == null ? 'New' : 'Edit'} ${_kind.name}',
              style: text.titleLarge,
            ),
            const SizedBox(height: 12),
            SegmentedButton<ListKind>(
              showSelectedIcon: false,
              segments: const [
                ButtonSegment(
                  value: ListKind.list,
                  label: Text('List'),
                  icon: Icon(Icons.checklist_rounded),
                ),
                ButtonSegment(
                  value: ListKind.folder,
                  label: Text('Folder'),
                  icon: Icon(Icons.folder_outlined),
                ),
                ButtonSegment(
                  value: ListKind.project,
                  label: Text('Project'),
                  icon: Icon(Icons.rocket_launch_outlined),
                ),
              ],
              selected: {_kind},
              onSelectionChanged: (s) => setState(() => _kind = s.first),
            ),
            const SizedBox(height: 8),
            Text(switch (_kind) {
              ListKind.folder => 'Holds lists and projects, like “VibeCoding”.',
              ListKind.project =>
                'Ongoing work with sections, notes and files.',
              _ => 'A simple list of tasks.',
            }, style: text.bodySmall?.copyWith(color: scheme.onSurfaceVariant)),
            const SizedBox(height: 14),
            TextField(
              controller: _name,
              autofocus: widget.list == null,
              textCapitalization: TextCapitalization.sentences,
              onChanged: (_) => setState(() {}),
              onSubmitted: (_) => _save(),
              style: text.titleMedium,
              decoration: InputDecoration(
                hintText: switch (_kind) {
                  ListKind.folder => 'Folder name',
                  ListKind.project => 'Project name',
                  _ => 'List name',
                },
                filled: true,
                fillColor: scheme.surfaceContainerLowest,
                contentPadding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 14,
                ),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(14),
                  borderSide: BorderSide.none,
                ),
              ),
            ),
            const SizedBox(height: 18),
            Text('Colour', style: text.titleSmall),
            const SizedBox(height: 8),
            Wrap(
              spacing: 4,
              runSpacing: 4,
              children: [
                for (final c in listColors)
                  Semantics(
                    selected: c == _color,
                    label: 'Colour',
                    child: InkResponse(
                      onTap: () => setState(() => _color = c),
                      radius: 24,
                      child: SizedBox(
                        width: 44,
                        height: 44,
                        child: Center(
                          child: AnimatedContainer(
                            duration: const Duration(milliseconds: 180),
                            width: c == _color ? 32 : 26,
                            height: c == _color ? 32 : 26,
                            decoration: BoxDecoration(
                              color: Color(c),
                              shape: BoxShape.circle,
                              border: c == _color
                                  ? Border.all(color: scheme.surface, width: 3)
                                  : null,
                              boxShadow: c == _color
                                  ? [
                                      BoxShadow(
                                        color: Color(c),
                                        spreadRadius: 2,
                                        blurRadius: 0,
                                      ),
                                    ]
                                  : null,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 18),
            Text('Inside', style: text.titleSmall),
            const SizedBox(height: 8),
            DropdownButtonFormField<int?>(
              initialValue: _parent,
              isExpanded: true,
              borderRadius: BorderRadius.circular(14),
              decoration: InputDecoration(
                filled: true,
                fillColor: scheme.surfaceContainerLowest,
                contentPadding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 12,
                ),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(14),
                  borderSide: BorderSide.none,
                ),
              ),
              items: [
                const DropdownMenuItem<int?>(
                  value: null,
                  child: Text('Nothing (top level)'),
                ),
                for (final (l, d) in parents)
                  DropdownMenuItem<int?>(
                    value: l.id,
                    child: Row(
                      children: [
                        SizedBox(width: d * 16.0),
                        ListDot(Color(l.color), size: 10),
                        const SizedBox(width: 10),
                        Flexible(
                          child: Text(l.name, overflow: TextOverflow.ellipsis),
                        ),
                      ],
                    ),
                  ),
              ],
              onChanged: (v) => setState(() => _parent = v),
            ),
            const SizedBox(height: 20),
            FilledButton(
              style: FilledButton.styleFrom(
                minimumSize: const Size.fromHeight(52),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(16),
                ),
              ),
              onPressed: _name.text.trim().isEmpty ? null : _save,
              child: Text(
                widget.list == null ? 'Create' : 'Save',
                style: const TextStyle(
                  fontWeight: FontWeight.w600,
                  fontSize: 15,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
