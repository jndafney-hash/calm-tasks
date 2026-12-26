import 'package:material_ui/material_ui.dart';

import '../../core/testrun.dart';
import '../../data/task_store.dart';
import '../../data/test_run.dart';
import '../store_scope.dart';
import '../habits/habit_detail_screen.dart';
import '../notes/note_editor_screen.dart';
import '../plants/plants_screen.dart';
import '../tools/packages_screen.dart';
import '../tools/shopping_screen.dart';
import '../task/task_detail_screen.dart';

/// The route that shows where an idea came from (`task:12`, `note:4`,
/// `habit:3`, `log:9`, `plant:<id>`…), or null (typed in Test Run, or
/// gone since).
Route<void>? sourceRoute(TaskStore store, String key) {
  final i = key.indexOf(':');
  if (i < 0) return null;
  final kind = key.substring(0, i), id = key.substring(i + 1);
  final n = int.tryParse(id);
  switch (kind) {
    case 'task':
      return n != null && store.index.task(n) != null
          ? TaskDetailScreen.route(n)
          : null;
    case 'note':
      return n != null && store.allNotes.any((x) => x.id == n)
          ? NoteEditorScreen.route(n)
          : null;
    case 'habit':
      return n != null && store.habits.habits.any((h) => h.id == n)
          ? HabitDetailScreen.route(n)
          : null;
    case 'log':
      final e = store.allEntries.where((e) => e.id == n).firstOrNull;
      return e == null ? null : HabitDetailScreen.route(e.habitId);
    case 'plant':
      return PlantDetailScreen.route(id);
    case 'shopping':
      return ShoppingScreen.route();
    case 'package':
      return PackagesScreen.route();
  }
  return null;
}

/// "From: Appointment ›": opens the source when there is one.
class SourceLink extends StatelessWidget {
  const SourceLink({
    super.key,
    required this.store,
    required this.ideaKey,
    required this.label,
  });

  final TaskStore store;
  final String ideaKey;
  final String label;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final route = sourceRoute(store, ideaKey);
    final style = TextStyle(fontSize: 12, color: scheme.onSurfaceVariant);
    if (route == null) return Text('From: $label', style: style);
    return InkWell(
      borderRadius: BorderRadius.circular(6),
      onTap: () => Navigator.of(context).push(route),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 4),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text('From: ', style: style),
            Flexible(
              child: Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: style.copyWith(
                  color: scheme.primary,
                  fontWeight: FontWeight.w600,
                  decoration: TextDecoration.underline,
                  decorationColor: scheme.primary,
                ),
              ),
            ),
            Icon(Icons.chevron_right_rounded, size: 16, color: scheme.primary),
          ],
        ),
      ),
    );
  }
}

/// "#2" (or "Set order"): tap to pick its queue number.
class QueueChip extends StatelessWidget {
  const QueueChip({super.key, required this.run, required this.id});

  final TestRun run;
  final String id;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final n = run.queue[id];
    return Tooltip(
      message: 'Queue order',
      child: InkWell(
        customBorder: const StadiumBorder(),
        onTap: () => pickQueue(context, run, id),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
          decoration: ShapeDecoration(
            shape: const StadiumBorder(),
            color: n == null
                ? scheme.surfaceContainerHigh
                : scheme.primaryContainer,
          ),
          child: Text(
            n == null ? 'Set order' : '#$n',
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w700,
              color: n == null
                  ? scheme.onSurfaceVariant
                  : scheme.onPrimaryContainer,
            ),
          ),
        ),
      ),
    );
  }
}

Future<void> pickQueue(BuildContext context, TestRun run, String id) async {
  final now = run.queue[id];
  final used = run.queue.values.toList();
  final next = used.isEmpty ? 1 : used.reduce((a, b) => a > b ? a : b) + 1;
  final r = await showDialog<int>(
    context: context,
    builder: (_) => _QueueDialog(now: now, next: next),
  );
  if (r == null || r < 0) return;
  await run.setQueue(id, r == 0 ? null : r);
}

class _QueueDialog extends StatefulWidget {
  const _QueueDialog({required this.now, required this.next});
  final int? now;
  final int next;

  @override
  State<_QueueDialog> createState() => _QueueDialogState();
}

class _QueueDialogState extends State<_QueueDialog> {
  late final _text = TextEditingController(
    text: '${widget.now ?? widget.next}',
  );

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  void _set() => Navigator.pop(context, int.tryParse(_text.text.trim()) ?? -1);

  @override
  Widget build(BuildContext context) {
    final next = widget.next;
    return AlertDialog(
      title: const Text('Queue order'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text('1 is first. Sort by Queue order to see them in line.'),
          const SizedBox(height: 12),
          TextField(
            controller: _text,
            keyboardType: TextInputType.number,
            decoration: const InputDecoration(
              prefixText: '#',
              border: OutlineInputBorder(),
            ),
            onSubmitted: (_) => _set(),
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 6,
            children: [
              for (final q in {1, 2, 3, next})
                ActionChip(
                  label: Text(q == next && q > 3 ? 'Last (#$q)' : '#$q'),
                  onPressed: () => Navigator.pop(context, q),
                ),
            ],
          ),
        ],
      ),
      actions: [
        if (widget.now != null)
          TextButton(
            onPressed: () => Navigator.pop(context, 0),
            child: const Text('Clear'),
          ),
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Cancel'),
        ),
        FilledButton(onPressed: _set, child: const Text('Set')),
      ],
    );
  }
}

/// The sort menu at the top of Test Run.
class SortButton extends StatelessWidget {
  const SortButton({super.key, required this.run});
  final TestRun run;

  @override
  Widget build(BuildContext context) => PopupMenuButton<TestRunSort>(
    tooltip: 'Sort',
    icon: const Icon(Icons.sort_rounded),
    initialValue: run.sort,
    onSelected: run.setSort,
    itemBuilder: (_) => [
      for (final v in TestRunSort.values)
        if (v != TestRunSort.queue)
          CheckedPopupMenuItem(
            value: v,
            checked: run.sort == v,
            child: Text(v.label),
          ),
    ],
  );
}

/// Brings the newest test cases: ones for old changes drop off, new
/// ones appear (your answers and own cases stay).
class RefreshCasesButton extends StatefulWidget {
  const RefreshCasesButton({super.key, required this.run});
  final TestRun run;

  @override
  State<RefreshCasesButton> createState() => _RefreshCasesButtonState();
}

class _RefreshCasesButtonState extends State<RefreshCasesButton>
    with SingleTickerProviderStateMixin {
  late final _spin = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 900),
  );

  @override
  void dispose() {
    _spin.dispose();
    super.dispose();
  }

  Future<void> _go() async {
    if (_spin.isAnimating) return;
    final messenger = ScaffoldMessenger.of(context);
    _spin.repeat();
    final r = await widget.run.refreshCases();
    if (!mounted) return;
    _spin
      ..stop()
      ..reset();
    final soon = widget.run.comingWithUpdate;
    final text = switch (r) {
      null => "Couldn't get the newest cases. Check the connection.",
      (0, 0) => 'Cases are up to date',
      (final added, final gone) => [
        if (added > 0) '$added new case${added == 1 ? '' : 's'}',
        if (gone > 0) '$gone old one${gone == 1 ? '' : 's'} cleared',
      ].join(' · '),
    };
    messenger
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(
            soon == 0 ? text : '$text · $soon more come with the next update',
          ),
        ),
      );
  }

  @override
  Widget build(BuildContext context) => IconButton(
    tooltip: 'Refresh cases',
    onPressed: _go,
    icon: RotationTransition(
      turns: _spin,
      child: const Icon(Icons.refresh_rounded),
    ),
  );
}

// ------------------------------------------- priority, section, tags

/// Red (most important) → orange → yellow → green (bugs).
Color priorityColor(int p) => switch (p) {
  1 => const Color(0xFFE5484D),
  2 => const Color(0xFFF76B15),
  3 => const Color(0xFFF5C400),
  5 => const Color(0xFFFFFFFF),
  _ => const Color(0xFF3DA35D),
};

/// Build 378: an idea's color: Urgent red, High orange, Medium yellow,
/// Low white.
Color ideaColor(int p) => switch (p) {
  urgentLevel => const Color(0xFFD92D3A),
  1 => const Color(0xFFF76B15),
  3 => const Color(0xFFF5C400),
  5 => const Color(0xFFFFFFFF),
  _ => priorityColor(p),
};

/// The red !! for Urgent.
class UrgentMark extends StatelessWidget {
  const UrgentMark({super.key, this.size = 20});
  final double size;

  @override
  Widget build(BuildContext context) => Container(
    width: size,
    height: size,
    alignment: Alignment.center,
    decoration: const BoxDecoration(
      color: Color(0xFFD92D3A),
      shape: BoxShape.circle,
    ),
    child: Text(
      '!!',
      textScaler: TextScaler.noScaling,
      style: TextStyle(
        color: Colors.white,
        fontSize: size * 0.68,
        height: 1,
        fontWeight: FontWeight.w900,
      ),
    ),
  );
}

class PriorityDot extends StatelessWidget {
  const PriorityDot(
    this.priority, {
    super.key,
    this.size = 12,
    this.idea = false,
  });

  /// An idea's level ([ideaColor]), not a test case's color.
  final bool idea;
  final int priority;
  final double size;

  @override
  Widget build(BuildContext context) => idea && priority == urgentLevel
      ? UrgentMark(size: size + 4)
      : Container(
          width: size,
          height: size,
          decoration: BoxDecoration(
            color: idea ? ideaColor(priority) : priorityColor(priority),
            shape: BoxShape.circle,
            border: Border.all(
              color: Theme.of(context).colorScheme.outline
                  .withValues(alpha: 0.5),
            ),
          ),
        );
}

/// Pick a priority: four colored dots with names.
class PriorityPicker extends StatelessWidget {
  const PriorityPicker({
    super.key,
    required this.value,
    required this.onChanged,
    this.idea = false,
  });
  final int value;
  final ValueChanged<int> onChanged;

  /// Build 347: an idea's own priorities ([ideaLevels]).
  final bool idea;

  @override
  Widget build(BuildContext context) => Wrap(
    spacing: 6,
    runSpacing: 6,
    children: [
      for (final p in idea ? ideaLevels : priorityOrder)
        ChoiceChip(
          key: idea ? ValueKey('idea-level-$p') : null,
          showCheckmark: false,
          shape: const StadiumBorder(),
          selected: value == p,
          selectedColor: p == 5
              ? Theme.of(context).colorScheme.surfaceContainerHighest
              : (idea ? ideaColor(p) : priorityColor(p)).withValues(
                  alpha: 0.35,
                ),
          avatar: PriorityDot(p, idea: idea),
          label: Text(idea ? ideaLevelName(p) : priorityName(p)),
          onSelected: (_) => onChanged(p),
        ),
    ],
  );
}

Future<String?> pickSection(BuildContext context, String current) {
  final run = TestRun.shown(StoreScope.read(context));
  return showModalBottomSheet<String>(
    context: context,
    showDragHandle: true,
    builder: (context) => SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
        child: Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final s in {current, ...run.allSections})
              ChoiceChip(
                shape: const StadiumBorder(),
                label: Text(s),
                selected: s == current,
                onSelected: (_) => Navigator.pop(context, s),
              ),
            ActionChip(
              key: const ValueKey('new-section'),
              shape: const StadiumBorder(),
              avatar: const Icon(Icons.add_rounded, size: 18),
              label: const Text('New source'),
              onPressed: () async {
                final nav = Navigator.of(context);
                final n = await newSection(context, run);
                if (n != null) nav.pop(n);
              },
            ),
          ],
        ),
      ),
    ),
  );
}

/// Asks for a new section's name and keeps it for next time.
Future<String?> newSection(BuildContext context, TestRun run) async {
  final c = TextEditingController();
  final name = await showDialog<String>(
    context: context,
    builder: (d) => AlertDialog(
      title: const Text('New source'),
      content: TextField(
        key: const ValueKey('section-name'),
        controller: c,
        textCapitalization: TextCapitalization.words,
        decoration: const InputDecoration(hintText: 'e.g. Widgets, Sync'),
        onSubmitted: (v) => Navigator.pop(d, v.trim()),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(d),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: () => Navigator.pop(d, c.text.trim()),
          child: const Text('Add'),
        ),
      ],
    ),
  );
  if (name == null || name.isEmpty) return null;
  await run.addSection(name);
  return name;
}

/// The bug report green (same as the Bug priority dot), used by the Bug
/// report button and everything like it.
const bugGreen = Color(0xFF3DA35D);

/// Feature or bug report, in the two buttons' colors and icons.
class KindToggle extends StatelessWidget {
  const KindToggle({super.key, required this.bug, required this.onChanged});
  final bool bug;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    Widget side(bool b, IconData icon, String label, Color color) {
      final on = bug == b;
      return Expanded(
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 200),
          decoration: BoxDecoration(
            color: on ? color.withValues(alpha: 0.18) : Colors.transparent,
            borderRadius: BorderRadius.circular(18),
            border: Border.all(
              color: on ? color : scheme.outlineVariant,
              width: on ? 2 : 1,
            ),
          ),
          child: InkWell(
            key: ValueKey(b ? 'kind-bug' : 'kind-feature'),
            borderRadius: BorderRadius.circular(18),
            onTap: on ? null : () => onChanged(b),
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 10),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(icon, size: 18, color: on ? color : scheme.outline),
                  const SizedBox(width: 6),
                  Text(
                    label,
                    style: TextStyle(
                      fontWeight: on ? FontWeight.w800 : FontWeight.w600,
                      color: on ? color : scheme.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      );
    }

    return Row(
      children: [
        side(false, Icons.lightbulb_outline_rounded, 'Feature', scheme.primary),
        const SizedBox(width: 8),
        side(true, Icons.bug_report_outlined, 'Bug report', bugGreen),
      ],
    );
  }
}

/// Taps on a queue number: asks for the new place and moves [key] there.
Future<void> editQueuePlace(
  BuildContext context,
  TestRun run,
  String key,
  List<String> queueKeys,
) async {
  final now = queueKeys.indexOf(key) + 1;
  if (now == 0) return;
  final n = await pickQueuePlace(context, now, queueKeys.length);
  if (n != null && n != now) await run.moveToPlace(key, n, queueKeys);
}

/// Asks for a new place in the queue (1 = sent or tested first).
Future<int?> pickQueuePlace(BuildContext context, int now, int total) {
  final c = TextEditingController(text: '$now');
  return showDialog<int>(
    context: context,
    builder: (d) {
      void done() {
        final n = int.tryParse(c.text.trim());
        Navigator.pop(d, n?.clamp(1, total));
      }

      return AlertDialog(
        title: const Text('Place in queue'),
        content: TextField(
          key: const ValueKey('queue-place'),
          controller: c,
          keyboardType: TextInputType.number,
          decoration: InputDecoration(prefixText: '#', suffixText: 'of $total'),
          onSubmitted: (_) => done(),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(d),
            child: const Text('Cancel'),
          ),
          FilledButton(onPressed: done, child: const Text('Move')),
        ],
      );
    },
  );
}

/// A tag to add: type a new one or tap one you've used.
Future<String?> pickTag(BuildContext context, TestRun run) {
  final c = TextEditingController();
  return showDialog<String>(
    context: context,
    builder: (d) {
      void done() {
        final t = c.text.trim().replaceAll('#', '').replaceAll(' ', '-');
        Navigator.pop(d, t.isEmpty ? null : t.toLowerCase());
      }

      return AlertDialog(
        title: const Text('Add a tag'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            TextField(
              controller: c,
              decoration: const InputDecoration(
                hintText: 'e.g. ui, crash, idea',
                prefixText: '#',
              ),
              onSubmitted: (_) => done(),
            ),
            if (run.allTags.isNotEmpty) ...[
              const SizedBox(height: 12),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: [
                  for (final t in run.allTags)
                    ActionChip(
                      shape: const StadiumBorder(),
                      label: Text('#$t'),
                      onPressed: () => Navigator.pop(d, t),
                    ),
                ],
              ),
            ],
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(d),
            child: const Text('Cancel'),
          ),
          FilledButton(onPressed: done, child: const Text('Add')),
        ],
      );
    },
  ).whenComplete(
    () => Future<void>.delayed(const Duration(milliseconds: 400), c.dispose),
  );
}

/// Priority, section and tags on an idea or case card; tap any to change.
class MetaRow extends StatelessWidget {
  const MetaRow({
    super.key,
    required this.run,
    required this.itemKey,
    required this.priority,
    required this.section,
    this.extra = const [],
    this.queue,
  });

  final TestRun run;
  final String itemKey;
  final int priority;
  final String section;

  /// Its place and the whole queue (keys in order), to move it.
  final ({int place, List<String> keys})? queue;

  /// Read-only labels after the tags (date added…).
  final List<String> extra;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final m = run.meta(itemKey);
    final idea = isIdeaKey(itemKey);
    String name(int p) => idea ? ideaLevelName(p) : priorityName(p);
    Widget pill({
      Key? key,
      Widget? lead,
      required String text,
      VoidCallback? onTap,
      String? tooltip,
      Color? tint,
    }) {
      final c = tint ?? scheme.onSurfaceVariant;
      final body = Container(
        padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3),
        decoration: BoxDecoration(
          color: c.withValues(alpha: 0.10),
          borderRadius: BorderRadius.circular(20),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (lead != null) ...[lead, const SizedBox(width: 5)],
            Text(text, style: TextStyle(fontSize: 12, color: c)),
          ],
        ),
      );
      if (onTap == null) return body;
      return Tooltip(
        key: key,
        message: tooltip ?? text,
        child: InkWell(
          borderRadius: BorderRadius.circular(20),
          onTap: onTap,
          child: body,
        ),
      );
    }

    return Wrap(
      spacing: 6,
      runSpacing: 6,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        PopupMenuButton<int>(
          tooltip: 'Priority',
          initialValue: priority,
          onSelected: (p) => run.setMeta(
            itemKey,
            idea ? m.withLevel(p) : m.copyWith(priority: p),
          ),
          itemBuilder: (_) => [
            for (final p in idea ? ideaLevels : priorityOrder)
              PopupMenuItem(
                value: p,
                child: Row(
                  children: [
                    PriorityDot(p, size: 14, idea: idea),
                    const SizedBox(width: 10),
                    Text(name(p)),
                  ],
                ),
              ),
          ],
          child: pill(
            lead: PriorityDot(priority, size: 10, idea: idea),
            text: name(priority),
          ),
        ),
        pill(
          lead: Icon(
            Icons.folder_open_rounded,
            size: 13,
            color: scheme.onSurfaceVariant,
          ),
          text: section,
          tooltip: 'Change section',
          onTap: () async {
            final s = await pickSection(context, section);
            if (s != null) await run.setMeta(itemKey, m.copyWith(section: s));
          },
        ),
        for (final t in m.tags)
          pill(
            text: '#$t',
            tint: scheme.primary,
            tooltip: 'Remove #$t',
            onTap: () =>
                run.setMeta(itemKey, m.copyWith(tags: [...m.tags]..remove(t))),
          ),
        pill(
          lead: Icon(Icons.add_rounded, size: 13, color: scheme.primary),
          text: 'Tag',
          tint: scheme.primary,
          tooltip: 'Add a tag',
          onTap: () async {
            final t = await pickTag(context, run);
            if (t != null && !m.tags.contains(t)) {
              await run.setMeta(itemKey, m.copyWith(tags: [...m.tags, t]));
            }
          },
        ),
        if (queue != null)
          pill(
            key: const ValueKey('queue-pill'),
            lead: Icon(
              Icons.format_list_numbered_rounded,
              size: 13,
              color: scheme.onSurfaceVariant,
            ),
            text: '#${queue!.place} in queue',
            tooltip: 'Move in the queue',
            onTap: () async {
              final q = queue!;
              final n = await pickQueuePlace(context, q.place, q.keys.length);
              if (n != null && n != q.place) {
                await run.moveToPlace(itemKey, n, q.keys);
              }
            },
          ),
        for (final e in extra) pill(text: e),
      ],
    );
  }
}

/// The same search and filters on Ideas and Testing: search, the tab's
/// own chips, then Section, Priority and Tag.
class TestRunFilterBar extends StatelessWidget {
  const TestRunFilterBar({
    super.key,
    required this.run,
    required this.search,
    required this.onSearch,
    required this.sections,
    this.hint = 'Search',
    this.chips = const [],
    this.top,
  });

  final TestRun run;
  final TextEditingController search;

  /// Above the search box (the Features / Bugs pill).
  final Widget? top;
  final VoidCallback onSearch;

  /// Section → how many, among what's shown.
  final Map<String, int> sections;
  final String hint;
  final List<Widget> chips;

  @override
  Widget build(BuildContext context) {
    final section = run.sectionFilter;
    final prio = run.priorityFilter;
    final tag = run.tagFilter;
    final tags = run.allTags;
    Widget menuChip<T>({
      required String tooltip,
      required Widget avatar,
      required String label,
      required bool on,
      required T value,
      required ValueChanged<T> onSelected,
      required List<PopupMenuEntry<T>> items,
    }) => Padding(
      padding: const EdgeInsets.only(right: 6),
      child: PopupMenuButton<T>(
        tooltip: tooltip,
        initialValue: value,
        onSelected: onSelected,
        itemBuilder: (_) => items,
        child: Chip(
          shape: const StadiumBorder(),
          backgroundColor: on
              ? Theme.of(context).colorScheme.secondaryContainer
              : null,
          avatar: avatar,
          label: Text('$label ▾'),
        ),
      ),
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (top != null) ...[
          SizedBox(width: double.infinity, child: top),
          const SizedBox(height: 10),
        ],
        TextField(
          controller: search,
          onChanged: (_) => onSearch(),
          textInputAction: TextInputAction.search,
          decoration: InputDecoration(
            hintText: hint,
            prefixIcon: const Icon(Icons.search_rounded),
            suffixIcon: search.text.isEmpty
                ? null
                : IconButton(
                    tooltip: 'Clear search',
                    icon: const Icon(Icons.close_rounded),
                    onPressed: () {
                      search.clear();
                      onSearch();
                    },
                  ),
            filled: true,
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(28),
              borderSide: BorderSide.none,
            ),
          ),
        ),
        const SizedBox(height: 10),
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(
            children: [
              ...chips,
              menuChip<String>(
                tooltip: 'Source',
                avatar: const Icon(Icons.folder_open_rounded, size: 18),
                label: section.isEmpty ? 'All sections' : section,
                on: section.isNotEmpty,
                value: section,
                onSelected: run.setSectionFilter,
                items: [
                  CheckedPopupMenuItem(
                    value: '',
                    checked: section.isEmpty,
                    child: const Text('All sections'),
                  ),
                  for (final s in {
                    ...sections.keys,
                    if (section.isNotEmpty) section,
                  }.toList()..sort())
                    CheckedPopupMenuItem(
                      value: s,
                      checked: section == s,
                      child: Text('$s · ${sections[s] ?? 0}'),
                    ),
                ],
              ),
              menuChip<int>(
                tooltip: 'Priority',
                avatar: prio == 0
                    ? const Icon(Icons.flag_outlined, size: 18)
                    : PriorityDot(prio),
                label: prio == 0 ? 'Any priority' : priorityName(prio),
                on: prio != 0,
                value: prio,
                onSelected: run.setPriorityFilter,
                items: [
                  CheckedPopupMenuItem(
                    value: 0,
                    checked: prio == 0,
                    child: const Text('Any priority'),
                  ),
                  for (final p in priorityOrder)
                    CheckedPopupMenuItem(
                      value: p,
                      checked: prio == p,
                      child: Row(
                        children: [
                          PriorityDot(p, size: 14),
                          const SizedBox(width: 10),
                          Text(priorityName(p)),
                        ],
                      ),
                    ),
                ],
              ),
              menuChip<String>(
                tooltip: 'Tag',
                avatar: const Icon(Icons.sell_outlined, size: 18),
                label: tag.isEmpty ? 'Any tag' : '#$tag',
                on: tag.isNotEmpty,
                value: tag,
                onSelected: run.setTagFilter,
                items: [
                  CheckedPopupMenuItem(
                    value: '',
                    checked: tag.isEmpty,
                    child: const Text('Any tag'),
                  ),
                  for (final t in tags)
                    CheckedPopupMenuItem(
                      value: t,
                      checked: tag == t,
                      child: Text('#$t'),
                    ),
                  if (tags.isEmpty)
                    const PopupMenuItem(
                      enabled: false,
                      value: '',
                      child: Text('No tags yet: add one on a card'),
                    ),
                ],
              ),
            ],
          ),
        ),
      ],
    );
  }
}

/// The numbered dot on a card: its place in its color. Drag it (when
/// [dragIndex] is set) to move the card up or down.
class RankBadge extends StatelessWidget {
  const RankBadge({
    super.key,
    required this.number,
    required this.priority,
    this.dragIndex,
    this.onEdit,
  });
  final int number;
  final int priority;
  final int? dragIndex;

  /// Tap the number to type a new place.
  final VoidCallback? onEdit;

  @override
  Widget build(BuildContext context) {
    final muted = Theme.of(context).colorScheme.onSurfaceVariant;
    // Quiet: a small grey number (tap to move it), with a grip to drag by.
    final numberText = Text(
      '$number',
      style: TextStyle(
        fontSize: 13,
        fontWeight: FontWeight.w600,
        color: muted,
        fontFeatures: const [FontFeature.tabularFigures()],
      ),
    );
    final num = onEdit == null
        ? numberText
        : Semantics(
            button: true,
            label: 'Queue number $number. Tap to move',
            child: InkWell(
              key: const ValueKey('rank-number'),
              customBorder: const StadiumBorder(),
              onTap: onEdit,
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(20),
                  border: Border.all(color: muted.withValues(alpha: 0.35)),
                ),
                child: numberText,
              ),
            ),
          );
    if (dragIndex == null) return num;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Semantics(
          label: 'Hold and drag to reorder',
          child: ReorderableDelayedDragStartListener(
            index: dragIndex!,
            child: MouseRegion(
              cursor: SystemMouseCursors.grab,
              // A big enough spot for a thumb.
              child: Padding(
                padding: const EdgeInsets.fromLTRB(2, 8, 6, 8),
                child: Icon(
                  Icons.drag_indicator_rounded,
                  size: 22,
                  color: muted.withValues(alpha: 0.7),
                ),
              ),
            ),
          ),
        ),
        num,
      ],
    );
  }
}

/// "● Urgent · 3" above a color's cards.
class ColorGroupLabel extends StatelessWidget {
  const ColorGroupLabel({
    super.key,
    required this.priority,
    required this.count,
  });
  final int priority;
  final int count;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(4, 20, 4, 8),
    child: Row(
      children: [
        PriorityDot(priority, size: 14),
        const SizedBox(width: 8),
        Text(
          '${priorityName(priority)} · $count',
          style: Theme.of(context).textTheme.titleMedium,
        ),
        const SizedBox(width: 8),
        Expanded(
          child: Text(
            'drag the number to reorder',
            textAlign: TextAlign.end,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: 11,
              color: Theme.of(context).colorScheme.onSurfaceVariant,
            ),
          ),
        ),
      ],
    ),
  );
}

/// A card lifts a little while you drag it.
Widget liftWhileDragging(Widget child, int index, Animation<double> anim) =>
    AnimatedBuilder(
      animation: anim,
      builder: (context, child) => Transform.scale(
        scale: 1 + 0.03 * Curves.easeOut.transform(anim.value),
        child: Material(color: Colors.transparent, child: child),
      ),
      child: child,
    );

/// All · Features · Bugs, at the top of Ideas and Testing.
class KindPill extends StatelessWidget {
  const KindPill({super.key, required this.run, required this.counts});
  final TestRun run;

  /// (features, bugs)
  final (int, int) counts;

  @override
  Widget build(BuildContext context) => SegmentedButton<String>(
    key: const ValueKey('kind-pill'),
    showSelectedIcon: false,
    style: const ButtonStyle(visualDensity: VisualDensity.compact),
    segments: [
      ButtonSegment(
        value: 'all',
        label: Text('All · ${counts.$1 + counts.$2}'),
      ),
      ButtonSegment(
        value: 'features',
        icon: const Icon(Icons.auto_awesome_outlined, size: 16),
        label: Text('Features · ${counts.$1}'),
      ),
      ButtonSegment(
        value: 'bugs',
        icon: Icon(
          Icons.bug_report_outlined,
          size: 16,
          color: priorityColor(4),
        ),
        label: Text('Bugs · ${counts.$2}'),
      ),
    ],
    selected: {run.kind},
    onSelectionChanged: (v) => run.setKind(v.first),
  );
}

/// One sheet for an idea's or case's priority, section, tags and place
/// in the queue. Changes apply right away.
Future<void> showDetailsSheet(
  BuildContext context,
  TestRun run, {
  required String itemKey,
  required int priority,
  required String section,
  ({int place, List<String> keys})? queue,
}) {
  var keys = [...?queue?.keys];
  return showModalBottomSheet<void>(
    context: context,
    showDragHandle: true,
    isScrollControlled: true,
    builder: (context) => ListenableBuilder(
      listenable: run,
      builder: (context, _) {
        final theme = Theme.of(context);
        final m = run.meta(itemKey);
        final idea = isIdeaKey(itemKey);
        final p = idea ? (m.level ?? 5) : (m.priority ?? priority);
        final sec = m.section ?? section;
        final place = keys.indexOf(itemKey) + 1;
        Future<void> move(int to) async {
          final n = to.clamp(1, keys.length);
          keys = [...keys]..remove(itemKey);
          keys.insert(n - 1, itemKey);
          await run.moveToPlace(itemKey, n, keys);
        }

        Widget label(String t) => Padding(
          padding: const EdgeInsets.only(top: 14, bottom: 6),
          child: Text(t, style: theme.textTheme.labelLarge),
        );
        return SafeArea(
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Details', style: theme.textTheme.titleLarge),
                label('Priority'),
                PriorityPicker(
                  value: p,
                  idea: idea,
                  onChanged: (v) => run.setMeta(
                    itemKey,
                    idea ? m.withLevel(v) : m.copyWith(priority: v),
                  ),
                ),
                label('Source'),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: [
                    for (final s in {sec, ...run.allSections})
                      ChoiceChip(
                        shape: const StadiumBorder(),
                        showCheckmark: false,
                        label: Text(s),
                        selected: s == sec,
                        onSelected: (_) =>
                            run.setMeta(itemKey, m.copyWith(section: s)),
                      ),
                    ActionChip(
                      shape: const StadiumBorder(),
                      avatar: const Icon(Icons.add_rounded, size: 18),
                      label: const Text('New source'),
                      onPressed: () async {
                        final n = await newSection(context, run);
                        if (n != null) {
                          await run.setMeta(
                            itemKey,
                            run.meta(itemKey).copyWith(section: n),
                          );
                        }
                      },
                    ),
                  ],
                ),
                label('Tags'),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: [
                    for (final t in m.tags)
                      InputChip(
                        shape: const StadiumBorder(),
                        label: Text('#$t'),
                        onDeleted: () => run.setMeta(
                          itemKey,
                          m.copyWith(tags: [...m.tags]..remove(t)),
                        ),
                      ),
                    ActionChip(
                      shape: const StadiumBorder(),
                      avatar: const Icon(Icons.add_rounded, size: 18),
                      label: const Text('Add a tag'),
                      onPressed: () async {
                        final t = await pickTag(context, run);
                        final now = run.meta(itemKey);
                        if (t != null && !now.tags.contains(t)) {
                          await run.setMeta(
                            itemKey,
                            now.copyWith(tags: [...now.tags, t]),
                          );
                        }
                      },
                    ),
                  ],
                ),
                if (queue != null && place > 0) ...[
                  label('Place in queue'),
                  QueueStepper(
                    place: place,
                    total: keys.length,
                    onChanged: move,
                  ),
                ],
              ],
            ),
          ),
        );
      },
    ),
  );
}

/// "− #3 of 12 +", and tap the number to type one.
class QueueStepper extends StatelessWidget {
  const QueueStepper({
    super.key,
    required this.place,
    required this.total,
    required this.onChanged,
  });
  final int place;
  final int total;
  final ValueChanged<int> onChanged;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        IconButton.filledTonal(
          tooltip: 'Earlier in the queue',
          onPressed: place <= 1 ? null : () => onChanged(place - 1),
          icon: const Icon(Icons.remove_rounded),
        ),
        const SizedBox(width: 8),
        TextButton(
          key: const ValueKey('queue-number'),
          onPressed: () async {
            final n = await pickQueuePlace(context, place, total);
            if (n != null && n != place) onChanged(n);
          },
          child: Text(
            '#$place of $total',
            style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700),
          ),
        ),
        const SizedBox(width: 8),
        IconButton.filledTonal(
          tooltip: 'Later in the queue',
          onPressed: place >= total ? null : () => onChanged(place + 1),
          icon: const Icon(Icons.add_rounded),
        ),
      ],
    );
  }
}
