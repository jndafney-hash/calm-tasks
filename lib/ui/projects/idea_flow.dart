import 'package:material_ui/material_ui.dart';

import '../../core/renders.dart';
import '../../core/testrun.dart';
import '../../core/vibe.dart' show ComingBuild;
import '../../data/task_store.dart';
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
import 'render_review.dart' show RenderPicture, openRender;
import 'vibe_panel.dart' show runFor;

/// Build 347 (renders r-idea-steps, r-ideas-fields-4): ideas go
/// Idea → Discussion → Planned → Finished inside each app's page. This
/// file has the Add an idea sheet (also in the + bubble), the 4-dot
/// track and an idea's Discussion log.

/// Urgent red, High orange, Medium yellow, Low white (gray ring on light).
Color levelColor(int p) => switch (p) {
  urgentLevel => const Color(0xFFFF5C6C),
  1 => const Color(0xFFFF9A3C),
  3 => const Color(0xFFFFD166),
  _ => const Color(0xFFE8EEF0),
};

// ---- Build 349: renders and decisions in an idea's log ----

String _ideaTitle(Suggestion s) =>
    (s.brief.title.isNotEmpty ? s.brief.title : s.text).trim();

/// Which idea a render is for. Claude's `idea` (the idea's ref or its
/// title) wins; else the idea whose title the render's title or about
/// mentions (the longest one, 6+ letters).
Suggestion? ideaForRender(TestRun run, VibeRender r) =>
    _matchRender(_titlesOf(run), r);

List<(Suggestion, String)> _titlesOf(TestRun run) => [
  for (final s in run.suggestions) (s, _ideaTitle(s).toLowerCase()),
];

Suggestion? _matchRender(List<(Suggestion, String)> ideas, VibeRender r) {
  final want = r.idea.trim().toLowerCase();
  if (want.isNotEmpty) {
    for (final (s, t) in ideas) {
      if (s.key.toLowerCase() == want || t == want) return s;
    }
  }
  final hay = '${r.title} ${r.about}'.toLowerCase();
  Suggestion? best;
  var len = 0;
  for (final (s, t) in ideas) {
    if (t.length >= 6 && t.length > len && hay.contains(t)) {
      best = s;
      len = t.length;
    }
  }
  return best;
}

/// The project whose renders [run] shares (Calm Tasks: its own repo).
int? renderListOf(TaskStore store, TestRun run) =>
    run.projectId ?? VibeSync.of(store).links[ownRepo];

/// The renders made for idea [s].
List<VibeRender> rendersForIdea(TaskStore store, TestRun run, Suggestion s) {
  final listId = renderListOf(store, run);
  if (listId == null) return const [];
  final titles = _titlesOf(run);
  return [
    for (final r in VibeSync.of(store).rendersOf(listId))
      if (_matchRender(titles, r)?.key == s.key) r,
  ];
}

/// After you answer a render: the decision goes in its idea's log.
Future<void> logRenderDecision(TaskStore store, int listId, String id) async {
  final r = VibeSync.of(store)
      .rendersOf(listId)
      .where((x) => x.id == id)
      .firstOrNull;
  if (r == null) return;
  final run = runFor(store, listId);
  final s = ideaForRender(run, r);
  if (s == null) return;
  await run.logIdea(s.key, 'decision', '${r.title}: ${r.decision}');
  // Build 351: a 🧩 Problem whose ideas you picked (or mixed) becomes a
  // 🔧 Change with Must have filled in from the chosen options.
  if (s.brief.kind != 'problem') return;
  if (r.none) {
    await run.logIdea(s.key, 'render', 'Asked Claude for new ideas');
    return;
  }
  final c = r.chosen;
  if (c.isEmpty) return;
  final must = [for (final i in c) '${VibeRender.letter(i)}: ${r.options[i]}']
      .join('\n');
  await run.saveBrief(
    s.key,
    s.brief.copyWith(
      kind: 'change',
      must: [
        if (s.brief.must.trim().isNotEmpty) s.brief.must.trim(),
        must,
      ].join('\n'),
    ),
  );
  await run.logIdea(
    s.key,
    'changed',
    'Now a 🔧 Change: Plan it is filled in from '
        '${c.length == 1 ? 'option ${VibeRender.letter(c.single)}' : 'the mix'}',
  );
}

/// The idea and what's asked, ready to paste into the app's chat.
String ideaPrompt(
  TaskStore store,
  TestRun run,
  Suggestion s,
) => suggestionReport(
  [s],
  app: run.projectId == null
      ? run.appName
      : '${run.appName} (${VibeSync.of(store).repoOf(run.projectId!) ?? ''})',
  build: run.currentBuild,
  isBug: run.isBugIdea,
  about: (x) => [
    'Source: ${run.ideaSection(x)}',
    'Priority: ${ideaLevelName(run.ideaPriority(x))}',
  ].join(' · '),
);

/// Build 351: 🧩 Ask Claude for ideas. Marked sent first (so it's kept
/// even if the chat doesn't open), then copied and the chat opened.
Future<void> askClaudeForIdeas(
  BuildContext context,
  TestRun run,
  String key,
) async {
  final store = StoreScope.read(context);
  final s = run.ideaByKey(key);
  if (s == null) return;
  final n = s.brief.ideas < 2 ? 3 : s.brief.ideas;
  await run.markSent([key]);
  await run.logIdea(key, 'render', 'Asked Claude for $n ideas');
  final text = ideaPrompt(store, run, run.ideaByKey(key) ?? s);
  final listId = renderListOf(store, run);
  final session = listId == null ? '' : VibeSync.of(store).sessionOf(listId);
  if (!context.mounted) return;
  await copyText(context, text, what: 'the problem');
  await Links.open(
    Uri.parse(session.isEmpty ? 'https://claude.ai/code' : session),
  );
}

/// Build 351: answer a render right from the idea's log: [chosen] one
/// option (pick), several (mix) or none of these.
Future<void> answerFromLog(
  BuildContext context,
  int listId,
  VibeRender r, {
  List<int> chosen = const [],
  bool none = false,
}) async {
  final store = StoreScope.read(context);
  final sync = VibeSync.of(store);
  final pick = !none && chosen.length == 1 ? chosen.single : -1;
  final mix = !none && chosen.length > 1 ? chosen : const <int>[];
  await sync.answerRender(listId, r.id, pick: pick, mix: mix, none: none);
  await logRenderDecision(store, listId, r.id);
  final text = r.answerText(pick: pick, mix: mix, none: none);
  final session = sync.sessionOf(listId);
  if (!context.mounted) return;
  await copyText(context, text, what: 'your answer');
  await Links.open(
    Uri.parse(session.isEmpty ? 'https://claude.ai/code' : session),
  );
}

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
  final _when = TextEditingController();
  final _avoid = TextEditingController();
  late final _draft = Draft.of(context, 'idea.add.thought', _thought);

  /// Build 351: a 🧩 Problem asks for this many ideas.
  int _count = 3;
  bool get _problem => _kind == 'problem';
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
    for (final c in [
      _title,
      _thought,
      _why,
      _tags,
      _link,
      _renderWhat,
      _when,
      _avoid,
    ]) {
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
    final what = _render && !_problem ? _renderWhat.text.trim() : '';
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
        render: _problem
            ? '$_count ways to fix it'
            : _render
            ? (what.isEmpty ? 'A render of this idea' : what)
            : '',
        now: _problem ? _when.text.trim() : '',
        avoid: _problem ? _avoid.text.trim() : '',
        ideas: _problem ? _count : 0,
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
    if (_render && !_problem) {
      await run.logIdea(
        key,
        'render',
        'Render requested: ${what.isEmpty ? 'a render of this idea' : what}',
      );
    }
    _draft.sent();
    if (!mounted) return;
    final messenger = ScaffoldMessenger.maybeOf(context);
    final problem = _problem;
    if (problem) {
      // Copies the problem and opens the chat; the sheet closes after.
      await askClaudeForIdeas(context, run, key);
      if (!mounted) return;
    }
    Navigator.of(context).pop(key);
    messenger?.showSnackBar(
      SnackBar(
        content: Text(
          problem
              ? 'Problem copied: paste it in the chat. Ideas come back as a render'
              : 'Added to ${run.appName} › Ideas',
        ),
      ),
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
          Flexible(
            child: Text(
              t,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: theme.textTheme.labelLarge,
            ),
          ),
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
            label(_problem ? "What's wrong" : 'The thought', 'type or talk'),
            TextField(
              key: const ValueKey('idea-add-thought'),
              controller: _thought,
              minLines: 2,
              maxLines: null,
              textCapitalization: TextCapitalization.sentences,
              decoration: box(
                _problem ? 'What bugs you about it?' : 'What are you thinking?',
                _thought,
              ),
            ),
            if (_problem) ...[
              label('When it bugs you'),
              TextField(
                key: const ValueKey('idea-add-when'),
                controller: _when,
                textCapitalization: TextCapitalization.sentences,
                decoration: box('e.g. every time I report a bug fast'),
              ),
              label("Don't want / already tried"),
              TextField(
                key: const ValueKey('idea-add-avoid'),
                controller: _avoid,
                textCapitalization: TextCapitalization.sentences,
                decoration: box('e.g. no bigger menus'),
              ),
              label('How many ideas?'),
              Wrap(
                spacing: 6,
                children: [
                  for (final n in [2, 3, 4])
                    ChoiceChip(
                      key: ValueKey('idea-add-count-$n'),
                      label: Text('$n'),
                      selected: _count == n,
                      showCheckmark: false,
                      onSelected: (_) => setState(() => _count = n),
                    ),
                ],
              ),
            ],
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
            if (!_problem)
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
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 12),
                child: Text(
                  _problem ? '🧩 Ask Claude for ideas' : 'Add to Ideas',
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// !! Urgent · High · Medium · Low.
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
  Widget build(BuildContext context) => Wrap(
    spacing: 6,
    runSpacing: 6,
    children: [
      for (final p in ideaLevels)
        ChoiceChip(
          key: ValueKey('$keyPrefix-$p'),
          showCheckmark: false,
          selected: value == p,
          selectedColor: levelColor(p).withValues(alpha: 0.35),
          avatar: PriorityDot(p, size: 12, idea: true),
          label: Text(ideaLevelName(p)),
          onSelected: (_) => onChanged(p),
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
String stageLabel(TestRun run, Suggestion s, {List<VibeRender>? renders}) {
  final st = run.stageOf(s);
  if (s.brief.kind == 'problem' && st == IdeaStage.discussion) {
    final rs = renders ?? const <VibeRender>[];
    if (rs.any((r) => r.waiting)) return 'Discussion · ideas to pick';
    if (s.sentAt != null) return 'Discussion · waiting for ideas';
    return 'Discussion · not asked yet';
  }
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
      if (b.kind == 'problem')
        'I know the problem but not the fix: render '
            '${b.ideas < 2 ? 3 : b.ideas} ways to solve it as one render with '
            'options (put "idea": "${s.key}" on it).',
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
          'decision' => 'decision',
          'finished' => 'finished',
          _ => k,
        };
        final store = StoreScope.of(context);
        final renderList = renderListOf(store, run);
        final renders = rendersForIdea(store, run, s);
        // The log, newest first, with this idea's renders in among it.
        final rows = <(DateTime, Widget Function(bool last))>[
          for (final (i, e) in log.indexed)
            (
              e.at,
              (last) => _LogLine(
                key: ValueKey('idea-log-${log.length - 1 - i}'),
                when: '${when(e.at)} · ${kindName(e.kind)}',
                text: e.text,
                color: switch (e.kind) {
                  'render' => const Color(0xFF7AB8FF),
                  'decision' => const Color(0xFF39E58C),
                  'note' => const Color(0xFFFFB86C),
                  _ => scheme.primary,
                },
                last: last,
                onRemove: e.kind == 'note'
                    ? () => run.removeLogEntry(s.key, log.length - 1 - i)
                    : null,
              ),
            ),
          for (final r in renders)
            (
              r.added ?? r.answered ?? DateTime(2000),
              (last) => _LogLine(
                key: ValueKey('idea-log-render-${r.id}'),
                when:
                    '${r.added == null ? '' : '${when(r.added!)} · '}render'
                    '${r.waiting ? ' · ✋ waiting for you' : ''}',
                text: r.waiting ? r.title : '${r.title} · ${r.decision}',
                color: const Color(0xFF7AB8FF),
                last: last,
                below: r.waiting && r.options.length > 1
                    ? _QuickAnswer(
                        key: ValueKey('idea-quick-${r.id}'),
                        render: r,
                        onSend: (chosen, none) => answerFromLog(
                          context,
                          renderList!,
                          r,
                          chosen: chosen,
                          none: none,
                        ),
                        onMore: () => openRender(context, renderList!, r.id),
                      )
                    : null,
                child: GestureDetector(
                  onTap: () => openRender(context, renderList, r.id),
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(10),
                    child: Container(
                      height: 120,
                      width: double.infinity,
                      color: scheme.surfaceContainerHighest,
                      child: RenderPicture(
                        listId: renderList!,
                        render: r,
                        cacheWidth: 600,
                      ),
                    ),
                  ),
                ),
              ),
            ),
        ]..sort((a, b) => b.$1.compareTo(a.$1));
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
                if (s.brief.kind == 'problem') _ProblemBox(s.brief),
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
                  stageLabel(run, s, renders: renders),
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
                if (rows.isEmpty)
                  Text(
                    'Nothing logged yet.',
                    style: TextStyle(color: scheme.onSurfaceVariant),
                  ),
                for (final (i, r) in rows.indexed) r.$2(i == rows.length - 1),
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
                          onPressed: () => showPlanIt(context, run, s.key),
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
    this.child,
    this.below,
  });

  /// Build 349: a render's picture under the line.
  final Widget? child;

  /// Build 351: under the picture (quick answers).
  final Widget? below;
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
                  if (child != null) ...[const SizedBox(height: 6), child!],
                  if (below != null) ...[const SizedBox(height: 6), below!],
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

// ---- Build 349: Plan it ----

/// Plan it: done when, must / nice to have, keep as is, which build
/// (suggested by priority) and Split it.
Future<void> showPlanIt(BuildContext context, TestRun run, String key) =>
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      useSafeArea: true,
      builder: (_) => PlanItSheet(run: run, ideaKey: key),
    );

/// Where priority puts it: Urgent first in the next build, then High,
/// Medium, and Low if there's room.
String planHint(TestRun run, String key) {
  final mine = run.levelOf(key);
  final ahead = [
    for (final k in run.batch)
      if (k != key && priorityRank(run.levelOf(k)) <= priorityRank(mine)) k,
  ].length;
  final who = switch (mine) {
    urgentLevel => '‼️ Urgent goes in first',
    1 => '🟠 High goes in after the Urgent ones',
    3 => '🟡 Medium goes in after the High ones',
    _ => '⚪ Low goes in if there\'s room',
  };
  return ahead == 0
      ? '$who · nothing ahead of it'
      : '$who · $ahead ahead of it';
}

class PlanItSheet extends StatefulWidget {
  const PlanItSheet({super.key, required this.run, required this.ideaKey});
  final TestRun run;
  final String ideaKey;

  @override
  State<PlanItSheet> createState() => _PlanItSheetState();
}

class _PlanItSheetState extends State<PlanItSheet> {
  final _done = TextEditingController();
  final _must = TextEditingController();
  final _nice = TextEditingController();
  final _keep = TextEditingController();
  final _parts = TextEditingController();
  late final List<Draft> _drafts;

  /// null = the next build (by priority); else a coming build.
  int? _build;
  bool _split = false;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    final b = widget.run.ideaByKey(widget.ideaKey)?.brief;
    if (b != null) {
      _done.text = b.doneWhen;
      _must.text = b.must;
      _nice.text = b.nice;
      _keep.text = b.keep;
    }
  }

  bool _draftsMade = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_draftsMade) return;
    _draftsMade = true;
    final k = 'idea.plan.${widget.ideaKey}';
    _drafts = [
      Draft.of(context, '$k.done', _done),
      Draft.of(context, '$k.must', _must),
      Draft.of(context, '$k.nice', _nice),
      Draft.of(context, '$k.keep', _keep),
      Draft.of(context, '$k.parts', _parts),
    ];
  }

  @override
  void dispose() {
    for (final d in _drafts) {
      d.dispose();
    }
    for (final c in [_done, _must, _nice, _keep, _parts]) {
      c.dispose();
    }
    super.dispose();
  }

  List<ComingBuild> _coming() {
    final store = StoreScope.read(context);
    final id = renderListOf(store, widget.run);
    if (id == null) return const [];
    return VibeSync.of(store).snapshotOf(id)?.note?.coming ??
        const <ComingBuild>[];
  }

  Future<void> _save() async {
    if (_saving) return;
    setState(() => _saving = true);
    final run = widget.run;
    final s = run.ideaByKey(widget.ideaKey);
    if (s == null) return;
    await run.saveBrief(
      s.key,
      s.brief.copyWith(
        doneWhen: _done.text.trim(),
        must: _must.text.trim(),
        nice: _nice.text.trim(),
        keep: _keep.text.trim(),
      ),
    );
    if (_done.text.trim().isNotEmpty) {
      await run.logIdea(s.key, 'planned', 'Done when: ${_done.text.trim()}');
    }
    final keys = [s.key];
    if (_split) {
      final parts = [
        for (final l in _parts.text.split('\n'))
          if (l.trim().isNotEmpty) l.trim(),
      ];
      final m = run.meta(s.key);
      for (final p in parts) {
        final k = await run.addIdea(
          p,
          brief: IdeaBrief(title: p, kind: s.brief.kind),
          note: 'Split from “${_ideaTitle(s)}”',
        );
        if (k == null) continue;
        await run.setMeta(k, m, log: false);
        keys.add(k);
      }
      if (parts.isNotEmpty) {
        await run.logIdea(
          s.key,
          'planned',
          'Split into ${parts.length} part${parts.length == 1 ? '' : 's'}: '
              '${parts.join(', ')}',
        );
      }
    }
    if (_build == null) {
      await run.addToBatch(keys);
    } else {
      for (final k in keys) {
        await run.planFor(k, _build);
      }
    }
    for (final d in _drafts) {
      d.sent();
    }
    if (mounted) Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final run = widget.run;
    final s = run.ideaByKey(widget.ideaKey);
    if (s == null) return const SizedBox(height: 80);
    final coming = _coming();
    Widget label(String t, [String? hint]) => Padding(
      padding: const EdgeInsets.fromLTRB(2, 14, 0, 6),
      child: Row(
        children: [
          Text(
            t,
            style: theme.textTheme.labelLarge?.copyWith(
              fontWeight: FontWeight.w800,
            ),
          ),
          if (hint != null) ...[
            const SizedBox(width: 6),
            Flexible(
              child: Text(
                hint,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(fontSize: 12, color: scheme.onSurfaceVariant),
              ),
            ),
          ],
        ],
      ),
    );
    Widget box(Key key, TextEditingController c, String hint, {int min = 1}) =>
        TextField(
          key: key,
          controller: c,
          minLines: min,
          maxLines: null,
          textCapitalization: TextCapitalization.sentences,
          decoration: InputDecoration(
            hintText: hint,
            isDense: true,
            border: const OutlineInputBorder(),
          ),
        );
    Widget chip(String t, bool on, VoidCallback tap, Key key) => ChoiceChip(
      key: key,
      label: Text(t),
      selected: on,
      showCheckmark: false,
      onSelected: (_) => setState(tap),
    );
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: SingleChildScrollView(
        key: const ValueKey('plan-it-sheet'),
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text('📋 Plan it', style: theme.textTheme.titleLarge),
            const SizedBox(height: 2),
            Text(
              _ideaTitle(s),
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(color: scheme.onSurfaceVariant),
            ),
            label('Done when', 'how you\'ll know it works'),
            box(
              const ValueKey('plan-done'),
              _done,
              'e.g. I can add an idea from any page in two taps',
            ),
            label('Must have', 'one per line'),
            box(const ValueKey('plan-must'), _must, 'The parts it needs'),
            label('Nice to have', 'if there\'s room'),
            box(const ValueKey('plan-nice'), _nice, 'Extras that can wait'),
            label('Keep as is', 'don\'t touch'),
            box(const ValueKey('plan-keep'), _keep, 'What must not change'),
            label('Which build'),
            Text(
              planHint(run, s.key),
              key: const ValueKey('plan-hint'),
              style: TextStyle(fontSize: 12.5, color: scheme.onSurfaceVariant),
            ),
            const SizedBox(height: 6),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                chip(
                  'Next build (by priority)',
                  _build == null,
                  () => _build = null,
                  const ValueKey('plan-build-next'),
                ),
                for (final c in coming.take(4))
                  chip(
                    'Build ${c.build}',
                    _build == c.build,
                    () => _build = c.build,
                    ValueKey('plan-build-${c.build}'),
                  ),
              ],
            ),
            const SizedBox(height: 8),
            Material(
              type: MaterialType.transparency,
              child: SwitchListTile(
                key: const ValueKey('plan-split'),
                contentPadding: EdgeInsets.zero,
                title: const Text('Split it?'),
                subtitle: const Text('Each part becomes its own idea'),
                value: _split,
                onChanged: (v) => setState(() => _split = v),
              ),
            ),
            if (_split)
              box(
                const ValueKey('plan-parts'),
                _parts,
                'One part per line',
                min: 2,
              ),
            const SizedBox(height: 16),
            FilledButton.icon(
              key: const ValueKey('plan-save'),
              onPressed: _saving ? null : _save,
              icon: const Text('📋'),
              label: Text(
                _build == null
                    ? 'Plan for the next build'
                    : 'Plan for build $_build',
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Build 351: what's wrong, in an orange box at the top of a Problem.
class _ProblemBox extends StatelessWidget {
  const _ProblemBox(this.b);
  final IdeaBrief b;

  @override
  Widget build(BuildContext context) {
    const ink = Color(0xFFFFB86C);
    final lines = [
      if (b.details.trim().isNotEmpty) b.details.trim(),
      if (b.now.trim().isNotEmpty) 'When: ${b.now.trim()}',
      if (b.avoid.trim().isNotEmpty) "Don't want: ${b.avoid.trim()}",
    ];
    return Container(
      key: const ValueKey('idea-problem-box'),
      margin: const EdgeInsets.only(top: 8),
      padding: const EdgeInsets.fromLTRB(12, 9, 12, 10),
      decoration: BoxDecoration(
        color: ink.withValues(alpha: 0.10),
        border: Border.all(color: ink.withValues(alpha: 0.45)),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            '🧩 The problem',
            style: TextStyle(fontWeight: FontWeight.w800),
          ),
          if (lines.isEmpty)
            const Text('Say what\'s wrong in Edit details.')
          else
            for (final l in lines)
              Padding(
                padding: const EdgeInsets.only(top: 3),
                child: Text(l, style: const TextStyle(fontSize: 13.5)),
              ),
        ],
      ),
    );
  }
}

/// Build 351: answer a render with options right in the log: tap one to
/// pick it, two or more to mix them, or None of these.
class _QuickAnswer extends StatefulWidget {
  const _QuickAnswer({
    super.key,
    required this.render,
    required this.onSend,
    required this.onMore,
  });
  final VibeRender render;
  final Future<void> Function(List<int> chosen, bool none) onSend;
  final VoidCallback onMore;

  @override
  State<_QuickAnswer> createState() => _QuickAnswerState();
}

class _QuickAnswerState extends State<_QuickAnswer> {
  final _on = <int>[];
  bool _busy = false;

  Future<void> _send(bool none) async {
    if (_busy) return;
    setState(() => _busy = true);
    await widget.onSend(none ? const [] : [..._on], none);
    if (mounted) setState(() => _busy = false);
  }

  @override
  Widget build(BuildContext context) {
    final r = widget.render;
    final n = _on.length;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Wrap(
          spacing: 6,
          runSpacing: 6,
          children: [
            for (final (i, o) in r.options.indexed)
              FilterChip(
                key: ValueKey('idea-quick-opt-$i'),
                label: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 200),
                  child: Text(
                    '${VibeRender.letter(i)} · $o',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                selected: _on.contains(i),
                showCheckmark: false,
                onSelected: (v) => setState(() {
                  v ? _on.add(i) : _on.remove(i);
                }),
              ),
          ],
        ),
        const SizedBox(height: 6),
        Wrap(
          spacing: 6,
          runSpacing: 6,
          children: [
            FilledButton(
              key: const ValueKey('idea-quick-send'),
              onPressed: n == 0 || _busy ? null : () => _send(false),
              child: Text(
                n == 0
                    ? 'Pick one, or several to mix'
                    : n == 1
                    ? 'Pick ${VibeRender.letter(_on.single)}'
                    : 'Mix ${[for (final i in _on) VibeRender.letter(i)].join(' + ')}',
              ),
            ),
            OutlinedButton(
              key: const ValueKey('idea-quick-none'),
              onPressed: _busy ? null : () => _send(true),
              child: const Text('None of these'),
            ),
            TextButton(
              key: const ValueKey('idea-quick-more'),
              onPressed: widget.onMore,
              child: const Text('👍 👎 ✎ more'),
            ),
          ],
        ),
      ],
    );
  }
}
