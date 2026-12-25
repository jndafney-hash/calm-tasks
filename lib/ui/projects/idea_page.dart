import 'dart:math';

import 'package:material_ui/material_ui.dart';

import '../settings/test_run_link.dart';

import '../../data/project_extras.dart';
import '../store_scope.dart';
import '../voice.dart';

/// One project idea, with questions that help it grow: why, what it
/// solves, what done looks like, what it takes, a first step… plus how
/// excited you are, how big it is, and where it stands. A Spark button
/// gives a random "what if" when you're stuck. Saves as you go.
class ProjectIdeaPage extends StatefulWidget {
  const ProjectIdeaPage({super.key, required this.listId, this.entryId});
  final int listId;

  /// Null: a new idea (kept once it has a name).
  final String? entryId;

  static Route<void> route(int listId, [String? entryId]) => MaterialPageRoute(
    builder: (_) => ProjectIdeaPage(listId: listId, entryId: entryId),
  );

  @override
  State<ProjectIdeaPage> createState() => _ProjectIdeaPageState();
}

class _ProjectIdeaPageState extends State<ProjectIdeaPage> {
  late final ProjectExtras _x = ProjectExtras(
    StoreScope.read(context),
    widget.listId,
  );
  late ProjectEntry _e =
      _x.entries('ideas').where((e) => e.id == widget.entryId).firstOrNull ??
      ProjectEntry(id: _x.newEntryId(), text: '');
  late final _title = TextEditingController(text: _e.text);
  late final _more = TextEditingController(text: _e.detail);
  late final Map<String, TextEditingController> _answers = {
    for (final (k, _, _) in ideaQuestions)
      k: TextEditingController(text: _e.answers[k] ?? ''),
  };
  String? _spark;
  final _rand = Random();

  ProjectEntry get _current => _e.copyWith(
    text: _title.text.trim(),
    detail: _more.text.trim(),
    answers: {for (final e in _answers.entries) e.key: e.value.text.trim()},
  );

  Future<void> _save() async {
    final e = _current;
    if (e.text.isEmpty) return;
    _e = e;
    await _x.saveEntry('ideas', e);
  }

  @override
  void dispose() {
    _save();
    _title.dispose();
    _more.dispose();
    for (final c in _answers.values) {
      c.dispose();
    }
    super.dispose();
  }

  void _set(ProjectEntry e) {
    setState(() => _e = e.copyWith(text: _title.text, detail: _more.text));
    _save();
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    const amber = Color(0xFFE0A526);
    final answered = _answers.values.where((c) => c.text.trim().isNotEmpty);
    return Scaffold(
      appBar: AppBar(
        title: const Text('Idea'),
        actions: [
          Padding(
            padding: const EdgeInsets.only(right: 12),
            child: FilledButton(
              key: const ValueKey('idea-page-done'),
              onPressed: () => Navigator.of(context).pop(),
              child: const Text('Done'),
            ),
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 40),
        children: [
          TextField(
            key: const ValueKey('idea-page-title'),
            controller: _title,
            minLines: 1,
            maxLines: null,
            textCapitalization: TextCapitalization.sentences,
            style: Theme.of(context).textTheme.headlineSmall,
            decoration: InputDecoration(
              suffixIcon: micSuffix(context, _title),
              hintText: 'The idea, in a few words',
              border: InputBorder.none,
            ),
            onChanged: (_) => setState(() {}),
          ),
          TextField(
            controller: _more,
            minLines: 1,
            maxLines: null,
            textCapitalization: TextCapitalization.sentences,
            decoration: InputDecoration(
              suffixIcon: micSuffix(context, _more),
              hintText: 'Anything else about it',
              border: InputBorder.none,
            ),
          ),
          const SizedBox(height: 8),
          // How exciting, how big, where it stands.
          Row(
            children: [
              Text(
                'Excitement',
                style: TextStyle(color: scheme.onSurfaceVariant),
              ),
              const SizedBox(width: 8),
              for (var i = 1; i <= 5; i++)
                GestureDetector(
                  key: ValueKey('idea-star-$i'),
                  onTap: () => _set(_e.copyWith(stars: _e.stars == i ? 0 : i)),
                  child: AnimatedScale(
                    scale: i <= _e.stars ? 1.15 : 1,
                    duration: const Duration(milliseconds: 200),
                    curve: Curves.easeOutBack,
                    child: Icon(
                      i <= _e.stars
                          ? Icons.star_rounded
                          : Icons.star_outline_rounded,
                      color: amber,
                      size: 28,
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 10),
          Wrap(
            spacing: 8,
            runSpacing: 6,
            children: [
              for (final (k, label) in [
                ('quick', 'Quick win'),
                ('weekend', 'A weekend'),
                ('big', 'Big project'),
              ])
                ChoiceChip(
                  key: ValueKey('idea-effort-$k'),
                  shape: const StadiumBorder(),
                  label: Text(label),
                  selected: _e.effort == k,
                  onSelected: (on) => _set(_e.copyWith(effort: on ? k : '')),
                ),
            ],
          ),
          const SizedBox(height: 6),
          Wrap(
            spacing: 8,
            runSpacing: 6,
            children: [
              for (final (k, label) in ideaStages)
                ChoiceChip(
                  key: ValueKey('idea-stage-$k'),
                  shape: const StadiumBorder(),
                  label: Text(label),
                  selected: _e.stage == k,
                  onSelected: (on) => _set(_e.copyWith(stage: on ? k : '')),
                ),
            ],
          ),
          const SizedBox(height: 18),
          // Spark: a random nudge.
          Card(
            elevation: 0,
            color: amber.withValues(alpha: 0.14),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(18),
            ),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(14, 10, 8, 10),
              child: Row(
                children: [
                  const Icon(Icons.auto_awesome_rounded, color: amber),
                  const SizedBox(width: 10),
                  Expanded(
                    child: AnimatedSwitcher(
                      duration: const Duration(milliseconds: 300),
                      child: Text(
                        _spark ?? 'Stuck? Tap Spark for a "what if".',
                        key: ValueKey(_spark),
                        style: TextStyle(
                          fontWeight: _spark == null
                              ? FontWeight.normal
                              : FontWeight.w600,
                        ),
                      ),
                    ),
                  ),
                  TextButton(
                    key: const ValueKey('idea-spark'),
                    onPressed: () => setState(() {
                      String next;
                      do {
                        next = ideaSparks[_rand.nextInt(ideaSparks.length)];
                      } while (next == _spark && ideaSparks.length > 1);
                      _spark = next;
                    }),
                    child: const Text('Spark'),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 12),
          Text(
            'Think it through · ${answered.length} of ${ideaQuestions.length}',
            style: Theme.of(context).textTheme.labelLarge
                ?.copyWith(color: scheme.onSurfaceVariant),
          ),
          const SizedBox(height: 6),
          for (final (k, q, hint) in ideaQuestions)
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: TextField(
                key: ValueKey('idea-q-$k'),
                controller: _answers[k],
                minLines: 1,
                maxLines: null,
                textCapitalization: TextCapitalization.sentences,
                onChanged: (_) => setState(() {}),
                decoration: InputDecoration(
                  labelText: q,
                  hintText: hint.isEmpty ? null : hint,
                  border: const OutlineInputBorder(
                    borderRadius: BorderRadius.all(Radius.circular(14)),
                  ),
                ),
              ),
            ),
          TestRunLink(page: 'Projects · Idea'),
        ],
      ),
    );
  }
}

const ideaStages = [
  ('maybe', 'Maybe'),
  ('love', 'Love it'),
  ('doing', 'Doing it'),
  ('dropped', 'Let go'),
];
