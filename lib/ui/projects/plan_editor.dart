import 'dart:async';

import 'dart:convert';

import 'package:material_ui/material_ui.dart';

import '../../core/vibe.dart';
import '../../data/task_store.dart';
import '../../data/vibe_sync.dart';
import '../../platform/links.dart';
import '../store_scope.dart';
import 'page_theme_ui.dart';
import '../widgets/copy_text.dart';

/// Edit what's planned for each build (build 263): drag to reorder or move
/// between builds, add, remove; 5 things a build at most. Claude's plan is
/// in the app's repo (read-only here), so your version is kept on the
/// phone, shown in Builds, and sent to Claude with one tap. It's dropped
/// once Claude's plan changes after you sent it.

const maxPerBuild = 5;

/// Your limit per build: 1–12, 5 unless you change it (plan editor menu).
int planLimit(TaskStore store) =>
    (int.tryParse(store.pref('vibe.plan.max') ?? '') ?? maxPerBuild).clamp(
      1,
      12,
    );

String _key(int id) => 'vibe.plan.$id';

/// Your edited plan: build → items, or null if you haven't changed it (or
/// Claude has updated the plan since).
Map<int, List<String>>? planOverride(TaskStore store, int listId) {
  try {
    final j = jsonDecode(store.pref(_key(listId)) ?? '');
    if (j is! Map) return null;
    final at = DateTime.tryParse('${j['at']}');
    final noted = VibeSync.of(store).snapshotOf(listId)?.note?.updated;
    final sent = j['sent'] == true;
    // Claude rewrote the plan after you sent yours: theirs wins now.
    if (sent && at != null && noted != null && noted.isAfter(at)) return null;
    final b = j['b'];
    if (b is! Map) return null;
    return {
      for (final e in b.entries)
        if (int.tryParse('${e.key}') case final n? when e.value is List)
          n: [for (final i in e.value as List) '$i'],
    };
  } catch (_) {
    return null;
  }
}

bool planSent(TaskStore store, int listId) {
  try {
    final j = jsonDecode(store.pref(_key(listId)) ?? '');
    return j is Map && j['sent'] == true;
  } catch (_) {
    return false;
  }
}

Future<void> _savePlan(
  TaskStore store,
  int listId,
  Map<int, List<String>>? plan, {
  bool sent = false,
}) => store.setPref(
  _key(listId),
  plan == null
      ? ''
      : jsonEncode({
          'at': store.now.toUtc().toIso8601String(),
          'sent': sent,
          'b': {for (final e in plan.entries) '${e.key}': e.value},
        }),
);

/// Claude's snapshot with your plan's items in place of theirs.
VibeSnapshot withPlan(VibeSnapshot snap, Map<int, List<String>>? plan) {
  final note = snap.note;
  if (plan == null || note == null) return snap;
  return VibeSnapshot(
    repo: snap.repo,
    runs: snap.runs,
    release: snap.release,
    at: snap.at,
    commitDays: snap.commitDays,
    note: VibeNote(
      state: note.state,
      question: note.question,
      build: note.build,
      session: note.session,
      updated: note.updated,
      coming: [
        for (final c in note.coming)
          ComingBuild(
            build: c.build,
            stage: c.stage,
            eta: c.eta,
            items: plan[c.build] ?? c.items,
          ),
      ],
    ),
  );
}

/// Builds you can still change: not building or testing yet.
List<ComingBuild> editableBuilds(VibeSnapshot snap) => [
  for (final c in comingBuilds(snap))
    if (c.stage == 'planned' || c.stage == 'queued' || c.stage.isEmpty) c,
];

String planMessage(
  String app,
  Map<int, List<String>> plan, {
  int limit = maxPerBuild,
}) {
  final b = StringBuffer(
    'Please update the plan for $app to this order '
    '(max $limit per build), then update .calm/status.json:\n',
  );
  for (final e in plan.entries) {
    b.writeln('\nBuild ${e.key}:');
    for (final (i, it) in e.value.indexed) {
      b.writeln('${i + 1}. $it');
    }
  }
  return b.toString();
}

Future<void> openPlanEditor(BuildContext context, int listId, {int? build}) =>
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        // In the app's own page look (dark code background for vibe apps).
        builder: (context) => ThemedPage(
          theme: pageThemeOf(StoreScope.read(context), listId),
          child: PlanEditor(listId: listId, focusBuild: build),
        ),
      ),
    );

class PlanEditor extends StatefulWidget {
  const PlanEditor({super.key, required this.listId, this.focusBuild});
  final int listId;

  /// Build 320: opened by holding a build on the Builds card: scroll to
  /// it and light it up for a moment.
  final int? focusBuild;

  @override
  State<PlanEditor> createState() => _PlanEditorState();
}

/// A row: a build's header or one of its items.
typedef _Row = ({int build, String? item});

class _PlanEditorState extends State<PlanEditor> {
  int get _limit => planLimit(StoreScope.read(context));

  late List<int> _builds;
  late List<_Row> _rows;

  /// Builds already on their way: shown locked above the rest.
  List<ComingBuild> _locked = const [];
  bool _dirty = false;
  final _focusKey = GlobalKey();
  bool _glow = false;
  Timer? _glowOff;

  @override
  void dispose() {
    _glowOff?.cancel();
    super.dispose();
  }

  @override
  void initState() {
    super.initState();
    if (widget.focusBuild == null) return;
    _glow = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final c = _focusKey.currentContext;
      if (c != null && c.mounted) {
        Scrollable.ensureVisible(
          c,
          duration: const Duration(milliseconds: 350),
          curve: Curves.easeOutCubic,
        );
      }
      _glowOff = Timer(const Duration(milliseconds: 1600), () {
        if (mounted) setState(() => _glow = false);
      });
    });
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_dirty) return;
    final store = StoreScope.read(context);
    final snap = VibeSync.of(store).snapshotOf(widget.listId);
    final plan = planOverride(store, widget.listId);
    final builds = snap == null
        ? const <ComingBuild>[]
        : editableBuilds(withPlan(snap, plan));
    _builds = [for (final c in builds) c.build];
    _locked = snap == null
        ? const []
        : [
            for (final c in comingBuilds(withPlan(snap, plan)))
              if (!_builds.contains(c.build)) c,
          ];
    _rows = [
      for (final c in builds) ...[
        (build: c.build, item: null),
        for (final i in c.items.take(_limit)) (build: c.build, item: i),
      ],
    ];
  }

  Map<int, List<String>> get _plan => {
    for (final b in _builds)
      b: [
        for (final r in _rows)
          if (r.build == b && r.item != null) r.item!,
      ],
  };

  int _count(int b) =>
      _rows.where((r) => r.build == b && r.item != null).length;

  void _tooMany() => ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(
      SnackBar(content: Text('A build holds $_limit things at most')),
    );

  Future<void> _save() async {
    _dirty = true;
    await _savePlan(StoreScope.read(context), widget.listId, _plan);
  }

  /// [to] is already adjusted for the removed row (onReorderItem).
  void _reorder(int from, int to) {
    final moved = _rows[from];
    if (moved.item == null) return; // Build headers stay put.
    final next = [..._rows]..removeAt(from);
    // The first row is always a header.
    next.insert(to.clamp(1, next.length), moved);
    // Each item belongs to the header above it.
    var cur = next.first.build;
    final out = <_Row>[];
    for (final r in next) {
      if (r.item == null) {
        cur = r.build;
        out.add(r);
      } else {
        out.add((build: cur, item: r.item));
      }
    }
    for (final b in _builds) {
      if (out.where((r) => r.build == b && r.item != null).length > _limit) {
        _tooMany();
        return;
      }
    }
    setState(() => _rows = out);
    _save();
  }

  Future<void> _add(int b) async {
    if (_count(b) >= _limit) return _tooMany();
    final c = TextEditingController();
    final text = await showDialog<String>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text('Add to build $b'),
        content: TextField(
          key: const ValueKey('plan-add-field'),
          controller: c,
          autofocus: true,
          textCapitalization: TextCapitalization.sentences,
          decoration: const InputDecoration(hintText: 'What should it do?'),
          onSubmitted: (v) => Navigator.pop(context, v),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Cancel'),
          ),
          FilledButton(
            key: const ValueKey('plan-add-ok'),
            onPressed: () => Navigator.pop(context, c.text),
            child: const Text('Add'),
          ),
        ],
      ),
    );
    final t = text?.trim() ?? '';
    if (t.isEmpty || !mounted) return;
    setState(() {
      // After the build's last item.
      var at = _rows.lastIndexWhere((r) => r.build == b);
      _rows.insert(at + 1, (build: b, item: t));
    });
    await _save();
  }

  @override
  Widget build(BuildContext context) {
    final store = StoreScope.of(context);
    final sync = VibeSync.of(store);
    final name = store.index.list(widget.listId)?.name ?? 'This app';
    final scheme = Theme.of(context).colorScheme;
    final changed = planOverride(store, widget.listId) != null;
    final sent = planSent(store, widget.listId);
    return Scaffold(
      appBar: AppBar(
        title: Text('Plan for $name'),
        actions: [
          PopupMenuButton<int>(
            key: const ValueKey('plan-limit'),
            tooltip: 'Things per build',
            initialValue: planLimit(store),
            onSelected: (v) => store.setPref('vibe.plan.max', '$v'),
            itemBuilder: (_) => [
              for (var n = 1; n <= 12; n++)
                PopupMenuItem(
                  value: n,
                  child: Text(
                    n == maxPerBuild
                        ? '$n per build (default)'
                        : '$n per build',
                  ),
                ),
            ],
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 8),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text('Limit ${planLimit(store)}'),
                  const Icon(Icons.arrow_drop_down_rounded),
                ],
              ),
            ),
          ),
          if (changed)
            TextButton(
              key: const ValueKey('plan-undo'),
              onPressed: () async {
                await _savePlan(store, widget.listId, null);
                _dirty = false;
                if (!context.mounted) return;
                setState(didChangeDependencies);
              },
              child: const Text("Use Claude's plan"),
            ),
        ],
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 4),
            child: Text(
              'Drag ⋮⋮ to reorder or move between builds · '
              '$_limit per build',
              style: const TextStyle(fontSize: 12.5),
            ),
          ),
          for (final c in _locked)
            Opacity(
              opacity: 0.6,
              child: ListTile(
                key: ValueKey('plan-locked-${c.build}'),
                dense: true,
                leading: const Icon(Icons.lock_outline_rounded, size: 18),
                title: Text('Build ${c.build} · ${c.stage} · locked'),
                subtitle: c.items.isEmpty
                    ? null
                    : Text(
                        c.items.join(' · '),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
              ),
            ),
          Expanded(child: _list(scheme)),
        ],
      ),
      floatingActionButton: !changed
          ? null
          : FloatingActionButton.extended(
              key: const ValueKey('plan-send'),
              onPressed: () async {
                await copyText(
                  context,
                  planMessage(name, _plan, limit: _limit),
                  what: 'the new plan',
                );
                await _savePlan(store, widget.listId, _plan, sent: true);
                final s = sync.sessionOf(widget.listId);
                await Links.open(
                  Uri.parse(s.isEmpty ? 'https://claude.ai/code' : s),
                );
              },
              icon: Icon(sent ? Icons.check_rounded : Icons.send_rounded),
              label: Text(sent ? 'Sent · send again' : 'Send to Claude'),
            ),
    );
  }

  Widget _list(ColorScheme scheme) => _builds.isEmpty
      ? const Center(
          child: Padding(
            padding: EdgeInsets.all(32),
            child: Text(
              'No builds waiting yet. Once Claude plans some, you can '
              'reorder them here.',
              textAlign: TextAlign.center,
            ),
          ),
        )
      : ReorderableListView.builder(
          key: const ValueKey('plan-list'),
          buildDefaultDragHandles: false,
          padding: const EdgeInsets.fromLTRB(12, 8, 12, 120),
          itemCount: _rows.length,
          onReorderItem: _reorder,
          proxyDecorator: (child, i, a) => Material(
            elevation: 6,
            borderRadius: BorderRadius.circular(14),
            child: child,
          ),
          itemBuilder: (context, i) {
            final r = _rows[i];
            if (r.item == null) {
              final n = _count(r.build);
              final focus = r.build == widget.focusBuild;
              return Padding(
                key: ValueKey('plan-build-${r.build}'),
                padding: EdgeInsets.only(top: i == 0 ? 0 : 14, bottom: 4),
                child: AnimatedContainer(
                  key: focus ? _focusKey : null,
                  duration: const Duration(milliseconds: 500),
                  padding: const EdgeInsets.symmetric(horizontal: 6),
                  decoration: BoxDecoration(
                    color: focus && _glow
                        ? Theme.of(context).colorScheme.primary
                              .withValues(alpha: 0.18)
                        : Colors.transparent,
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Row(
                    children: [
                      Text(
                        'Build ${r.build}',
                        style: const TextStyle(
                          fontFamily: 'Manrope',
                          fontWeight: FontWeight.w800,
                          fontSize: 16,
                        ),
                      ),
                      const SizedBox(width: 8),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 2,
                        ),
                        decoration: BoxDecoration(
                          color: n >= _limit
                              ? scheme.errorContainer
                              : scheme.secondaryContainer,
                          borderRadius: BorderRadius.circular(99),
                        ),
                        child: Text(
                          '$n/$_limit',
                          style: const TextStyle(
                            fontSize: 11.5,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                      const Spacer(),
                      TextButton.icon(
                        key: ValueKey('plan-add-${r.build}'),
                        onPressed: n >= _limit ? null : () => _add(r.build),
                        icon: const Icon(Icons.add_rounded, size: 18),
                        label: const Text('Add'),
                      ),
                    ],
                  ),
                ),
              );
            }
            return Padding(
              key: ValueKey('plan-item-$i-${r.item}'),
              padding: const EdgeInsets.only(bottom: 6),
              child: Material(
                color: scheme.surfaceContainerLow,
                borderRadius: BorderRadius.circular(14),
                child: Row(
                  children: [
                    ReorderableDragStartListener(
                      index: i,
                      child: Padding(
                        padding: const EdgeInsets.all(12),
                        child: Icon(
                          Icons.drag_indicator_rounded,
                          color: scheme.onSurfaceVariant,
                        ),
                      ),
                    ),
                    Expanded(
                      child: Text(
                        r.item!,
                        style: const TextStyle(fontSize: 14),
                      ),
                    ),
                    IconButton(
                      key: ValueKey('plan-remove-$i'),
                      tooltip: 'Remove',
                      icon: const Icon(Icons.close_rounded, size: 18),
                      onPressed: () {
                        setState(() => _rows.removeAt(i));
                        _save();
                      },
                    ),
                  ],
                ),
              ),
            );
          },
        );
}
