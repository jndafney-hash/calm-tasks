import 'package:material_ui/material_ui.dart';

import '../settings/test_run_link.dart';

import '../../core/habit_log.dart';
import '../store_scope.dart';
import 'habit_pickers.dart';
import 'habit_style.dart';

/// Every habit category: tap to edit, + to add.
class CategoriesScreen extends StatelessWidget {
  const CategoriesScreen({super.key});

  static Route<void> route() =>
      MaterialPageRoute(builder: (_) => const CategoriesScreen());

  @override
  Widget build(BuildContext context) {
    final store = StoreScope.of(context);
    final scheme = Theme.of(context).colorScheme;
    final cats = store.categories;
    return Scaffold(
      appBar: AppBar(title: const Text('Habit categories')),
      floatingActionButton: FloatingActionButton.extended(
        shape: const StadiumBorder(),
        onPressed: () => Navigator.of(context).push(EditCategoryScreen.route()),
        icon: const Icon(Icons.add_rounded),
        label: const Text('New category'),
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 120),
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(4, 0, 4, 12),
            child: Text(
              'A category groups habits and decides what new habits in it '
              'log: done or not, an amount, or fields like distance and time.',
              style: TextStyle(color: scheme.onSurfaceVariant),
            ),
          ),
          for (final c in cats)
            Card(
              margin: const EdgeInsets.only(bottom: 10),
              child: ListTile(
                contentPadding: const EdgeInsets.fromLTRB(16, 6, 12, 6),
                leading: _CategoryBadge(c),
                title: Text(c.name),
                subtitle: Text(categorySummary(c)),
                trailing: Text(
                  '${store.habits.habits.where((h) => h.categoryId == c.id && !h.archived).length}',
                  style: TextStyle(
                    color: scheme.onSurfaceVariant,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                onTap: () =>
                    Navigator.of(context)
                        .push(EditCategoryScreen.route(category: c)),
              ),
            ),
          TestRunLink(page: 'Habits · Categories'),
        ],
      ),
    );
  }
}

/// "Done or not", "An amount (kcal)", "Distance, Time"…
String categorySummary(HabitCategory c) {
  final parts = <String>[
    if (c.amount)
      c.unit.isEmpty ? 'An amount' : 'An amount (${c.unit})'
    else if (c.measures.isEmpty)
      'Done or not',
    ...c.measures.map((m) => m.name),
  ];
  return parts.join(', ');
}

class _CategoryBadge extends StatelessWidget {
  const _CategoryBadge(this.c);
  final HabitCategory c;

  @override
  Widget build(BuildContext context) => Container(
    width: 42,
    height: 42,
    decoration: BoxDecoration(
      color: Color(c.color).withValues(alpha: 0.16),
      borderRadius: BorderRadius.circular(14),
    ),
    child: Icon(
      habitIcons[c.icon.clamp(0, habitIcons.length - 1)],
      color: Color(c.color),
    ),
  );
}

/// Create or edit a category. Pops with the saved category.
class EditCategoryScreen extends StatefulWidget {
  const EditCategoryScreen({super.key, this.category});

  final HabitCategory? category;

  static Route<HabitCategory> route({HabitCategory? category}) =>
      MaterialPageRoute(
        fullscreenDialog: true,
        builder: (_) => EditCategoryScreen(category: category),
      );

  @override
  State<EditCategoryScreen> createState() => _EditCategoryScreenState();
}

class _EditCategoryScreenState extends State<EditCategoryScreen> {
  late final HabitCategory? _c = widget.category;
  late final _name = TextEditingController(text: _c?.name ?? '');
  late final _unit = TextEditingController(text: _c?.unit ?? '');
  late int _icon = _c?.icon ?? 0;
  late int _color = _c?.color ?? habitColors[3];
  late bool _amount = _c?.amount ?? false;
  late List<Measure> _measures = _c?.measures ?? const [];

  @override
  void dispose() {
    _name.dispose();
    _unit.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final store = StoreScope.read(context);
    final nav = Navigator.of(context);
    final next = (_c ?? HabitCategory(id: 0, name: '', color: _color)).copyWith(
      name: _name.text.trim(),
      icon: _icon,
      color: _color,
      amount: _amount,
      unit: _amount ? _unit.text.trim() : '',
      measures: _measures,
    );
    if (_c == null) {
      nav.pop(await store.addCategory(next));
    } else {
      await store.updateCategory(next);
      nav.pop(next);
    }
  }

  Future<void> _delete() async {
    final store = StoreScope.read(context);
    final nav = Navigator.of(context);
    final n = store.habits.habits.where((h) => h.categoryId == _c!.id).length;
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text('Delete “${_c!.name}”?'),
        content: Text(
          n == 0
              ? 'No habits use it.'
              : 'Its $n habit${n == 1 ? '' : 's'} stay, without a category.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    if (ok != true) return;
    await store.deleteCategory(_c!.id);
    nav.pop();
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final text = Theme.of(context).textTheme;
    final color = Color(_color);
    return Scaffold(
      appBar: AppBar(
        title: Text(_c == null ? 'New category' : 'Edit category'),
        actions: [
          if (_c != null)
            IconButton(
              tooltip: 'Delete category',
              onPressed: _delete,
              icon: const Icon(Icons.delete_outline_rounded),
            ),
          Padding(
            padding: const EdgeInsets.only(right: 12),
            child: FilledButton(
              onPressed: _name.text.trim().isEmpty ? null : _save,
              child: const Text('Save'),
            ),
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(20, 8, 20, 48),
        children: [
          Row(
            children: [
              Container(
                width: 56,
                height: 56,
                decoration: BoxDecoration(
                  color: color.withValues(alpha: 0.16),
                  borderRadius: BorderRadius.circular(18),
                ),
                child: Icon(habitIcons[_icon], color: color, size: 28),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: TextField(
                  controller: _name,
                  textCapitalization: TextCapitalization.words,
                  onChanged: (_) => setState(() {}),
                  style: text.titleLarge,
                  decoration: boxedInput(scheme, 'Name, e.g. Sleep'),
                ),
              ),
            ],
          ),
          editorLabel(context, 'Icon'),
          IconPicker(
            icon: _icon,
            color: color,
            onChanged: (i) => setState(() => _icon = i),
          ),
          editorLabel(context, 'Color'),
          ColorPicker(
            color: _color,
            onChanged: (c) => setState(() => _color = c),
          ),
          editorLabel(context, 'New habits here count'),
          SegmentedButton<bool>(
            showSelectedIcon: false,
            segments: const [
              ButtonSegment(
                value: false,
                label: Text('Done or not'),
                icon: Icon(Icons.check_circle_outline_rounded),
              ),
              ButtonSegment(
                value: true,
                label: Text('An amount'),
                icon: Icon(Icons.water_drop_outlined),
              ),
            ],
            selected: {_amount},
            onSelectionChanged: (s) => setState(() => _amount = s.first),
          ),
          if (_amount) ...[
            const SizedBox(height: 12),
            TextField(
              controller: _unit,
              decoration: boxedInput(scheme, 'Unit: glasses, kcal, pages…'),
            ),
          ],
          editorLabel(context, 'Fields to fill in when logging'),
          MeasuresEditor(
            measures: _measures,
            color: color,
            onChanged: (m) => setState(() => _measures = m),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(4, 12, 4, 0),
            child: Text(
              'These are the starting point for new habits in this category; '
              'each habit can still change its own. Habits you already have '
              'keep their fields.',
              style: text.bodySmall?.copyWith(color: scheme.onSurfaceVariant),
            ),
          ),
          TestRunLink(
            page: _c == null
                ? 'Habits · New category'
                : 'Habits · Edit category',
          ),
        ],
      ),
    );
  }
}
