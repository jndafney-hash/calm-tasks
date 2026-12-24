import 'package:material_ui/material_ui.dart';

import '../../core/testrun.dart';
import '../../data/app_standards.dart';
import '../../data/task_store.dart';
import '../../data/test_run.dart';
import '../settings/test_run_screen.dart' show runIcon, sendToClaude;
import '../store_scope.dart';

const stdGreen = Color(0xFF3FA465);
const stdYellow = Color(0xFFE0A21E);
const stdRed = Color(0xFFD4483D);

Color stdColor(StandardState s) => switch (s) {
  StandardState.green => stdGreen,
  StandardState.yellow => stdYellow,
  StandardState.red => stdRed,
};

String stdLabel(StandardState s) => switch (s) {
  StandardState.green => 'Working',
  StandardState.yellow => 'Not right yet',
  StandardState.red => 'Not set up',
};

String stdDetail(StandardState s) => switch (s) {
  StandardState.green => 'Done and works as intended',
  StandardState.yellow => 'It’s there, but buggy or partial',
  StandardState.red => 'Not added to this app yet',
};

/// A colored pill: a dot and a label.
class StandardPill extends StatelessWidget {
  const StandardPill({
    super.key,
    required this.label,
    required this.state,
    this.onTap,
    this.dense = false,
  });
  final String label;
  final StandardState state;
  final VoidCallback? onTap;
  final bool dense;

  @override
  Widget build(BuildContext context) {
    final c = stdColor(state);
    return Material(
      color: c.withValues(alpha: 0.13),
      shape: StadiumBorder(side: BorderSide(color: c.withValues(alpha: 0.6))),
      child: InkWell(
        customBorder: const StadiumBorder(),
        onTap: onTap,
        child: AnimatedPadding(
          duration: const Duration(milliseconds: 200),
          padding: EdgeInsets.symmetric(
            horizontal: dense ? 8 : 11,
            vertical: dense ? 3 : 6,
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (!dense) ...[
                Container(
                  width: 8,
                  height: 8,
                  decoration: BoxDecoration(color: c, shape: BoxShape.circle),
                ),
                const SizedBox(width: 6),
              ],
              Text(
                label,
                style: TextStyle(
                  fontSize: dense ? 12 : 13,
                  fontWeight: FontWeight.w700,
                  color: Color.lerp(c, Colors.black, 0.35),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// On a project's GitHub card: a pill per standard and "N of M working".
class ProjectStandards extends StatelessWidget {
  const ProjectStandards({super.key, required this.listId});
  final int listId;

  @override
  Widget build(BuildContext context) {
    final store = StoreScope.of(context);
    final std = AppStandards(store);
    final list = std.list;
    final scheme = Theme.of(context).colorScheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _Heading(
          'APP STANDARDS',
          trailing: '${std.greenIn(listId)} of ${list.length} working',
        ),
        Wrap(
          spacing: 6,
          runSpacing: 6,
          children: [
            for (final s in list)
              StandardPill(
                key: ValueKey('std-$listId-${s.id}'),
                label: s.name,
                state: std.markOf(listId, s).state,
                onTap: () => showStandardSheet(context, listId, s),
              ),
            ActionChip(
              key: ValueKey('std-add-$listId'),
              avatar: const Icon(Icons.add_rounded, size: 16),
              label: const Text('Standard'),
              shape: StadiumBorder(
                side: BorderSide(color: scheme.outlineVariant),
              ),
              onPressed: () => addStandard(context),
            ),
          ],
        ),
      ],
    );
  }
}

class _Heading extends StatelessWidget {
  const _Heading(this.text, {this.trailing = ''});
  final String text;
  final String trailing;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.fromLTRB(2, 12, 4, 6),
      child: Row(
        children: [
          Expanded(
            child: Text(
              text,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontFamily: 'Manrope',
                fontWeight: FontWeight.w800,
                fontSize: 12,
                letterSpacing: 1.1,
                color: scheme.onSurfaceVariant,
              ),
            ),
          ),
          const SizedBox(width: 8),
          Text(
            trailing,
            style: TextStyle(fontSize: 12, color: scheme.onSurfaceVariant),
          ),
        ],
      ),
    );
  }
}

/// Add a standard to the list for all your apps.
Future<void> addStandard(BuildContext context) async {
  final store = StoreScope.read(context);
  final c = TextEditingController();
  final name = await showDialog<String>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: const Text('New app standard'),
      content: TextField(
        key: const ValueKey('std-new-name'),
        controller: c,
        autofocus: true,
        textCapitalization: TextCapitalization.sentences,
        decoration: const InputDecoration(
          hintText: 'e.g. Controller support',
          helperText: 'Every app is checked against it.',
        ),
        onSubmitted: (v) => Navigator.pop(ctx, v),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(ctx),
          child: const Text('Cancel'),
        ),
        FilledButton(
          key: const ValueKey('std-new-save'),
          onPressed: () => Navigator.pop(ctx, c.text),
          child: const Text('Add'),
        ),
      ],
    ),
  );
  Future<void>.delayed(const Duration(seconds: 1), c.dispose);
  if (name == null || name.trim().isEmpty) return;
  await AppStandards(store).add(name);
}

/// Tap a pill: Working / Not right yet / Not set up, a note, Save, and
/// "Ask Claude to add / fix it".
Future<void> showStandardSheet(
  BuildContext context,
  int listId,
  AppStandard s,
) => showModalBottomSheet<void>(
  context: context,
  isScrollControlled: true,
  showDragHandle: true,
  builder: (_) => _StandardSheet(listId: listId, standard: s),
);

class _StandardSheet extends StatefulWidget {
  const _StandardSheet({required this.listId, required this.standard});
  final int listId;
  final AppStandard standard;

  @override
  State<_StandardSheet> createState() => _StandardSheetState();
}

class _StandardSheetState extends State<_StandardSheet> {
  late final TaskStore _store = StoreScope.read(context);
  late final StandardMark _mark = AppStandards(_store)
      .markOf(widget.listId, widget.standard);
  late StandardState _state = _mark.state;
  late final _note = TextEditingController(text: _mark.note);

  @override
  void dispose() {
    _note.dispose();
    super.dispose();
  }

  String get _app => _store.index.list(widget.listId)?.name ?? 'this app';

  Future<void> _save() async {
    await AppStandards(_store)
        .setMark(widget.listId, widget.standard.id, _state, note: _note.text);
    if (mounted) Navigator.pop(context);
  }

  Future<void> _ask() async {
    final s = widget.standard;
    final note = _note.text.trim();
    final text = [
      _state == StandardState.red
          ? 'App standard to add to $_app: ${s.name}.'
          : 'App standard to fix in $_app: ${s.name} (not working as intended yet).',
      if (s.blurb.isNotEmpty) 'What it means: ${s.blurb}',
      if (note.isNotEmpty) 'Notes: $note',
    ].join('\n');
    await AppStandards(_store)
        .setMark(widget.listId, s.id, _state, note: _note.text);
    if (!mounted) return;
    await sendToClaude(
      context,
      text,
      run: TestRun.forProject(_store, widget.listId),
    );
    if (mounted) Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    final s = widget.standard;
    final scheme = Theme.of(context).colorScheme;
    return SafeArea(
      child: Padding(
        padding: EdgeInsets.fromLTRB(
          18,
          0,
          18,
          16 + MediaQuery.viewInsetsOf(context).bottom,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              '${s.name} · $_app',
              style: const TextStyle(
                fontFamily: 'Manrope',
                fontWeight: FontWeight.w800,
                fontSize: 18,
              ),
            ),
            if (s.blurb.isNotEmpty)
              Text(s.blurb, style: TextStyle(color: scheme.onSurfaceVariant)),
            if (_mark.auto && _mark.state == StandardState.yellow)
              Padding(
                padding: const EdgeInsets.only(top: 4),
                child: Text(
                  'Found on GitHub. Mark it working once you’ve checked it.',
                  style: TextStyle(
                    fontSize: 12,
                    color: scheme.onSurfaceVariant,
                  ),
                ),
              ),
            const SizedBox(height: 8),
            for (final st in StandardState.values)
              AnimatedContainer(
                duration: const Duration(milliseconds: 180),
                margin: const EdgeInsets.symmetric(vertical: 3),
                decoration: BoxDecoration(
                  color: st == _state
                      ? stdColor(st).withValues(alpha: 0.1)
                      : Colors.transparent,
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(
                    color: st == _state ? stdColor(st) : Colors.transparent,
                    width: 2,
                  ),
                ),
                child: Material(
                  type: MaterialType.transparency,
                  child: ListTile(
                    key: ValueKey('std-set-${st.name}'),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14),
                    ),
                    leading: CircleAvatar(
                      radius: 12,
                      backgroundColor: stdColor(st).withValues(alpha: 0.2),
                      child: CircleAvatar(
                        radius: 5,
                        backgroundColor: stdColor(st),
                      ),
                    ),
                    title: Text(
                      stdLabel(st),
                      style: const TextStyle(fontWeight: FontWeight.w600),
                    ),
                    subtitle: Text(stdDetail(st)),
                    onTap: () => setState(() => _state = st),
                  ),
                ),
              ),
            const SizedBox(height: 6),
            TextField(
              key: const ValueKey('std-note'),
              controller: _note,
              maxLines: 3,
              minLines: 1,
              textCapitalization: TextCapitalization.sentences,
              decoration: const InputDecoration(
                labelText: 'Note (optional)',
                hintText: 'e.g. update tile shows but restarts twice',
                border: OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 12),
            FilledButton(
              key: const ValueKey('std-save'),
              onPressed: _save,
              child: const Text('Save'),
            ),
            const SizedBox(height: 6),
            if (_state != StandardState.green)
              OutlinedButton.icon(
                key: const ValueKey('std-ask'),
                onPressed: _ask,
                icon: const Icon(Icons.auto_awesome_rounded),
                label: Text(
                  _state == StandardState.red
                      ? 'Ask Claude to add it'
                      : 'Ask Claude to fix it',
                ),
              ),
          ],
        ),
      ),
    );
  }
}

/// "How builds are going": one bar per recent build, colored by how your
/// test went, as tall as the build took; then three numbers.
class BuildStrip extends StatelessWidget {
  const BuildStrip({super.key, required this.listId});
  final int listId;

  @override
  Widget build(BuildContext context) {
    final store = StoreScope.of(context);
    final dots = buildDots(store, listId);
    if (dots.isEmpty) return const SizedBox.shrink();
    final scheme = Theme.of(context).colorScheme;
    final longest = dots
        .map((d) => d.took?.inSeconds ?? 0)
        .fold<int>(1, (a, b) => b > a ? b : a);
    Color colorOf(BuildDot d) => d.failed
        ? stdRed.withValues(alpha: 0.45)
        : switch (d.verdict) {
            Verdict.works => stdGreen,
            Verdict.partly => stdYellow,
            Verdict.problem => stdRed,
            null => scheme.outlineVariant,
          };
    final tested = [
      for (final d in dots)
        if (d.verdict != null) d,
    ];
    final worked = tested.where((d) => d.verdict == Verdict.works).length;
    final times = [
      for (final d in dots)
        if (d.took != null && !d.failed) d.took!.inSeconds,
    ]..sort();
    final usual = times.isEmpty ? null : times[times.length ~/ 2];
    final lastRun = buildDotsLast(store, listId);
    final days = lastRun == null
        ? null
        : DateTime(store.now.year, store.now.month, store.now.day)
              .difference(DateTime(lastRun.year, lastRun.month, lastRun.day))
              .inDays;
    String mmss(int s) => '${s ~/ 60}:${(s % 60).toString().padLeft(2, '0')}';
    Widget kpi(String big, String small, String key) => Expanded(
      child: Container(
        key: ValueKey(key),
        padding: const EdgeInsets.fromLTRB(10, 8, 8, 8),
        decoration: BoxDecoration(
          color: scheme.surfaceContainerHighest.withValues(alpha: 0.5),
          borderRadius: BorderRadius.circular(14),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              big,
              style: const TextStyle(
                fontFamily: 'Manrope',
                fontWeight: FontWeight.w800,
                fontSize: 17,
              ),
            ),
            Text(
              small,
              style: TextStyle(fontSize: 11.5, color: scheme.onSurfaceVariant),
            ),
          ],
        ),
      ),
    );
    return Column(
      key: ValueKey('build-strip-$listId'),
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _Heading('HOW BUILDS ARE GOING', trailing: 'last ${dots.length}'),
        SizedBox(
          height: 60,
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              for (final (i, d) in dots.indexed)
                Expanded(
                  child: Tooltip(
                    message:
                        'Build ${d.build}'
                        '${d.failed ? ' · failed to build' : ''}'
                        '${d.verdict == null ? '' : ' · ${d.verdict!.name}'}'
                        '${d.took == null ? '' : ' · ${mmss(d.took!.inSeconds)}'}',
                    child: TweenAnimationBuilder<double>(
                      tween: Tween(begin: 0, end: 1),
                      duration: Duration(milliseconds: 380 + i * 30),
                      curve: Curves.easeOutBack,
                      builder: (_, v, _) => Container(
                        key: ValueKey('strip-${d.build}'),
                        margin: const EdgeInsets.symmetric(horizontal: 2),
                        height:
                            (14 +
                                46 *
                                    ((d.took?.inSeconds ?? 0) / longest).clamp(
                                      0.0,
                                      1.0,
                                    )) *
                            v.clamp(0.0, 1.2),
                        decoration: BoxDecoration(
                          color: colorOf(d),
                          borderRadius: const BorderRadius.vertical(
                            top: Radius.circular(4),
                            bottom: Radius.circular(2),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
        Padding(
          padding: const EdgeInsets.only(top: 4),
          child: Row(
            children: [
              Text(
                'build ${dots.first.build}',
                style: TextStyle(fontSize: 11, color: scheme.onSurfaceVariant),
              ),
              Expanded(
                child: Text(
                  'taller = took longer',
                  textAlign: TextAlign.center,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 11,
                    color: scheme.onSurfaceVariant,
                  ),
                ),
              ),
              Text(
                '${dots.last.build}',
                style: TextStyle(fontSize: 11, color: scheme.onSurfaceVariant),
              ),
            ],
          ),
        ),
        Padding(
          padding: const EdgeInsets.only(top: 4),
          child: Wrap(
            spacing: 10,
            children: [
              for (final (c, l) in [
                (stdGreen, 'worked'),
                (stdYellow, 'partly'),
                (stdRed, 'problem'),
                (stdRed.withValues(alpha: 0.45), 'failed to build'),
                (scheme.outlineVariant, 'not tested'),
              ])
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Container(
                      width: 9,
                      height: 9,
                      decoration: BoxDecoration(
                        color: c,
                        borderRadius: BorderRadius.circular(2),
                      ),
                    ),
                    const SizedBox(width: 4),
                    Text(
                      l,
                      style: TextStyle(
                        fontSize: 11,
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
            ],
          ),
        ),
        const SizedBox(height: 8),
        Row(
          children: [
            kpi(
              tested.isEmpty ? '–' : '$worked of ${tested.length}',
              'tested builds worked',
              'kpi-worked-$listId',
            ),
            const SizedBox(width: 6),
            kpi(
              usual == null ? '–' : mmss(usual),
              'usual build time',
              'kpi-time-$listId',
            ),
            const SizedBox(width: 6),
            kpi(
              days == null
                  ? '–'
                  : days == 0
                  ? 'Today'
                  : '$days day${days == 1 ? '' : 's'}',
              days == 0 ? 'last build' : 'since last build',
              'kpi-last-$listId',
            ),
          ],
        ),
      ],
    );
  }
}

/// On Test Run's home: every standard × every app, tap a dot to set it.
class StandardsAcrossApps extends StatelessWidget {
  const StandardsAcrossApps({super.key});

  @override
  Widget build(BuildContext context) {
    final store = StoreScope.of(context);
    final std = AppStandards(store);
    final apps = std.projects;
    final scheme = Theme.of(context).colorScheme;
    final list = std.list;
    return Card(
      key: const ValueKey('std-across'),
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 14, 12, 12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const Icon(Icons.verified_rounded, color: stdGreen),
                const SizedBox(width: 8),
                const Expanded(
                  child: Text(
                    'App standards',
                    style: TextStyle(
                      fontFamily: 'Manrope',
                      fontWeight: FontWeight.w800,
                      fontSize: 17,
                    ),
                  ),
                ),
                IconButton(
                  key: const ValueKey('std-across-add'),
                  tooltip: 'Add a standard',
                  icon: const Icon(Icons.add_rounded),
                  onPressed: () => addStandard(context),
                ),
              ],
            ),
            Text(
              'Every app you build is checked against these. Tap a pill to '
              'set it; hold a standard to rename, move or remove it.',
              style: TextStyle(fontSize: 12.5, color: scheme.onSurfaceVariant),
            ),
            if (apps.isEmpty)
              Padding(
                padding: const EdgeInsets.only(top: 10),
                child: Text(
                  'Link a project to GitHub to check it here.',
                  style: TextStyle(color: scheme.onSurfaceVariant),
                ),
              )
            else ...[
              const _Heading('ACROSS YOUR APPS'),
              for (final s in list)
                Padding(
                  padding: const EdgeInsets.only(bottom: 6),
                  child: Row(
                    children: [
                      Expanded(
                        child: InkWell(
                          key: ValueKey('std-row-${s.id}'),
                          borderRadius: BorderRadius.circular(8),
                          onLongPress: () => _editStandard(context, s),
                          child: Padding(
                            padding: const EdgeInsets.symmetric(vertical: 4),
                            child: Text(
                              s.name,
                              style: const TextStyle(fontSize: 13.5),
                            ),
                          ),
                        ),
                      ),
                      Wrap(
                        spacing: 4,
                        children: [
                          for (final id in apps)
                            Tooltip(
                              message:
                                  '${store.index.list(id)!.name}: '
                                  '${stdLabel(std.markOf(id, s).state)}',
                              child: _AppCell(
                                key: ValueKey('std-cell-$id-${s.id}'),
                                listId: id,
                                state: std.markOf(id, s).state,
                                onTap: () => showStandardSheet(context, id, s),
                              ),
                            ),
                        ],
                      ),
                    ],
                  ),
                ),
              Padding(
                padding: const EdgeInsets.only(top: 4),
                child: Wrap(
                  spacing: 12,
                  children: [
                    for (final id in apps)
                      Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          runIcon(store, id, size: 16),
                          const SizedBox(width: 4),
                          Text(
                            '${store.index.list(id)!.name} · '
                            '${std.greenIn(id)}/${list.length}',
                            style: TextStyle(
                              fontSize: 11.5,
                              color: scheme.onSurfaceVariant,
                            ),
                          ),
                        ],
                      ),
                  ],
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

/// One app's icon in a ring the color of how it does on a standard.
class _AppCell extends StatelessWidget {
  const _AppCell({
    super.key,
    required this.listId,
    required this.state,
    required this.onTap,
  });
  final int listId;
  final StandardState state;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = stdColor(state);
    return InkWell(
      customBorder: const CircleBorder(),
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 220),
        padding: const EdgeInsets.all(2.5),
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: c.withValues(alpha: 0.15),
          border: Border.all(color: c, width: 2.2),
        ),
        child: Opacity(
          opacity: state == StandardState.red ? 0.55 : 1,
          child: runIcon(StoreScope.of(context), listId, size: 24),
        ),
      ),
    );
  }
}

Future<void> _editStandard(BuildContext context, AppStandard s) async {
  final store = StoreScope.read(context);
  final std = AppStandards(store);
  final v = await showModalBottomSheet<String>(
    context: context,
    showDragHandle: true,
    builder: (c) => SafeArea(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          ListTile(
            title: Text(
              s.name,
              style: const TextStyle(fontWeight: FontWeight.w700),
            ),
          ),
          ListTile(
            key: const ValueKey('std-rename'),
            leading: const Icon(Icons.edit_rounded),
            title: const Text('Rename'),
            onTap: () => Navigator.pop(c, 'rename'),
          ),
          ListTile(
            key: const ValueKey('std-up'),
            leading: const Icon(Icons.arrow_upward_rounded),
            title: const Text('Move up'),
            onTap: () => Navigator.pop(c, 'up'),
          ),
          ListTile(
            key: const ValueKey('std-down'),
            leading: const Icon(Icons.arrow_downward_rounded),
            title: const Text('Move down'),
            onTap: () => Navigator.pop(c, 'down'),
          ),
          ListTile(
            key: const ValueKey('std-remove'),
            leading: const Icon(Icons.delete_outline_rounded),
            title: const Text('Remove from all apps'),
            onTap: () => Navigator.pop(c, 'remove'),
          ),
        ],
      ),
    ),
  );
  switch (v) {
    case 'up':
      await std.move(s.id, -1);
    case 'down':
      await std.move(s.id, 1);
    case 'remove':
      await std.remove(s.id);
    case 'rename':
      if (!context.mounted) return;
      final c = TextEditingController(text: s.name);
      final name = await showDialog<String>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text('Rename standard'),
          content: TextField(controller: c, autofocus: true),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(ctx, c.text),
              child: const Text('Save'),
            ),
          ],
        ),
      );
      Future<void>.delayed(const Duration(seconds: 1), c.dispose);
      if (name != null && name.trim().isNotEmpty) {
        await std.rename(s.id, name);
      }
  }
}
