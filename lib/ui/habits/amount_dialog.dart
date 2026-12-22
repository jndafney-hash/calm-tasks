import 'package:material_ui/material_ui.dart';

import '../../core/habits.dart';
import '../store_scope.dart';

/// Enter how much of an amount habit was done on [day].
Future<void> showAmountDialog(
  BuildContext context,
  Habit habit,
  DateTime day,
) async {
  final store = StoreScope.read(context);
  final current = store.habits.valueOn(habit.id, day);
  final c = TextEditingController(
    text: current == 0 ? '' : formatAmount(current),
  );
  final value = await showDialog<double>(
    context: context,
    builder: (d) => AlertDialog(
      title: Text(habit.name),
      content: TextField(
        controller: c,
        autofocus: true,
        keyboardType: const TextInputType.numberWithOptions(decimal: true),
        decoration: InputDecoration(
          hintText: '0',
          suffixText: habit.unit.isEmpty
              ? 'of ${formatAmount(habit.goal)}'
              : '${habit.unit} of ${formatAmount(habit.goal)}',
        ),
        onSubmitted: (v) => Navigator.pop(d, double.tryParse(v) ?? 0),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(d, 0.0),
          child: const Text('Clear'),
        ),
        FilledButton(
          onPressed: () => Navigator.pop(d, double.tryParse(c.text) ?? 0),
          child: const Text('Save'),
        ),
      ],
    ),
  );
  c.dispose();
  if (value != null) await store.setHabitValue(habit.id, day, value);
}
