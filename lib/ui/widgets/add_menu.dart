import 'package:material_ui/material_ui.dart';

import '../../core/dates.dart';
import '../appointments/appointments.dart';
import '../habits/edit_habit_screen.dart';
import '../home/home_screen.dart';
import '../notes/notes_screen.dart';
import '../settings/test_run_screen.dart';
import '../store_scope.dart';
import '../tools/shopping_screen.dart';
import 'big_add_button.dart';
import 'quick_add_sheet.dart';

/// One choice in an add menu.
class AddChoice {
  const AddChoice(this.icon, this.label, this.color, this.run);
  final IconData icon;
  final String label;
  final Color color;
  final void Function(BuildContext) run;
}

/// What the big + does with a plain tap: add the thing you're looking at.
/// [tab]: 0 Today, 1 Calendar, 2 Notes, 3 Habits. On Today it follows
/// the view (Tasks / Projects / Appointments).
Future<void> addForView(BuildContext context, int tab, {DateTime? day}) {
  switch (tab) {
    case 1:
      return showAddMenu(
        context,
        title: day == null ? 'Add' : 'Add on ${headerDate(day)}',
        choices: [
          AddChoice(
            Icons.check_circle_outline_rounded,
            'Task',
            todayModeColor('tasks'),
            (c) => showQuickAdd(c, day: day),
          ),
          AddChoice(
            Icons.event_available_rounded,
            'Appointment',
            todayModeColor('appointments'),
            (c) => showAppointmentSheet(c, day: day),
          ),
        ],
      );
    case 2:
      return newNote(context);
    case 3:
      return Navigator.of(context).push(EditHabitScreen.route());
  }
  final mode = StoreScope.read(context).pref('today_mode') ?? 'tasks';
  return switch (mode) {
    'appointments' => showAppointmentSheet(context),
    'projects' => showAddMenu(
      context,
      title: 'New…',
      choices: [
        AddChoice(
          Icons.work_outline_rounded,
          'Project',
          todayModeColor('projects'),
          (c) => newProject(c),
        ),
        AddChoice(
          Icons.palette_outlined,
          'Hobby',
          todayModeColor('projects'),
          (c) => newArea(c),
        ),
        AddChoice(
          Icons.flag_rounded,
          'Goal',
          goalColor,
          (c) => newArea(c, goal: true),
        ),
      ],
    ),
    _ => showQuickAdd(context),
  };
}

/// Long-press on +: add anything, from anywhere.
Future<void> showAddAnything(BuildContext context, {DateTime? day}) =>
    showAddMenu(
      context,
      title: 'Add anything',
      choices: [
        AddChoice(
          Icons.check_circle_outline_rounded,
          'Task',
          todayModeColor('tasks'),
          (c) => showQuickAdd(c, day: day),
        ),
        AddChoice(
          Icons.event_available_rounded,
          'Appointment',
          todayModeColor('appointments'),
          (c) => showAppointmentSheet(c, day: day),
        ),
        AddChoice(
          Icons.work_outline_rounded,
          'Project',
          todayModeColor('projects'),
          (c) => newProject(c),
        ),
        AddChoice(
          Icons.sticky_note_2_outlined,
          'Note',
          const Color(0xFFC98A2E),
          (c) => newNote(c),
        ),
        AddChoice(
          Icons.eco_outlined,
          'Habit',
          const Color(0xFF2E8B6E),
          (c) => Navigator.of(c).push(EditHabitScreen.route()),
        ),
        AddChoice(
          Icons.shopping_basket_outlined,
          'Shopping',
          const Color(0xFF0071DC),
          (c) => Navigator.of(c).push(ShoppingScreen.route()),
        ),
        AddChoice(
          Icons.lightbulb_outline_rounded,
          'Test Run idea',
          const Color(0xFFCC8A2E),
          (c) => Navigator.of(c).push(IdeaEditor.route()),
        ),
      ],
    );

/// A small sheet of round, colored choices that pop in one after another.
Future<void> showAddMenu(
  BuildContext context, {
  required String title,
  required List<AddChoice> choices,
}) async {
  final picked = await showModalBottomSheet<AddChoice>(
    context: context,
    showDragHandle: true,
    builder: (sheet) => SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(12, 0, 12, 20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(title, style: Theme.of(sheet).textTheme.titleLarge),
            const SizedBox(height: 16),
            Wrap(
              alignment: WrapAlignment.center,
              spacing: 4,
              runSpacing: 10,
              children: [
                for (final (i, c) in choices.indexed)
                  TweenAnimationBuilder<double>(
                    tween: Tween(begin: 0, end: 1),
                    duration: Duration(milliseconds: 260 + 40 * i),
                    curve: Curves.easeOutBack,
                    builder: (_, v, child) => Transform.scale(
                      scale: 0.6 + 0.4 * v,
                      child: Opacity(opacity: v.clamp(0, 1), child: child),
                    ),
                    child: _Bubble(
                      choice: c,
                      onTap: () => Navigator.of(sheet).pop(c),
                    ),
                  ),
              ],
            ),
          ],
        ),
      ),
    ),
  );
  if (picked != null && context.mounted) picked.run(context);
}

class _Bubble extends StatelessWidget {
  const _Bubble({required this.choice, required this.onTap});
  final AddChoice choice;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => SizedBox(
    width: 86,
    child: InkWell(
      borderRadius: BorderRadius.circular(20),
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 6),
        child: Column(
          children: [
            Container(
              width: 52,
              height: 52,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: choice.color.withValues(alpha: 0.14),
                border: Border.all(color: choice.color.withValues(alpha: 0.4)),
              ),
              child: Icon(choice.icon, color: choice.color, size: 26),
            ),
            const SizedBox(height: 6),
            Text(
              choice.label,
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.labelMedium
                  ?.copyWith(fontSize: 12.5),
            ),
          ],
        ),
      ),
    ),
  );
}
