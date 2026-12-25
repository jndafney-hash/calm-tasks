import 'package:material_ui/material_ui.dart';

import '../../core/dates.dart';
import '../../core/models.dart';
import '../store_scope.dart';
import '../theme.dart';
import 'pickers.dart';
import '../appointments/appointments.dart';
import 'reminder_permission.dart';
import '../tags/tag_text.dart';
import 'repeat_picker.dart';
import '../../core/smart_add.dart';
import 'keep_place.dart';
import '../voice.dart';

/// Opens the quick-add sheet. New tasks default to [day] (else Today, or no
/// date with [someday]) and to [listId].
Future<void> showQuickAdd(
  BuildContext context, {
  int? listId,
  bool someday = false,
  DateTime? day,
}) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    builder: (_) => Padding(
      padding: EdgeInsets.only(
        bottom: MediaQuery.of(context).viewInsets.bottom,
      ),
      child: _QuickAdd(listId: listId, someday: someday, day: day),
    ),
  );
}

class _QuickAdd extends StatefulWidget {
  const _QuickAdd({this.listId, this.someday = false, this.day});

  final int? listId;
  final bool someday;
  final DateTime? day;

  @override
  State<_QuickAdd> createState() => _QuickAddState();
}

class _QuickAddState extends State<_QuickAdd> {
  final _title = TagTextController();
  late int? _listId = widget.listId;

  /// More places a copy goes to (Several places in the picker).
  var _also = <int?>[];
  DateTime? _due;
  int? _minutes;
  var _priority = Priority.none;
  Repeat? _repeat;
  var _ready = false;

  /// Dates / times / repeats typed into the title (smart add). Off once
  /// the user taps ✕ on the hint, or picks a date or repeat by hand.
  SmartParse? _smart;
  var _smartOff = false;

  void _parse() {
    final store = StoreScope.read(context);
    final p = _smartOff ? null : smartParse(_title.text, store.now);
    _smart = p != null && p.found ? p : null;
    _title.highlights = _smart?.spans ?? const [];
  }

  /// Takes what smart add found into the pills, leaving the text alone.
  void _settle() {
    final p = _smart;
    if (p == null) return;
    if (p.due != null) _due = p.due;
    if (p.minutes != null) _minutes = p.minutes;
    if (p.repeat != null) _repeat = p.repeat;
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _drafts;
    if (!_ready) {
      _ready = true;
      if (widget.day != null) {
        _due = dayOf(widget.day!);
      } else if (!widget.someday) {
        _due = dayOf(StoreScope.read(context).now);
      }
    }
  }

  late final List<Draft> _drafts = [Draft.of(context, 'quick.title', _title)];

  @override
  void dispose() {
    for (final d in _drafts) {
      d.dispose();
    }
    _title.dispose();
    super.dispose();
  }

  Future<void> _add() async {
    final smart = _smart;
    _settle();
    final title = (smart?.title ?? _title.text).trim();
    if (title.isEmpty) return;
    final nav = Navigator.of(context);
    final parent = nav.context;
    // A task with a time reminds you at that time.
    final remind = _due != null && _minutes != null;
    final store = StoreScope.read(context);
    final made = await store.addTask(
      title: title,
      listId: _listId,
      due: _due,
      dueMinutes: _minutes,
      priority: _priority,
      reminder: remind ? 0 : null,
      repeat: _repeat,
    );
    for (final id in _also) {
      await store.copyTaskTo(made.id, id);
    }
    // Close first: the permission question comes from the screen below.
    for (final d in _drafts) {
      d.sent();
    }
    nav.pop();
    if (remind && parent.mounted) await ensureReminderPermission(parent);
  }

  @override
  Widget build(BuildContext context) {
    final store = StoreScope.of(context);
    final scheme = Theme.of(context).colorScheme;
    final use24h = MediaQuery.of(context).alwaysUse24HourFormat;
    final list = store.index.list(_listId);
    final p = _smart;
    final due = p?.due ?? _due;
    final minutes = p?.minutes ?? _minutes;
    final repeat = p?.repeat ?? _repeat;
    final dueLabel = due == null
        ? 'Backlog'
        : [
            relativeDay(due, store.now),
            if (minutes != null) formatMinutes(minutes, use24h: use24h),
          ].join(' · ');

    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            TextField(
              controller: _title,
              textCapitalization: TextCapitalization.sentences,
              textInputAction: TextInputAction.done,
              onSubmitted: (_) => _add(),
              onChanged: (_) => setState(_parse),
              style: Theme.of(context).textTheme.titleLarge
                  ?.copyWith(fontWeight: FontWeight.w700),
              decoration: InputDecoration(
                suffixIcon: micSuffix(context, _title),
                hintText: 'What needs doing? Try "pay rent every 1st 9am"',
                hintStyle: TextStyle(
                  color: scheme.onSurfaceVariant.withValues(alpha: 0.7),
                ),
              ),
            ),
            AnimatedSize(
              duration: const Duration(milliseconds: 200),
              child: p == null
                  ? const SizedBox(width: double.infinity)
                  : Padding(
                      padding: const EdgeInsets.only(top: 8),
                      child: Row(
                        children: [
                          Icon(
                            Icons.auto_awesome_rounded,
                            size: 16,
                            color: scheme.primary,
                          ),
                          const SizedBox(width: 6),
                          Expanded(
                            child: Text(
                              [
                                if (p.title.isNotEmpty) '"${p.title}"',
                                ?(due == null
                                    ? null
                                    : relativeDay(due, store.now)),
                                ?(minutes == null
                                    ? null
                                    : formatMinutes(minutes, use24h: use24h)),
                                ?repeat?.label(due: due),
                              ].join(' · '),
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(color: scheme.primary),
                            ),
                          ),
                          IconButton(
                            tooltip: 'Keep the words as typed',
                            visualDensity: VisualDensity.compact,
                            onPressed: () => setState(() {
                              _smartOff = true;
                              _parse();
                            }),
                            icon: const Icon(Icons.close_rounded, size: 18),
                          ),
                        ],
                      ),
                    ),
            ),
            TagSuggestions(
              controller: _title,
              padding: const EdgeInsets.only(top: 6),
            ),
            const SizedBox(height: 16),
            Row(
              children: [
                Expanded(
                  child: SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: Row(
                      children: [
                        PropertyPill(
                          icon: Icons.calendar_today_rounded,
                          label: dueLabel,
                          onTap: () async {
                            setState(_settle);
                            final c = await pickDue(
                              context,
                              due: _due,
                              minutes: _minutes,
                            );
                            if (c != null) {
                              setState(() {
                                _smartOff = true;
                                _parse();
                                _due = c.due;
                                _minutes = c.minutes;
                              });
                            }
                          },
                        ),
                        const SizedBox(width: 8),
                        PropertyPill(
                          icon: Icons.repeat_rounded,
                          color: repeat == null ? null : scheme.primary,
                          label: repeat?.label(due: due) ?? 'Repeat',
                          onTap: () async {
                            setState(_settle);
                            final c = await pickRepeat(
                              context,
                              current: _repeat,
                              due: _due,
                              today: store.now,
                            );
                            if (c == null) return;
                            setState(() {
                              _smartOff = true;
                              _parse();
                              _repeat = c.repeat;
                              if (_repeat != null) {
                                _due = _repeat!.firstOnOrAfter(
                                  _due ?? store.now,
                                );
                              }
                            });
                          },
                        ),
                        const SizedBox(width: 8),
                        PropertyPill(
                          icon: Icons.circle,
                          color: list == null ? null : Color(list.color),
                          label:
                              '${list?.name ?? 'Inbox'}'
                              '${_also.isEmpty ? '' : ' +${_also.length}'}',
                          arrow: true,
                          onTap: () async {
                            final c = await pickList(
                              context,
                              current: _listId,
                              also: _also,
                            );
                            if (c == null || !context.mounted) return;
                            final id = c.appointment
                                ? await ensureAppointmentList(
                                    StoreScope.read(context),
                                  )
                                : c.listId;
                            setState(() {
                              _listId = id;
                              _also = c.also;
                            });
                          },
                        ),
                        const SizedBox(width: 8),
                        PropertyPill(
                          icon: _priority == Priority.none
                              ? Icons.outlined_flag_rounded
                              : Icons.flag_rounded,
                          color: priorityColor(_priority.index, scheme),
                          label: _priority == Priority.none
                              ? 'Priority'
                              : '${_priority.name[0].toUpperCase()}${_priority.name.substring(1)}',
                          onTap: () async {
                            final p = await pickPriority(context, _priority);
                            if (p != null) setState(() => _priority = p);
                          },
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                IconButton.filled(
                  tooltip: 'Add task',
                  iconSize: 26,
                  style: IconButton.styleFrom(minimumSize: const Size(52, 52)),
                  onPressed: _title.text.trim().isEmpty ? null : _add,
                  icon: const Icon(Icons.arrow_upward_rounded),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
