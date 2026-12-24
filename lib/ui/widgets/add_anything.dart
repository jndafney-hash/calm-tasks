import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../data/plants.dart';
import '../../data/task_store.dart';
import '../hub/tools_hub.dart';
import '../store_scope.dart';
import 'add_menu.dart' show AddChoice;

/// Build 257: what the + sheet keeps.
const addPinsPref = 'add.pins';
const addUsesPref = 'add.uses';
const addToolsFirstPref = 'add.toolsFirst';

/// Pinned by default until you change them.
const defaultAddPins = ['shopping', 'food'];

/// Most-used fills up to this many pills, pins included.
const addPillCount = 6;

/// Tools that can be pills here (not Search: the sheet has none).
List<ToolDef> addTools() => [
  for (final t in allTools)
    if (t.id != 'search') t,
];

List<String> addPins(TaskStore store) {
  final s = store.pref(addPinsPref);
  if (s == null) return defaultAddPins;
  return s.split(',').where((x) => x.isNotEmpty).toList();
}

Future<void> setAddPins(TaskStore store, List<String> pins) =>
    store.setPref(addPinsPref, pins.join(','));

Map<String, int> addUses(TaskStore store) {
  try {
    final j = jsonDecode(store.pref(addUsesPref) ?? '{}');
    return {
      if (j is Map)
        for (final e in j.entries)
          if (e.value is int) '${e.key}': e.value as int,
    };
  } catch (_) {
    return {};
  }
}

Future<void> noteAddUse(TaskStore store, String id) {
  final u = addUses(store);
  u[id] = (u[id] ?? 0) + 1;
  return store.setPref(addUsesPref, jsonEncode(u));
}

/// Pinned first (in pin order), then most used, then the rest in the
/// usual order, cut to [addPillCount] (more if you pinned more).
List<ToolDef> addPills(TaskStore store) {
  final tools = addTools();
  final pins = addPins(store);
  final uses = addUses(store);
  final pinned = [
    for (final id in pins) ?tools.where((t) => t.id == id).firstOrNull,
  ];
  final rest = [
    for (final t in tools)
      if (!pins.contains(t.id)) t,
  ];
  // Stable: ties keep the usual order.
  final ranked = [
    for (final (i, t) in rest.indexed) (t, uses[t.id] ?? 0, i),
  ]..sort((a, b) => a.$2 != b.$2 ? b.$2.compareTo(a.$2) : a.$3.compareTo(b.$3));
  final n = addPillCount > pinned.length ? addPillCount - pinned.length : 0;
  return [...pinned, for (final r in ranked.take(n)) r.$1];
}

/// The + sheet: what you can add on top, two to a row, and your pinned
/// and most-used tools as pills (bottom by default, near your thumb).
/// The ⠿ bar next to their heading moves that section above or below
/// the add list (remembered).
Future<void> showAddSheet(
  BuildContext context, {
  required List<AddChoice> choices,
  Map<String, String?> subtitles = const {},
}) async {
  final picked = await showModalBottomSheet<void Function(BuildContext)>(
    context: context,
    showDragHandle: true,
    isScrollControlled: true,
    builder: (sheet) => _AddSheet(choices: choices, subtitles: subtitles),
  );
  if (picked != null && context.mounted) picked(context);
}

class _AddSheet extends StatefulWidget {
  const _AddSheet({required this.choices, required this.subtitles});
  final List<AddChoice> choices;
  final Map<String, String?> subtitles;

  @override
  State<_AddSheet> createState() => _AddSheetState();
}

class _AddSheetState extends State<_AddSheet> {
  double _drag = 0;
  bool _dragging = false;

  @override
  Widget build(BuildContext context) {
    final store = StoreScope.of(context);
    final first = store.pref(addToolsFirstPref) == '1';
    final scheme = Theme.of(context).colorScheme;
    final list = _choiceGrid(context);
    final tools = _toolsSection(context, store, first);
    // While dragging: a line shows where the section will land.
    final landsFirst = first ? _drag < 30 : _drag < -30;
    final line = Container(
      key: const ValueKey('add-drop-line'),
      height: 6,
      margin: const EdgeInsets.symmetric(horizontal: 30, vertical: 6),
      decoration: BoxDecoration(
        color: scheme.primary.withValues(alpha: 0.6),
        borderRadius: BorderRadius.circular(9),
      ),
    );
    return SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(14, 0, 14, 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(4, 0, 4, 12),
              child: Text(
                'Add something',
                style: Theme.of(context).textTheme.titleLarge,
              ),
            ),
            if (first) ...[
              tools,
              const SizedBox(height: 10),
              list,
              if (_dragging && !landsFirst) line,
            ] else ...[
              if (_dragging && landsFirst) line,
              list,
              const SizedBox(height: 10),
              tools,
            ],
          ],
        ),
      ),
    );
  }

  Widget _choiceGrid(BuildContext context) => LayoutBuilder(
    builder: (context, box) {
      final w = (box.maxWidth - 10) / 2;
      return Wrap(
        spacing: 10,
        runSpacing: 10,
        children: [
          for (final (i, c) in widget.choices.indexed)
            _Pop(
              i: i,
              child: SizedBox(
                width: w,
                child: _AddTile(
                  choice: c,
                  subtitle: widget.subtitles[c.label],
                  onTap: () => Navigator.of(context).pop(c.run),
                ),
              ),
            ),
        ],
      );
    },
  );

  Widget _toolsSection(BuildContext context, TaskStore store, bool first) {
    final scheme = Theme.of(context).colorScheme;
    final pins = addPins(store);
    final pills = addPills(store);
    final section = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Row(
          children: [
            GestureDetector(
              key: const ValueKey('add-tools-grip'),
              behavior: HitTestBehavior.opaque,
              onVerticalDragStart: (_) {
                HapticFeedback.selectionClick();
                setState(() {
                  _dragging = true;
                  _drag = 0;
                });
              },
              onVerticalDragUpdate: (d) => setState(() => _drag += d.delta.dy),
              onVerticalDragEnd: (_) => _drop(store, first),
              onVerticalDragCancel: () => _drop(store, first),
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 3),
                decoration: BoxDecoration(
                  color: scheme.surfaceContainerHighest,
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Icon(
                  Icons.drag_indicator_rounded,
                  size: 18,
                  color: scheme.onSurfaceVariant,
                ),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                'PINNED & MOST USED',
                style: Theme.of(context).textTheme.labelSmall?.copyWith(
                  letterSpacing: 1.2,
                  fontWeight: FontWeight.w800,
                  color: scheme.onSurfaceVariant,
                ),
              ),
            ),
            TextButton(
              key: const ValueKey('add-edit-pins'),
              onPressed: () => _editPins(context, store),
              child: const Text('Edit pins'),
            ),
          ],
        ),
        const SizedBox(height: 4),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final t in pills)
              _ToolChip(
                tool: t,
                pinned: pins.contains(t.id),
                status: toolBadge(store, t.id),
                onTap: () {
                  noteAddUse(store, t.id);
                  Navigator.of(context).pop(t.open);
                },
                onLongPress: () {
                  HapticFeedback.selectionClick();
                  final p = [...pins];
                  p.contains(t.id) ? p.remove(t.id) : p.add(t.id);
                  setAddPins(store, p).then((_) {
                    if (mounted) setState(() {});
                  });
                },
              ),
          ],
        ),
      ],
    );
    return AnimatedContainer(
      duration: const Duration(milliseconds: 180),
      transform: Matrix4.translationValues(0, _dragging ? _drag : 0, 0)
        ..rotateZ(_dragging ? -0.015 : 0),
      padding: _dragging ? const EdgeInsets.all(8) : EdgeInsets.zero,
      decoration: BoxDecoration(
        color: _dragging ? scheme.surface : Colors.transparent,
        borderRadius: BorderRadius.circular(18),
        border: _dragging ? Border.all(color: scheme.primary, width: 2) : null,
        boxShadow: _dragging
            ? const [
                BoxShadow(
                  color: Colors.black26,
                  blurRadius: 20,
                  offset: Offset(0, 8),
                ),
              ]
            : null,
      ),
      child: section,
    );
  }

  void _drop(TaskStore store, bool first) {
    final toFirst = first ? _drag < 30 : _drag < -30;
    setState(() {
      _dragging = false;
      _drag = 0;
    });
    if (toFirst != first) {
      HapticFeedback.mediumImpact();
      store.setPref(addToolsFirstPref, toFirst ? '1' : '0').then((_) {
        if (mounted) setState(() {});
      });
    }
  }

  Future<void> _editPins(BuildContext context, TaskStore store) async {
    await showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (c) => StatefulBuilder(
        builder: (c, set) {
          final pins = addPins(store);
          return SafeArea(
            child: ListView(
              shrinkWrap: true,
              padding: const EdgeInsets.only(bottom: 12),
              children: [
                const Padding(
                  padding: EdgeInsets.fromLTRB(20, 0, 20, 8),
                  child: Text(
                    'Pinned tools always show in the + menu. '
                    'The rest fill in by how often you use them.',
                  ),
                ),
                for (final t in addTools())
                  CheckboxListTile(
                    key: ValueKey('pin-${t.id}'),
                    secondary: Icon(t.icon, color: t.color),
                    title: Text(t.label),
                    value: pins.contains(t.id),
                    onChanged: (v) async {
                      final p = [...pins];
                      v == true ? p.add(t.id) : p.remove(t.id);
                      await setAddPins(store, p);
                      set(() {});
                    },
                  ),
              ],
            ),
          );
        },
      ),
    );
    if (mounted) setState(() {});
  }
}

/// Pops in, one after another (same feel as before).
class _Pop extends StatelessWidget {
  const _Pop({required this.i, required this.child});
  final int i;
  final Widget child;

  @override
  Widget build(BuildContext context) => TweenAnimationBuilder<double>(
    tween: Tween(begin: 0, end: 1),
    duration: Duration(milliseconds: 260 + 30 * i),
    curve: Curves.easeOutBack,
    builder: (_, v, child) => Transform.translate(
      offset: Offset(0, 18 * (1 - v)),
      child: Opacity(opacity: v.clamp(0, 1), child: child),
    ),
    child: child,
  );
}

class _AddTile extends StatelessWidget {
  const _AddTile({required this.choice, required this.onTap, this.subtitle});
  final AddChoice choice;
  final String? subtitle;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Material(
      color: scheme.surfaceContainerLowest,
      borderRadius: BorderRadius.circular(18),
      child: InkWell(
        key: ValueKey('add-${choice.label}'),
        borderRadius: BorderRadius.circular(18),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(10),
          child: Row(
            children: [
              Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  color: choice.color.withValues(alpha: 0.14),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Icon(choice.icon, color: choice.color, size: 22),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      choice.label,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    if (subtitle case final s? when s.isNotEmpty)
                      Text(
                        s,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 12.5,
                          color: scheme.onSurfaceVariant,
                        ),
                      ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ToolChip extends StatelessWidget {
  const _ToolChip({
    required this.tool,
    required this.pinned,
    required this.onTap,
    required this.onLongPress,
    this.status,
  });
  final ToolDef tool;
  final bool pinned;
  final String? status;
  final VoidCallback onTap;
  final VoidCallback onLongPress;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Material(
      color: scheme.surfaceContainerLowest,
      shape: const StadiumBorder(),
      child: InkWell(
        key: ValueKey('add-tool-${tool.id}'),
        customBorder: const StadiumBorder(),
        onTap: onTap,
        onLongPress: onLongPress,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(6, 5, 12, 5),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              CircleAvatar(
                radius: 13,
                backgroundColor: tool.color.withValues(alpha: 0.15),
                child: Icon(tool.icon, size: 15, color: tool.color),
              ),
              const SizedBox(width: 7),
              Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    tool.label,
                    style: const TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  if (status case final s? when s.isNotEmpty)
                    Text(
                      s,
                      style: TextStyle(
                        fontSize: 11,
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
                ],
              ),
              if (pinned) ...[
                const SizedBox(width: 4),
                Icon(
                  Icons.push_pin_rounded,
                  key: ValueKey('pinned-${tool.id}'),
                  size: 13,
                  color: scheme.primary,
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

/// Small helper for subtitles: "N thirsty" plants etc.
String? plantSubtitle(TaskStore store) {
  final n = PlantStore.of(store).thirsty;
  return n == 0 ? null : '$n thirsty';
}
