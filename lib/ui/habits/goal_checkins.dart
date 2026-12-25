import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/daily_lines.dart' show DailyLine;
import '../home/daily_card.dart' show SaveLineButton;

import '../../core/dates.dart';
import '../../core/goal_words.dart';
import '../../core/goals.dart';
import '../../data/goals.dart';
import '../../platform/file_vault.dart';
import '../store_scope.dart';
import '../widgets/bubble_card.dart';
import 'goal_board.dart';
import 'goals_ui.dart';
import '../voice.dart';

/// Tests swap this to skip the system file picker.
FileVault goalVault = FileVault();

bool isImagePath(String p) =>
    RegExp(r'\.(png|jpe?g|webp|gif|heic)$', caseSensitive: false).hasMatch(p);
bool isVideoPath(String p) =>
    RegExp(r'\.(mp4|mov|m4v|webm|3gp|mkv)$', caseSensitive: false).hasMatch(p);

String _date(DateTime d) => '${weekdayShort(d)}, ${monthShort(d)} ${d.day}';

/// Today's quote for a goal, in a soft card.
class GoalQuoteCard extends StatelessWidget {
  const GoalQuoteCard({super.key, required this.name, this.compact = false});
  final String name;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final q = quoteFor(name, StoreScope.of(context).now);
    // A cream slip taped to the cork (build 213).
    return PaperNote(
      key: const ValueKey('goal-quote'),
      tape: true,
      tilt: -0.016,
      padding: EdgeInsets.zero,
      child: Padding(
        padding: EdgeInsets.fromLTRB(
          14,
          compact ? 12 : 16,
          14,
          compact ? 10 : 14,
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(
              Icons.format_quote_rounded,
              color: goalGreen,
              size: compact ? 22 : 28,
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    q.text,
                    style: TextStyle(
                      fontSize: compact ? 14 : 16,
                      fontStyle: FontStyle.italic,
                      fontWeight: FontWeight.w600,
                      height: 1.3,
                    ),
                  ),
                  if (q.by.isNotEmpty)
                    Padding(
                      padding: const EdgeInsets.only(top: 4),
                      child: Text(
                        '— ${q.by}',
                        style: TextStyle(
                          fontSize: 12,
                          color: faintInkOf(context),
                        ),
                      ),
                    ),
                ],
              ),
            ),
            // Build 332: keep it in Notes › Jokes & Quotes.
            SaveLineButton(
              kind: 'q',
              line: DailyLine(
                'goal-${q.text.toLowerCase().replaceAll(RegExp('[^a-z]'), '')}',
                'goals',
                q.text,
                q.by,
              ),
              color: goalGreen,
            ),
          ],
        ),
      ),
    );
  }
}

/// A picture, video or file from a check-in: tap to open.
class GoalFileThumb extends StatelessWidget {
  const GoalFileThumb({
    super.key,
    required this.path,
    this.size = 72,
    this.onRemove,
  });
  final String path;
  final double size;
  final VoidCallback? onRemove;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final name = path.split('/').last.replaceFirst(RegExp(r'^\d+_'), '');
    Widget icon(IconData i) => Column(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        Icon(i, color: goalGreen),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 4),
          child: Text(
            name,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(fontSize: 10),
          ),
        ),
      ],
    );
    return Stack(
      clipBehavior: Clip.none,
      children: [
        InkWell(
          borderRadius: BorderRadius.circular(14),
          onTap: () => goalVault.open(path),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(14),
            child: Container(
              width: size,
              height: size,
              color: scheme.surfaceContainerHigh,
              child: isImagePath(path)
                  ? Image.file(
                      File(path),
                      fit: BoxFit.cover,
                      cacheWidth: (size * 3).round(),
                      errorBuilder: (_, _, _) =>
                          icon(Icons.broken_image_outlined),
                    )
                  : icon(
                      isVideoPath(path)
                          ? Icons.play_circle_rounded
                          : Icons.insert_drive_file_rounded,
                    ),
            ),
          ),
        ),
        if (onRemove != null)
          Positioned(
            top: -6,
            right: -6,
            child: Material(
              color: scheme.surface,
              shape: const CircleBorder(),
              elevation: 1,
              child: InkWell(
                customBorder: const CircleBorder(),
                onTap: onRemove,
                child: const Padding(
                  padding: EdgeInsets.all(3),
                  child: Icon(Icons.close_rounded, size: 16),
                ),
              ),
            ),
          ),
      ],
    );
  }
}

/// INSPIRATION: pictures of where you're headed.
class InspirationStrip extends StatelessWidget {
  const InspirationStrip({super.key, required this.goal});
  final HabitGoal goal;

  @override
  Widget build(BuildContext context) {
    final goals = GoalStore.of(StoreScope.read(context));
    final scheme = Theme.of(context).colorScheme;
    final g = goal;
    Future<void> add() async {
      final picked = await goalVault.pickGoalFiles(type: FileType.image);
      if (picked.isEmpty) return;
      final now = goals.goal(g.id) ?? g;
      await goals.update(
        now.copyWith(inspiration: [...now.inspiration, ...picked]),
      );
    }

    return Column(
      key: const ValueKey('goal-inspiration'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            const Icon(Icons.auto_awesome_rounded, size: 18, color: goalGreen),
            const SizedBox(width: 6),
            Expanded(
              child: Text(
                'Inspiration',
                style: Theme.of(context).textTheme.titleMedium,
              ),
            ),
            TextButton.icon(
              key: const ValueKey('add-inspiration'),
              style: TextButton.styleFrom(foregroundColor: goalGreen),
              onPressed: add,
              icon: const Icon(Icons.add_photo_alternate_rounded, size: 18),
              label: const Text('Add'),
            ),
          ],
        ),
        if (g.inspiration.isEmpty)
          Text(
            'Pictures of where you’re headed: a look, a place, a feeling.',
            style: TextStyle(color: scheme.onSurfaceVariant),
          )
        else
          SizedBox(
            height: 128,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.only(top: 6, right: 6),
              itemCount: g.inspiration.length,
              separatorBuilder: (_, _) => const SizedBox(width: 10),
              itemBuilder: (_, i) {
                final p = g.inspiration[i];
                return GoalFileThumb(
                  path: p,
                  size: 116,
                  onRemove: () async {
                    final now = goals.goal(g.id) ?? g;
                    await goals.update(
                      now.copyWith(
                        inspiration: [...now.inspiration]..remove(p),
                      ),
                    );
                    await goalVault.deleteAll([p]);
                  },
                );
              },
            ),
          ),
      ],
    );
  }
}

/// How often: Off, Daily, Weekly, Every 2 weeks, Monthly, or custom days.
Future<int?> pickCheckInEvery(BuildContext context, int current) =>
    showModalBottomSheet<int>(
      context: context,
      showDragHandle: true,
      builder: (sheet) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Padding(
              padding: EdgeInsets.fromLTRB(20, 0, 20, 8),
              child: Text(
                'Check in how often?',
                style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800),
              ),
            ),
            for (final (d, l) in checkInChoices)
              ListTile(
                key: ValueKey('every-$d'),
                leading: Icon(
                  d == current
                      ? Icons.radio_button_checked_rounded
                      : Icons.radio_button_off_rounded,
                  color: goalGreen,
                ),
                title: Text(l),
                onTap: () => Navigator.of(sheet).pop(d),
              ),
            ListTile(
              key: const ValueKey('every-custom'),
              leading: const Icon(Icons.tune_rounded, color: goalGreen),
              title: Text(
                checkInChoices.any((c) => c.$1 == current)
                    ? 'Custom…'
                    : 'Custom · ${everyLabel(current)}',
              ),
              onTap: () async {
                final c = TextEditingController(
                  text: current > 0 ? '$current' : '',
                );
                final v = await showDialog<int>(
                  context: sheet,
                  builder: (d) => AlertDialog(
                    title: const Text('Every how many days?'),
                    content: TextField(
                      key: const ValueKey('every-days'),
                      controller: c,
                      keyboardType: TextInputType.number,
                      decoration: const InputDecoration(suffixText: 'days'),
                    ),
                    actions: [
                      TextButton(
                        onPressed: () => Navigator.of(d).pop(),
                        child: const Text('Cancel'),
                      ),
                      FilledButton(
                        key: const ValueKey('every-days-ok'),
                        onPressed: () =>
                            Navigator.of(d).pop(int.tryParse(c.text.trim())),
                        child: const Text('Set'),
                      ),
                    ],
                  ),
                );
                if (v != null && v > 0 && sheet.mounted) {
                  Navigator.of(sheet).pop(v.clamp(1, 365));
                }
              },
            ),
            const SizedBox(height: 8),
          ],
        ),
      ),
    );

/// CHECK-INS on the goal's page: how often, when the next is due, the
/// Check in button, and every check-in so far (newest first).
class CheckInSection extends StatelessWidget {
  const CheckInSection({super.key, required this.goal});
  final HabitGoal goal;

  @override
  Widget build(BuildContext context) {
    final store = StoreScope.of(context);
    final goals = GoalStore.of(store);
    final scheme = Theme.of(context).colorScheme;
    final g = goal;
    final today = dayOf(store.now);
    final next = g.nextCheckIn(today);
    final due = g.checkInDue(today);
    return Column(
      key: const ValueKey('goal-checkins'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            const Icon(Icons.event_repeat_rounded, size: 18, color: goalGreen),
            const SizedBox(width: 6),
            Expanded(
              child: Text(
                'Check-ins',
                style: Theme.of(context).textTheme.titleMedium,
              ),
            ),
            ActionChip(
              key: const ValueKey('checkin-every'),
              shape: const StadiumBorder(),
              avatar: const Icon(Icons.schedule_rounded, size: 16),
              label: Text(everyLabel(g.every)),
              onPressed: () async {
                final v = await pickCheckInEvery(context, g.every);
                if (v != null) {
                  await goals.update(
                    (goals.goal(g.id) ?? g).copyWith(every: v),
                  );
                }
              },
            ),
          ],
        ),
        const SizedBox(height: 6),
        BubbleCard(
          tint: due ? goalGreen : null,
          strength: due ? 0.6 : 0.3,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(14, 12, 12, 12),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    g.every == 0
                        ? 'Set how often to check in (weekly suits most goals). '
                              'You can still check in any time.'
                        : due
                        ? 'Check-in due ${next == today ? 'today' : 'since ${_date(next!)}'}'
                        : 'Next check-in ${_date(next!)}',
                    style: TextStyle(
                      fontWeight: due ? FontWeight.w800 : FontWeight.w500,
                      color: due ? null : scheme.onSurfaceVariant,
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                FilledButton.icon(
                  key: const ValueKey('goal-checkin'),
                  style: FilledButton.styleFrom(
                    backgroundColor: goalGreen,
                    foregroundColor: Colors.white,
                    shape: const StadiumBorder(),
                  ),
                  onPressed: () => showGoalCheckIn(context, g),
                  icon: const Icon(Icons.add_task_rounded, size: 18),
                  label: const Text('Check in'),
                ),
              ],
            ),
          ),
        ),
        for (final l in g.logs.reversed)
          Padding(
            padding: const EdgeInsets.only(top: 10),
            child: GoalLogCard(goal: g, log: l),
          ),
      ],
    );
  }
}

class GoalLogCard extends StatelessWidget {
  const GoalLogCard({super.key, required this.goal, required this.log});
  final HabitGoal goal;
  final GoalLog log;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final l = log;
    final h = l.at.hour % 12 == 0 ? 12 : l.at.hour % 12;
    final time =
        '$h:${l.at.minute.toString().padLeft(2, '0')} ${l.at.hour < 12 ? 'AM' : 'PM'}';
    return BubbleCard(
      key: ValueKey('goal-log-${l.at.millisecondsSinceEpoch}'),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(14, 10, 6, 12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const Icon(
                  Icons.check_circle_rounded,
                  size: 18,
                  color: goalGreen,
                ),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    [
                      '${_date(l.at)} · $time',
                      if (l.value != null)
                        '${_fmt(l.value!)} ${goal.unit}'.trim(),
                    ].join(' · '),
                    style: const TextStyle(fontWeight: FontWeight.w700),
                  ),
                ),
                PopupMenuButton<String>(
                  tooltip: 'More',
                  icon: const Icon(Icons.more_horiz_rounded, size: 20),
                  onSelected: (_) async {
                    final goals = GoalStore.of(StoreScope.read(context));
                    await goals.removeLog(goal.id, l.at);
                    await goalVault.deleteAll(l.files);
                  },
                  itemBuilder: (_) => const [
                    PopupMenuItem(
                      value: 'delete',
                      child: Text('Delete check-in'),
                    ),
                  ],
                ),
              ],
            ),
            if (l.note.isNotEmpty)
              Padding(
                padding: const EdgeInsets.fromLTRB(0, 2, 8, 0),
                child: Text(l.note),
              ),
            if (l.files.isNotEmpty) ...[
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [for (final f in l.files) GoalFileThumb(path: f)],
              ),
            ],
            if (l.note.isEmpty && l.files.isEmpty && l.value == null)
              Text(
                'Checked in',
                style: TextStyle(color: scheme.onSurfaceVariant),
              ),
          ],
        ),
      ),
    );
  }
}

String _fmt(double v) =>
    v == v.roundToDouble() ? v.toInt().toString() : v.toStringAsFixed(1);

/// The check-in sheet: today's quote and tips, how it's going, pictures,
/// videos or files, and a reading if the goal has one.
Future<void> showGoalCheckIn(BuildContext context, HabitGoal goal) =>
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (_) => _CheckInSheet(goal: goal),
    );

class _CheckInSheet extends StatefulWidget {
  const _CheckInSheet({required this.goal});
  final HabitGoal goal;

  @override
  State<_CheckInSheet> createState() => _CheckInSheetState();
}

class _CheckInSheetState extends State<_CheckInSheet> {
  final _note = TextEditingController();
  final _value = TextEditingController();
  List<String> _files = [];
  bool _saved = false;

  @override
  void dispose() {
    // Canceled: the files copied for it go too.
    if (!_saved && _files.isNotEmpty) goalVault.deleteAll(_files);
    _note.dispose();
    _value.dispose();
    super.dispose();
  }

  Future<void> _add(FileType type) async {
    final p = await goalVault.pickGoalFiles(type: type);
    if (p.isEmpty || !mounted) return;
    setState(() => _files = [..._files, ...p]);
  }

  Future<void> _save() async {
    final goals = GoalStore.of(StoreScope.read(context));
    final nav = Navigator.of(context);
    final messenger = ScaffoldMessenger.of(context);
    _saved = true;
    await goals.addLog(
      widget.goal.id,
      note: _note.text,
      files: _files,
      value: double.tryParse(_value.text.trim().replaceAll(',', '.')),
    );
    nav.pop();
    messenger
      ..hideCurrentSnackBar()
      ..showSnackBar(
        const SnackBar(
          persist: false,
          content: Text('Checked in ✓ Keep going'),
        ),
      );
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final g = widget.goal;
    final today = StoreScope.of(context).now;
    final tips = tipsFor(g.name, today);
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: DraggableScrollableSheet(
        expand: false,
        initialChildSize: 0.85,
        maxChildSize: 0.95,
        builder: (_, scroll) => ListView(
          controller: scroll,
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 28),
          children: [
            Text(
              'Check in',
              style: Theme.of(context).textTheme.headlineSmall
                  ?.copyWith(fontWeight: FontWeight.w800),
            ),
            Text(g.name, style: TextStyle(color: scheme.onSurfaceVariant)),
            const SizedBox(height: 12),
            GoalQuoteCard(name: g.name, compact: true),
            const SizedBox(height: 10),
            BubbleCard(
              key: const ValueKey('goal-tips'),
              child: Padding(
                padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Icon(
                          Icons.lightbulb_rounded,
                          size: 18,
                          color: Colors.amber.shade700,
                        ),
                        const SizedBox(width: 6),
                        const Text(
                          'TIPS',
                          style: TextStyle(
                            fontWeight: FontWeight.w800,
                            letterSpacing: 1,
                          ),
                        ),
                      ],
                    ),
                    for (final t in tips)
                      Padding(
                        padding: const EdgeInsets.only(top: 6),
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Text('•  '),
                            Expanded(child: Text(t)),
                          ],
                        ),
                      ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 16),
            TextField(
              key: const ValueKey('checkin-note'),
              controller: _note,
              minLines: 3,
              maxLines: 8,
              textCapitalization: TextCapitalization.sentences,
              decoration: InputDecoration(
                suffixIcon: micSuffix(context, _note),
                labelText: 'How’s it going?',
                hintText: 'What changed, what helped, how you feel…',
                alignLabelWithHint: true,
                border: OutlineInputBorder(),
              ),
            ),
            if (g.measurable) ...[
              const SizedBox(height: 12),
              TextField(
                key: const ValueKey('checkin-value'),
                controller: _value,
                keyboardType: const TextInputType.numberWithOptions(
                  decimal: true,
                ),
                decoration: InputDecoration(
                  labelText: 'Where you are now (optional)',
                  suffixText: g.unit,
                  border: const OutlineInputBorder(),
                ),
              ),
            ],
            const SizedBox(height: 12),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                ActionChip(
                  key: const ValueKey('checkin-photo'),
                  shape: const StadiumBorder(),
                  avatar: const Icon(Icons.photo_camera_rounded, size: 18),
                  label: const Text('Photos'),
                  onPressed: () => _add(FileType.image),
                ),
                ActionChip(
                  key: const ValueKey('checkin-video'),
                  shape: const StadiumBorder(),
                  avatar: const Icon(Icons.videocam_rounded, size: 18),
                  label: const Text('Videos'),
                  onPressed: () => _add(FileType.video),
                ),
                ActionChip(
                  key: const ValueKey('checkin-file'),
                  shape: const StadiumBorder(),
                  avatar: const Icon(Icons.attach_file_rounded, size: 18),
                  label: const Text('Files'),
                  onPressed: () => _add(FileType.any),
                ),
              ],
            ),
            if (_files.isNotEmpty) ...[
              const SizedBox(height: 12),
              Wrap(
                spacing: 10,
                runSpacing: 10,
                children: [
                  for (final f in _files)
                    GoalFileThumb(
                      path: f,
                      onRemove: () {
                        setState(() => _files = [..._files]..remove(f));
                        goalVault.deleteAll([f]);
                      },
                    ),
                ],
              ),
            ],
            const SizedBox(height: 18),
            FilledButton.icon(
              key: const ValueKey('checkin-save'),
              style: FilledButton.styleFrom(
                backgroundColor: goalGreen,
                foregroundColor: Colors.white,
                minimumSize: const Size.fromHeight(50),
                shape: const StadiumBorder(),
              ),
              onPressed: _save,
              icon: const Icon(Icons.check_rounded),
              label: const Text('Save check-in'),
            ),
          ],
        ),
      ),
    );
  }
}

/// For the day's summary: goals checked in on [day], and (today) the
/// ones whose check-in is due.
class GoalCheckInsSummary extends StatelessWidget {
  const GoalCheckInsSummary({super.key, required this.day});
  final DateTime day;

  @override
  Widget build(BuildContext context) {
    final store = StoreScope.of(context);
    final goals = GoalStore.of(store);
    return ListenableBuilder(
      listenable: goals,
      builder: (context, _) {
        final d = dayOf(day);
        final isToday = d == dayOf(store.now);
        final logged = [
          for (final g in goals.goals)
            for (final l in g.logsOn(d)) (g, l),
        ];
        final due = isToday ? goals.checkInsDue(d) : const <HabitGoal>[];
        final dueLeft = [
          for (final g in due)
            if (g.logsOn(d).isEmpty) g,
        ];
        if (logged.isEmpty && dueLeft.isEmpty) return const SizedBox.shrink();
        return Padding(
          padding: const EdgeInsets.only(top: 12),
          child: BubbleCard(
            key: const ValueKey('summary-goal-checkins'),
            tint: goalGreen,
            strength: 0.5,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      const Icon(
                        Icons.flag_rounded,
                        size: 18,
                        color: goalGreen,
                      ),
                      const SizedBox(width: 6),
                      Text(
                        'GOAL CHECK-INS · ${logged.length}',
                        style: Theme.of(context).textTheme.labelLarge?.copyWith(
                          fontWeight: FontWeight.w800,
                          letterSpacing: 0.8,
                        ),
                      ),
                    ],
                  ),
                  for (final (g, l) in logged)
                    InkWell(
                      onTap: () =>
                          Navigator.of(context).push(GoalScreen.route(g.id)),
                      child: Padding(
                        padding: const EdgeInsets.only(top: 8),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              g.name,
                              style: const TextStyle(
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            if (l.note.isNotEmpty)
                              Text(
                                l.note,
                                maxLines: 3,
                                overflow: TextOverflow.ellipsis,
                              ),
                            if (l.files.isNotEmpty)
                              Padding(
                                padding: const EdgeInsets.only(top: 6),
                                child: Wrap(
                                  spacing: 6,
                                  runSpacing: 6,
                                  children: [
                                    for (final f in l.files.take(4))
                                      GoalFileThumb(path: f, size: 56),
                                  ],
                                ),
                              ),
                          ],
                        ),
                      ),
                    ),
                  for (final g in dueLeft)
                    Padding(
                      padding: const EdgeInsets.only(top: 8),
                      child: Row(
                        children: [
                          Expanded(
                            child: Text(
                              '${g.name} · check-in due',
                              style: const TextStyle(
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                          TextButton(
                            key: ValueKey('summary-checkin-${g.id}'),
                            style: TextButton.styleFrom(
                              foregroundColor: goalGreen,
                            ),
                            onPressed: () => showGoalCheckIn(context, g),
                            child: const Text('Check in'),
                          ),
                        ],
                      ),
                    ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}
