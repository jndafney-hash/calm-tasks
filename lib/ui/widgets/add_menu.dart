import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../drafts/drafts.dart';

import '../task/task_detail_screen.dart';

import '../../core/dates.dart';
import '../appointments/appointments.dart';
import '../habits/edit_habit_screen.dart';
import '../food/food_journal_screen.dart';
import '../habits/goals_ui.dart' show GoalEditor;
import '../home/home_screen.dart';
import '../plants/plants_screen.dart' show AddPlantScreen;
import '../tools/packages_screen.dart';
import '../notes/notes_screen.dart';
import '../settings/test_run_screen.dart';
import '../store_scope.dart';
import '../tools/shopping_screen.dart';
import 'big_add_button.dart';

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
Future<void> addForView(
  BuildContext context,
  int tab, {
  DateTime? day,
  Rect? anchor,
}) {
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
            (c) => newTask(c, day: day),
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
    'projects' => showProjectRadial(context, anchor: anchor),
    _ => newTask(context),
  };
}

/// The + menu: everything you can add, in groups, popping up in a wave.
Future<void> showAddAnything(BuildContext context, {DateTime? day}) =>
    showAddMenu(
      context,
      title: 'Add something',
      groups: {
        'Plan': [
          AddChoice(
            Icons.check_circle_outline_rounded,
            'Task',
            todayModeColor('tasks'),
            (c) => newTask(c, day: day),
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
        ],
        'Life': [
          AddChoice(
            Icons.eco_outlined,
            'Habit',
            const Color(0xFF2E8B6E),
            (c) => Navigator.of(c).push(EditHabitScreen.route()),
          ),
          AddChoice(
            Icons.flag_outlined,
            'Goal',
            const Color(0xFF7A5BC9),
            (c) => Navigator.of(c).push(GoalEditor.route()),
          ),
          AddChoice(
            Icons.restaurant_rounded,
            'Food',
            const Color(0xFFE07A3F),
            (c) => Navigator.of(c).push(FoodJournalScreen.route()),
          ),
          AddChoice(
            Icons.local_florist_outlined,
            'Plant',
            const Color(0xFF4CAF50),
            (c) => Navigator.of(c).push(AddPlantScreen.route()),
          ),
        ],
        'Get': [
          AddChoice(
            Icons.shopping_basket_outlined,
            'Shopping',
            const Color(0xFF0071DC),
            (c) => Navigator.of(c).push(ShoppingScreen.route()),
          ),
          AddChoice(
            Icons.local_shipping_outlined,
            'Package',
            const Color(0xFF8A6BBE),
            (c) => Navigator.of(c).push(PackagesScreen.route()),
          ),
        ],
        'Make': [
          AddChoice(
            Icons.lightbulb_outline_rounded,
            'Test Run idea',
            const Color(0xFFCC8A2E),
            (c) => Navigator.of(c).push(IdeaEditor.route()),
          ),
          // Not new, but always here: words you set aside.
          AddChoice(
            Icons.edit_note_rounded,
            'Drafts',
            const Color(0xFF7A7A7A),
            (c) => Navigator.of(c).push(DraftsScreen.route()),
          ),
        ],
      },
    );

/// A small sheet of round, colored choices that pop in one after another.
Future<void> showAddMenu(
  BuildContext context, {
  required String title,
  List<AddChoice> choices = const [],
  Map<String, List<AddChoice>>? groups,
}) async {
  final g = groups ?? {'': choices};
  var n = 0;
  Widget pop(AddChoice c, BuildContext sheet) {
    final i = n++;
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: 1),
      duration: Duration(milliseconds: 300 + 35 * i),
      curve: Curves.easeOutBack,
      builder: (_, v, child) => Transform.translate(
        offset: Offset(0, 24 * (1 - v)),
        child: Transform.scale(
          scale: 0.6 + 0.4 * v,
          child: Opacity(opacity: v.clamp(0, 1), child: child),
        ),
      ),
      child: _Bubble(choice: c, onTap: () => Navigator.of(sheet).pop(c)),
    );
  }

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
            for (final e in g.entries) ...[
              if (e.key.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.fromLTRB(8, 4, 8, 4),
                  child: Row(
                    children: [
                      Text(
                        e.key.toUpperCase(),
                        style: Theme.of(sheet).textTheme.labelSmall?.copyWith(
                          letterSpacing: 1.2,
                          fontWeight: FontWeight.w800,
                          color: Theme.of(sheet).colorScheme.onSurfaceVariant,
                        ),
                      ),
                      const SizedBox(width: 8),
                      const Expanded(child: Divider()),
                    ],
                  ),
                ),
              Wrap(
                alignment: WrapAlignment.center,
                spacing: 4,
                runSpacing: 8,
                children: [for (final c in e.value) pop(c, sheet)],
              ),
              const SizedBox(height: 6),
            ],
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

/// Projects view +: a layered radial menu. Tap + → an "Add project"
/// bubble pops up above it; hold that bubble → a second layer fans out
/// with Hobby and Goal. All green, the Projects color.
Future<void> showProjectRadial(BuildContext context, {Rect? anchor}) async {
  final size = MediaQuery.sizeOf(context);
  final center = anchor?.center ?? Offset(size.width / 2, size.height - 60);
  final picked = await Navigator.of(context).push<String>(
    PageRouteBuilder(
      opaque: false,
      barrierDismissible: true,
      barrierColor: Colors.black26,
      barrierLabel: 'Close',
      transitionDuration: const Duration(milliseconds: 220),
      reverseTransitionDuration: const Duration(milliseconds: 160),
      pageBuilder: (_, _, _) => _ProjectRadial(center: center),
      transitionsBuilder: (_, a, _, child) =>
          FadeTransition(opacity: a, child: child),
    ),
  );
  if (!context.mounted) return;
  switch (picked) {
    case 'project':
      await newProject(context);
    case 'hobby':
      await newArea(context);
    case 'goal':
      await newArea(context, goal: true);
  }
}

class _ProjectRadial extends StatefulWidget {
  const _ProjectRadial({required this.center});
  final Offset center;

  @override
  State<_ProjectRadial> createState() => _ProjectRadialState();
}

class _ProjectRadialState extends State<_ProjectRadial>
    with TickerProviderStateMixin {
  // First layer pops on open; second fans out on hold.
  late final _pop = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 320),
  )..forward();
  late final _fan = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 360),
  );

  @override
  void dispose() {
    _pop.dispose();
    _fan.dispose();
    super.dispose();
  }

  bool _held = false;

  void _close([String? v]) => Navigator.of(context).pop(v);

  @override
  Widget build(BuildContext context) {
    final c = widget.center;
    // Layer 1: straight up from +. Layer 2: an arc around layer 1.
    final project = c + const Offset(0, -124);
    const r = 96.0;
    final hobby = project + Offset.fromDirection(-2.45, r);
    final goal = project + Offset.fromDirection(-0.69, r);
    return Material(
      type: MaterialType.transparency,
      child: Stack(
        children: [
          Positioned.fill(
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: _close,
            ),
          ),
          // Layer 2.
          AnimatedBuilder(
            animation: _fan,
            builder: (context, _) {
              final t = Curves.easeOutBack.transform(_fan.value);
              Offset at(Offset to) => Offset.lerp(project, to, t)!;
              return Stack(
                children: [
                  if (_fan.value > 0) ...[
                    _RadialBubble(
                      at: at(hobby),
                      scale: 0.5 + 0.5 * t,
                      opacity: _fan.value,
                      size: 58,
                      icon: Icons.palette_outlined,
                      label: 'Hobby',
                      color: hobbyColor,
                      onTap: () => _close('hobby'),
                    ),
                    _RadialBubble(
                      at: at(goal),
                      scale: 0.5 + 0.5 * t,
                      opacity: _fan.value,
                      size: 58,
                      icon: Icons.flag_rounded,
                      label: 'Goal',
                      color: goalColor,
                      onTap: () => _close('goal'),
                    ),
                  ],
                ],
              );
            },
          ),
          // Layer 1.
          AnimatedBuilder(
            animation: _pop,
            builder: (context, _) {
              final t = Curves.easeOutBack.transform(_pop.value);
              return _RadialBubble(
                at: Offset.lerp(c, project, t)!,
                scale: 0.4 + 0.6 * t,
                opacity: _pop.value.clamp(0, 1),
                size: 68,
                icon: Icons.work_outline_rounded,
                label: _held ? 'Project' : 'Add project',
                hint: _held ? null : 'Hold for hobby or goal',
                color: todayModeColor('projects'),
                onTap: () => _close('project'),
                onLongPress: () {
                  HapticFeedback.selectionClick();
                  _fan.forward();
                  setState(() => _held = true);
                },
              );
            },
          ),
        ],
      ),
    );
  }
}

class _RadialBubble extends StatelessWidget {
  const _RadialBubble({
    required this.at,
    required this.scale,
    required this.opacity,
    required this.size,
    required this.icon,
    required this.label,
    required this.color,
    required this.onTap,
    this.hint,
    this.onLongPress,
  });

  final Offset at;
  final double scale;
  final double opacity;
  final double size;
  final IconData icon;
  final String label;
  final String? hint;
  final Color color;
  final VoidCallback onTap;
  final VoidCallback? onLongPress;

  @override
  Widget build(BuildContext context) {
    const w = 150.0;
    return Positioned(
      left: at.dx - w / 2,
      top: at.dy - size / 2,
      width: w,
      child: Opacity(
        opacity: opacity.clamp(0.0, 1.0),
        child: Transform.scale(
          scale: scale,
          alignment: Alignment.topCenter,
          child: GestureDetector(
            onTap: onTap,
            onLongPress: onLongPress,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  width: size,
                  height: size,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: color,
                    boxShadow: [
                      BoxShadow(
                        color: color.withValues(alpha: 0.4),
                        blurRadius: 14,
                        offset: const Offset(0, 4),
                      ),
                    ],
                  ),
                  child: Icon(icon, color: Colors.white, size: size * 0.42),
                ),
                const SizedBox(height: 6),
                DecoratedBox(
                  decoration: BoxDecoration(
                    color: Theme.of(context).colorScheme.surface,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 4,
                    ),
                    child: Column(
                      children: [
                        Text(
                          label,
                          style: Theme.of(context).textTheme.labelLarge
                              ?.copyWith(
                                color: color,
                                fontWeight: FontWeight.w700,
                              ),
                        ),
                        if (hint != null)
                          Text(
                            hint!,
                            style: Theme.of(context).textTheme.labelSmall,
                          ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
