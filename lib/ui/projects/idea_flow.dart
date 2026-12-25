import 'package:material_ui/material_ui.dart';

import '../../core/testrun.dart';
import '../../data/test_run.dart';
import '../../data/vibe_sync.dart';
import '../../platform/file_vault.dart';
import '../../platform/links.dart';
import '../settings/test_run_bits.dart' show PriorityDot;
import '../settings/test_run_screen.dart' show IdeaEditor;
import '../store_scope.dart';
import '../voice.dart';
import '../widgets/copy_text.dart';
import '../widgets/keep_place.dart' show Draft;

/// Build 347 (renders r-idea-steps, r-ideas-fields-4): ideas go
/// Idea → Discussion → Planned → Finished inside each app's page. This
/// file has the Add an idea sheet (also in the + bubble), the 4-dot
/// track and an idea's Discussion log.

/// High red, Medium yellow, None white (with a gray ring on light).
Color levelColor(int p) => switch (p) {
  1 => const Color(0xFFFF5C6C),
  3 => const Color(0xFFFFD166),
  _ => const Color(0xFFE8EEF0),
};

/// The run for [projectId] (null = Calm Tasks itself).
TestRun runOf(BuildContext context, int? projectId) {
  final store = StoreScope.read(context);
  return projectId == null
      ? TestRun.of(store)
      : TestRun.forProject(store, projectId);
}

/// Opens Add an idea. [screen] is the page it was opened from; its
/// section is picked for you (you can change it).
Future<String?> showNewIdea(
  BuildContext context, {
  int? projectId,
  String? screen,
  String title = '',
}) => showModalBottomSheet<String>(
  context: context,
  isScrollControlled: true,
  showDragHandle: true,
  useSafeArea: true,
  builder: (_) =>
      NewIdeaSheet(projectId: projectId, screen: screen, title: title),
);

class NewIdeaSheet extends StatefulWidget {
  const NewIdeaSheet({super.key, this.projectId, this.screen, this.title = ''});
  final int? projectId;
  final String? screen;
  final String title;

  @override
  State<NewIdeaSheet> createState() => _NewIdeaSheetState();
}

class _NewIdeaSheetState extends State<NewIdeaSheet> {
  late int? _project = widget.projectId;
  late final _title = TextEditingController(text: widget.title);
  final _thought = TextEditingController();
  final _why = TextEditingController();
  final _tags = TextEditingController();
  final _link = TextEditingController();
  final _renderWhat = TextEditingController();
  late final _draft = Draft.of(context, 'idea.add.thought', _thought);
  int _level = 5;
  String _kind = '';
  String? _section;
  bool _render = false;
  bool _busy = false;
  final _files = <String>[];

  @override
  void initState() {
    super.initState();
    final s = widget.screen?.trim() ?? '';
    if (s.isNotEmpty) _section = sectionOf(s);
    _title.addListener(() => setState(() {}));
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _draft;
  }

  @override
  void dispose() {
    _draft.dispose();
    for (final c in [_title, _thought, _why, _tags, _link, _renderWhat]) {
      c.dispose();
    }
    super.dispose();
  }

  /// Calm Tasks, then your other vibe code projects.
  List<(int?, String)> _apps() {
    final store = StoreScope.read(context);
    final sync = VibeSync.of(store);
    return [
      (null, 'Calm Tasks'),
      for (final e in sync.links.entries)
        if (e.key != ownRepo)
          if (store.index.list(e.value) case final l? when !l.archived)
            (l.id, l.name),
    ];
  }

  Future<void> _pickSection(TestRun run) async {
    final picked = await showModalBottomSheet<String>(
      context: context,
      showDragHandle: true,
      builder: (c) => SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
          child: Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final s in {?_section, ...run.allSections})
                ChoiceChip(
                  key: ValueKey('idea-add-section-$s'),
                  label: Text(s),
                  selected: s == _section,
                  onSelected: (_) => Navigator.pop(c, s),
                ),
            ],
          ),
        ),
      ),
    );
    if (picked != null && mounted) setState(() => _section = picked);
  }

  Future<void> _save() async {
    final title = _title.text.trim();
    if (title.isEmpty || _busy) return;
    setState(() => _busy = true);
    final run = runOf(context, _project);
    final link = _link.text.trim();
    final thought = _thought.text.trim();
    final tags = [
      for (final w in _tags.text.split(RegExp(r'[\s,]+')))
        if (w.replaceAll('#', '').trim() case final t when t.isNotEmpty) t,
    ];
    final what = _render ? _renderWhat.text.trim() : '';
    final key = await run.addIdea(
      title,
      bug: _kind == 'bug',
      page: widget.screen,
      note: [
        'Idea added',
        if (_kind.isNotEmpty || _level != 5)
          '(${[if (_kind.isNotEmpty) ideaKinds[_kind]!, if (_level != 5) '${ideaLevelName(_level)} priority'].join(' · ')})',
      ].join(' '),
      brief: IdeaBrief(
        title: title,
        details: [
          thought,
          if (link.isNotEmpty) 'Link: $link',
        ].where((x) => x.isNotEmpty).join('\n\n'),
        why: _why.text.trim(),
        kind: _kind,
        render: _render ? (what.isEmpty ? 'A render of this idea' : what) : '',
        files: [..._files],
      ),
    );
    if (key == null) {
      if (mounted) setState(() => _busy = false);
      return;
    }
    await run.setMeta(
      key,
      ItemMeta(section: _section, tags: tags).withLevel(_level),
      log: false,
    );
    if (_render) {
      await run.logIdea(
        key,
        'render',
        'Render requested: ${what.isEmpty ? 'a render of this idea' : what}',
      );
    }
    _draft.sent();
    if (!mounted) return;
    final messenger = ScaffoldMessenger.maybeOf(context);
    Navigator.of(context).pop(key);
    messenger?.showSnackBar(
      SnackBar(content: Text('Added to ${run.appName} › Ideas')),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final apps = _apps();
    final run = runOf(context, _project);
    final name = apps
        .firstWhere((a) => a.$1 == _project, orElse: () => apps.first)
        .$2;
    Widget label(String t, [String hint = '']) => Padding(
      padding: const EdgeInsets.only(top: 14, bottom: 6),
      child: Row(
        children: [
          Text(t, style: theme.textTheme.labelLarge),
          const Spacer(),
          if (hint.isNotEmpty)
            Text(
              hint,
              style: TextStyle(fontSize: 11.5, color: scheme.onSurfaceVariant),
            ),
        ],
      ),
    );
    InputDecoration box(String hint, [TextEditingController? mic]) =>
        InputDecoration(
          hintText: hint,
          border: const OutlineInputBorder(),
          isDense: true,
          suffixIcon: mic == null ? null : micSuffix(context, mic),
        );
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: SingleChildScrollView(
        key: const ValueKey('idea-add-sheet'),
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    '💡 New idea',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.titleLarge,
                  ),
                ),
                PopupMenuButton<int?>(
                  key: const ValueKey('idea-add-app'),
                  tooltip: 'Which app',
                  onSelected: (p) => setState(() => _project = p),
                  itemBuilder: (_) => [
                    for (final a in apps)
                      PopupMenuItem(value: a.$1, child: Text(a.$2)),
                  ],
                  child: Chip(
                    label: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 140),
                      child: Text(
                        '$name ▾',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    visualDensity: VisualDensity.compact,
                  ),
                ),
              ],
            ),
            Text(
              'Lands in $name › Ideas',
              style: TextStyle(fontSize: 12, color: scheme.onSurfaceVariant),
            ),
            label('Title', 'required'),
            TextField(
              key: const ValueKey('idea-add-title'),
              controller: _title,
              autofocus: false,
              textCapitalization: TextCapitalization.sentences,
              decoration: box('A short name for the idea'),
            ),
            label('Priority'),
            LevelPicker(
              value: _level,
              onChanged: (p) => setState(() => _level = p),
            ),
            label('Where in the app', 'section'),
            InkWell(
              key: const ValueKey('idea-add-section'),
              borderRadius: BorderRadius.circular(8),
              onTap: () => _pickSection(run),
              child: InputDecorator(
                decoration: box('').copyWith(
                  hintText: null,
                  suffixIcon: const Icon(Icons.expand_more_rounded),
                ),
                child: Text(
                  _section ?? 'Pick a section',
                  style: TextStyle(
                    color: _section == null ? scheme.onSurfaceVariant : null,
                  ),
                ),
              ),
            ),
            if (widget.screen?.trim().isNotEmpty ?? false)
              Padding(
                padding: const EdgeInsets.only(top: 4),
                child: Text(
                  'From where you were: ${widget.screen}',
                  style: TextStyle(
                    fontSize: 11.5,
                    color: scheme.onSurfaceVariant,
                  ),
                ),
              ),
            label('What kind?'),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                for (final e in ideaKinds.entries)
                  ChoiceChip(
                    key: ValueKey('idea-add-kind-${e.key}'),
                    label: Text(e.value),
                    selected: _kind == e.key,
                    showCheckmark: false,
                    onSelected: (on) => setState(() => _kind = on ? e.key : ''),
                  ),
              ],
            ),
            label('The thought', 'type or talk'),
            TextField(
              key: const ValueKey('idea-add-thought'),
              controller: _thought,
              minLines: 2,
              maxLines: null,
              textCapitalization: TextCapitalization.sentences,
              decoration: box('What are you thinking?', _thought),
            ),
            label('Why it matters'),
            TextField(
              key: const ValueKey('idea-add-why'),
              controller: _why,
              textCapitalization: TextCapitalization.sentences,
              decoration: box('One line: what gets better?'),
            ),
            label('#tags'),
            TextField(
              key: const ValueKey('idea-add-tags'),
              controller: _tags,
              decoration: box('#collab #render'),
            ),
            label('Attach'),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton.icon(
                    key: const ValueKey('idea-add-photo'),
                    onPressed: () async {
                      final more = await FileVault().pickTestRunFiles(
                        photos: true,
                      );
                      if (more.isNotEmpty && mounted) {
                        setState(() => _files.addAll(more));
                      }
                    },
                    icon: const Icon(Icons.photo_outlined, size: 18),
                    label: Text(
                      _files.isEmpty
                          ? 'Screenshot'
                          : '${_files.length} attached',
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: TextField(
                    key: const ValueKey('idea-add-link'),
                    controller: _link,
                    keyboardType: TextInputType.url,
                    decoration: box('🔗 Link'),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            Container(
              padding: const EdgeInsets.fromLTRB(12, 4, 8, 8),
              decoration: BoxDecoration(
                color: const Color(0xFF7AB8FF).withValues(alpha: 0.10),
                border: Border.all(
                  color: const Color(0xFF7AB8FF).withValues(alpha: 0.45),
                ),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Material(
                    type: MaterialType.transparency,
                    child: SwitchListTile(
                      key: const ValueKey('idea-add-render'),
                      contentPadding: EdgeInsets.zero,
                      title: const Text('🖼 Request a render'),
                      value: _render,
                      onChanged: (v) => setState(() => _render = v),
                    ),
                  ),
                  if (_render)
                    TextField(
                      key: const ValueKey('idea-add-render-what'),
                      controller: _renderWhat,
                      textCapitalization: TextCapitalization.sentences,
                      decoration: box('What should it show?'),
                    ),
                ],
              ),
            ),
            const SizedBox(height: 16),
            FilledButton(
              key: const ValueKey('idea-add-save'),
              onPressed: _title.text.trim().isEmpty || _busy ? null : _save,
              child: const Padding(
                padding: EdgeInsets.symmetric(vertical: 12),
                child: Text('Add to Ideas'),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// 🔴 High · 🟡 Medium · ⚪ None.
class LevelPicker extends StatelessWidget {
  const LevelPicker({
    super.key,
    required this.value,
    required this.onChanged,
    this.keyPrefix = 'idea-add-level',
  });
  final int value;
  final ValueChanged<int> onChanged;
  final String keyPrefix;

  @override
  Widget build(BuildContext context) => Row(
    children: [
      for (final p in ideaLevels)
        Expanded(
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 3),
            child: ChoiceChip(
              key: ValueKey('$keyPrefix-$p'),
              showCheckmark: false,
              selected: value == p,
              selectedColor: levelColor(p).withValues(alpha: 0.35),
              avatar: PriorityDot(p, size: 12),
              label: Text(ideaLevelName(p)),
              onSelected: (_) => onChanged(p),
            ),
          ),
        ),
    ],
  );
}

/// Idea ● Discussion ○ Planned ○ Finished, as four small dots.
class IdeaTrack extends StatelessWidget {
  const IdeaTrack({
    super.key,
    required this.stage,
    required this.ink,
    required this.dim,
    this.label,
  });
  final IdeaStage stage;
  final Color ink;
  final Color dim;
  final String? label;

  @override
  Widget build(BuildContext context) {
    final n = stage.index;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        for (var i = 0; i < 4; i++) ...[
          if (i > 0)
            Container(
              width: 12,
              height: 1.5,
              color: i <= n ? ink : dim.withValues(alpha: 0.35),
            ),
          TweenAnimationBuilder<double>(
            tween: Tween(begin: 0.6, end: 1),
            duration: Duration(milliseconds: 260 + 60 * i),
            curve: Curves.easeOutBack,
            builder: (_, v, child) => Transform.scale(scale: v, child: child),
            child: Container(
              width: 7,
              height: 7,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: i <= n ? ink : dim.withValues(alpha: 0.35),
              ),
            ),
          ),
        ],
        const SizedBox(width: 7),
        Flexible(
          child: Text(
            label ?? ideaStageNames[n],
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: 10.5,
              fontWeight: FontWeight.w700,
              color: ink,
            ),
          ),
        ),
      ],
    );
  }
}

/// The stage's words, with the build it's planned for or shipped in.
String stageLabel(TestRun run, Suggestion s) {
  final st = run.stageOf(s);
  return switch (st) {
    IdeaStage.finished => 'Finished · ${run.finishedIn(s)}',
    IdeaStage.planned when s.sentAt != null => 'Planned · sent',
    IdeaStage.planned when run.plannedFor(s.key) != null =>
      'Planned · ${run.plannedFor(s.key)}',
    IdeaStage.planned => 'Planned · next build',
    _ => ideaStageNames[st.index],
  };
}

/// An idea's page: priority, its four steps and the Discussion log.
Future<void> showIdeaLog(BuildContext context, TestRun run, String key) =>
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      useSafeArea: true,
      builder: (_) => IdeaLogSheet(run: run, ideaKey: key),
    );

class IdeaLogSheet extends StatefulWidget {
  const IdeaLogSheet({super.key, required this.run, required this.ideaKey});
  final TestRun run;
  final String ideaKey;

  @override
  State<IdeaLogSheet> createState() => _IdeaLogSheetState();
}

class _IdeaLogSheetState extends State<IdeaLogSheet> {
  final _note = TextEditingController();
  late final _draft = Draft.of(context, 'idea.log.${widget.ideaKey}', _note);

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _draft;
  }

  @override
  void dispose() {
    _draft.dispose();
    _note.dispose();
    super.dispose();
  }

  Future<void> _addNote() async {
    final t = _note.text.trim();
    if (t.isEmpty) return;
    await widget.run.logIdea(widget.ideaKey, 'note', t);
    _draft.sent();
    _note.clear();
  }

  /// The idea and its log, ready to paste into the chat.
  String _chatText(Suggestion s) {
    final b = s.brief;
    final run = widget.run;
    return [
      'Idea for ${run.appName}: ${b.title.isNotEmpty ? b.title : s.text}',
      'Priority: ${ideaLevelName(run.ideaPriority(s))}',
      if (run.meta(s.key).section case final sec?) 'Where in the app: $sec',
      if (b.kind.isNotEmpty) 'Kind: ${ideaKinds[b.kind] ?? b.kind}',
      if (b.details.trim().isNotEmpty) 'The thought: ${b.details.trim()}',
      if (b.why.trim().isNotEmpty) 'Why it matters: ${b.why.trim()}',
      if (b.render.trim().isNotEmpty) 'Render wanted: ${b.render.trim()}',
      '',
      'Discussion so far:',
      for (final e in run.logOf(s.key))
        '- ${e.at.month}/${e.at.day} ${e.kind}: ${e.text}',
      '',
      "Let's pick up from here. #brainstorm",
    ].join('\n');
  }

  Future<void> _chat(Suggestion s) async {
    final store = StoreScope.read(context);
    final sync = VibeSync.of(store);
    final listId = widget.run.projectId ?? sync.links[ownRepo];
    final session = listId == null ? '' : sync.sessionOf(listId);
    await copyText(context, _chatText(s), what: 'the idea and its log');
    await Links.open(
      Uri.parse(session.isEmpty ? 'https://claude.ai/code' : session),
    );
    await widget.run.logIdea(s.key, 'note', 'Opened the chat about it');
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return ListenableBuilder(
      listenable: widget.run,
      builder: (context, _) {
        final run = widget.run;
        final s = run.ideaByKey(widget.ideaKey);
        if (s == null) {
          return const Padding(
            padding: EdgeInsets.all(24),
            child: Text('This idea is gone.'),
          );
        }
        final stage = run.stageOf(s);
        final log = run.logOf(s.key).reversed.toList();
        final title = s.brief.title.isNotEmpty ? s.brief.title : s.text;
        String when(DateTime t) {
          final l = t.toLocal();
          final tod = TimeOfDay.fromDateTime(l).format(context);
          return '${l.month}/${l.day} $tod';
        }

        String kindName(String k) => switch (k) {
          'added' => 'you',
          'note' => 'discussion',
          'changed' => 'changed',
          'planned' => 'planned',
          'sent' => 'sent',
          'render' => 'render',
          'finished' => 'finished',
          _ => k,
        };
        return Padding(
          padding: EdgeInsets.only(
            bottom: MediaQuery.viewInsetsOf(context).bottom,
          ),
          child: SingleChildScrollView(
            key: const ValueKey('idea-log-sheet'),
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(title, style: theme.textTheme.titleLarge),
                const SizedBox(height: 10),
                LevelPicker(
                  keyPrefix: 'idea-log-level',
                  value: run.ideaPriority(s),
                  onChanged: (p) => run.setIdeaLevel(s.key, p),
                ),
                const SizedBox(height: 14),
                _Steps(stage: stage, ink: scheme.primary),
                const SizedBox(height: 4),
                Text(
                  stageLabel(run, s),
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 12,
                    color: scheme.onSurfaceVariant,
                  ),
                ),
                const SizedBox(height: 14),
                Text(
                  'DISCUSSION LOG',
                  style: theme.textTheme.labelSmall?.copyWith(
                    letterSpacing: 1.1,
                    fontWeight: FontWeight.w800,
                    color: scheme.onSurfaceVariant,
                  ),
                ),
                const SizedBox(height: 6),
                TextField(
                  key: const ValueKey('idea-log-note'),
                  controller: _note,
                  minLines: 1,
                  maxLines: null,
                  textCapitalization: TextCapitalization.sentences,
                  decoration: InputDecoration(
                    hintText: 'What we talked about or decided',
                    border: const OutlineInputBorder(),
                    isDense: true,
                    suffixIcon: IconButton(
                      key: const ValueKey('idea-log-add'),
                      tooltip: 'Add to the log',
                      icon: const Icon(Icons.send_rounded),
                      onPressed: _addNote,
                    ),
                  ),
                  onSubmitted: (_) => _addNote(),
                ),
                const SizedBox(height: 10),
                if (log.isEmpty)
                  Text(
                    'Nothing logged yet.',
                    style: TextStyle(color: scheme.onSurfaceVariant),
                  ),
                for (final (i, e) in log.indexed)
                  _LogLine(
                    key: ValueKey('idea-log-${log.length - 1 - i}'),
                    when: '${when(e.at)} · ${kindName(e.kind)}',
                    text: e.text,
                    color: switch (e.kind) {
                      'render' => const Color(0xFF7AB8FF),
                      'note' => const Color(0xFFFFB86C),
                      _ => scheme.primary,
                    },
                    last: i == log.length - 1,
                    onRemove: e.kind == 'note'
                        ? () => run.removeLogEntry(s.key, log.length - 1 - i)
                        : null,
                  ),
                const SizedBox(height: 12),
                FilledButton.icon(
                  key: const ValueKey('idea-log-chat'),
                  onPressed: () => _chat(s),
                  icon: const Text('💬'),
                  label: const Text('Chat (picks up from the log)'),
                ),
                const SizedBox(height: 8),
                Row(
                  children: [
                    if (stage.index < IdeaStage.planned.index)
                      Expanded(
                        child: OutlinedButton.icon(
                          key: const ValueKey('idea-log-plan'),
                          onPressed: () => run.addToBatch([s.key]),
                          icon: const Text('📋'),
                          label: const Text('Plan it'),
                        ),
                      ),
                    if (stage.index < IdeaStage.planned.index)
                      const SizedBox(width: 8),
                    Expanded(
                      child: OutlinedButton.icon(
                        key: const ValueKey('idea-log-edit'),
                        onPressed: () async {
                          final nav = Navigator.of(context);
                          await TestRun.setActive(
                            StoreScope.read(context),
                            run.projectId,
                          );
                          nav.push(IdeaEditor.route(s.key, run.isBugIdea(s)));
                        },
                        icon: const Icon(Icons.edit_rounded, size: 18),
                        label: const Text('Edit details'),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}

class _Steps extends StatelessWidget {
  const _Steps({required this.stage, required this.ink});
  final IdeaStage stage;
  final Color ink;

  @override
  Widget build(BuildContext context) {
    final dim = Theme.of(context).colorScheme.outlineVariant;
    final n = stage.index;
    return Row(
      key: ValueKey('idea-steps-${stage.name}'),
      children: [
        for (var i = 0; i < 4; i++)
          Expanded(
            child: Column(
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Container(
                        height: 1.5,
                        color: i == 0
                            ? Colors.transparent
                            : (i <= n ? ink : dim),
                      ),
                    ),
                    AnimatedContainer(
                      duration: const Duration(milliseconds: 300),
                      curve: Curves.easeOutCubic,
                      width: i == n ? 12 : 9,
                      height: i == n ? 12 : 9,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: i <= n ? ink : dim,
                        boxShadow: i == n
                            ? [
                                BoxShadow(
                                  color: ink.withValues(alpha: 0.35),
                                  blurRadius: 6,
                                  spreadRadius: 2,
                                ),
                              ]
                            : null,
                      ),
                    ),
                    Expanded(
                      child: Container(
                        height: 1.5,
                        color: i == 3
                            ? Colors.transparent
                            : (i < n ? ink : dim),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 4),
                Text(
                  ideaStageNames[i],
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: i == n ? FontWeight.w800 : FontWeight.w500,
                    color: i <= n ? ink : dim,
                  ),
                ),
              ],
            ),
          ),
      ],
    );
  }
}

class _LogLine extends StatelessWidget {
  const _LogLine({
    super.key,
    required this.when,
    required this.text,
    required this.color,
    required this.last,
    this.onRemove,
  });
  final String when;
  final String text;
  final Color color;
  final bool last;
  final VoidCallback? onRemove;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SizedBox(
            width: 16,
            child: Column(
              children: [
                const SizedBox(height: 5),
                Container(
                  width: 8,
                  height: 8,
                  decoration: BoxDecoration(
                    color: color,
                    shape: BoxShape.circle,
                  ),
                ),
                if (!last)
                  Expanded(
                    child: Container(width: 1.2, color: scheme.outlineVariant),
                  ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    when,
                    style: TextStyle(
                      fontSize: 11,
                      fontFamily: 'monospace',
                      color: scheme.onSurfaceVariant,
                    ),
                  ),
                  Text(text, style: const TextStyle(fontSize: 13.5)),
                ],
              ),
            ),
          ),
          if (onRemove != null)
            IconButton(
              visualDensity: VisualDensity.compact,
              tooltip: 'Remove',
              iconSize: 16,
              onPressed: onRemove,
              icon: Icon(Icons.close_rounded, color: scheme.onSurfaceVariant),
            ),
        ],
      ),
    );
  }
}
