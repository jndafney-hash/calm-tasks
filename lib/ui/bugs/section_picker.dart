import 'package:material_ui/material_ui.dart';

import '../../core/bug_marks.dart';
import '../../core/models.dart';
import '../../core/page_theme.dart';
import '../../data/task_store.dart';
import '../../data/test_run.dart';
import '../../data/vibe_sync.dart';
import '../hub/tools_hub.dart' show allTools;
import '../projects/page_theme_ui.dart' show pageThemeOf;
import '../projects/panel_home.dart' show panelHome;
import '../store_scope.dart';
import 'markup_board.dart' show MarkupPalette;

/// Build 378: where in the app something is, picked like folders:
/// Projects › Clay › Clay Stash. It opens on the page you came from.

List<SectionNode> _leaves(List<String> names) => [
  for (final n in names) SectionNode(n),
];

/// The parts of a project's own page (Clay, Gaming, an app…).
List<SectionNode> _pageParts(TaskStore s, TaskList l) {
  if (VibeSync.of(s).links.containsValue(l.id)) {
    return _leaves(const ['Current', 'Ideas', 'Planned', 'Tests', 'History']);
  }
  if (panelHome(s, l.id) != l.id) return const [];
  return switch (pageThemeOf(s, l.id)?.motif) {
    PageMotif.clay || PageMotif.wheel => _leaves(const [
      'Board',
      'Clay piece',
      'Clay Stash',
      'Bake timer',
      'Clay buddy',
    ]),
    PageMotif.pixels => _leaves(const [
      'Now Playing',
      'Devices',
      'Device page',
      'Game shelf',
      'Game page',
      'Wishlist',
      'Release calendar',
      'Stores',
      'Hint chat',
    ]),
    PageMotif.printer => _leaves(const [
      'Print queue',
      'Print page',
      'Printer',
      'Filament Stash',
    ]),
    _ => const [],
  };
}

/// Every place in Calm Tasks, your own projects included.
List<SectionNode> calmSections(TaskStore s) {
  SectionNode project(TaskList l) => SectionNode(l.name, [
    ..._pageParts(s, l),
    for (final c in s.index.childLists(l.id))
      if (!c.archived) project(c),
  ]);
  return [
    SectionNode(
      'Home',
      _leaves(const [
        'Tasks',
        'Projects tab',
        'Appointments',
        'Habits row',
        'Tool pills',
        'Weather',
        'Bottom bar',
        '+ bubble',
      ]),
    ),
    SectionNode('Projects', [
      for (final l in s.index.childLists(null))
        if (!l.archived &&
            (l.isFolder || l.kind == ListKind.project))
          project(l),
    ]),
    for (final t in allTools)
      if (t.id != 'projects') SectionNode(t.label),
    SectionNode(
      'Bug report',
      _leaves(const ['Mark up', 'Touch point', 'Pen key', 'Section picker']),
    ),
    const SectionNode('Renders'),
    const SectionNode('Drafts'),
    const SectionNode('Trash can'),
    SectionNode(
      'Settings',
      _leaves(const ['Appearance', 'Backups', 'Bug reports', 'Vibe code']),
    ),
    SectionNode(
      'Widgets',
      _leaves(const [
        'Today widget',
        'Calendar widget',
        'Water widget',
        'Habits widget',
        'Food widget',
        'Plants widget',
        'Vibe widget',
      ]),
    ),
    const SectionNode('Everywhere'),
  ];
}

/// The places of the app [run] is about.
List<SectionNode> sectionsFor(TaskStore s, TestRun run) =>
    run.projectId == null
    ? calmSections(s)
    : _leaves([
        ...{for (final c in run.cases) run.sectionOfCase(c), 'Everywhere'},
      ]);

/// The page you had open, as a path; [listId] is the project it was in.
List<String> sectionHere(TaskStore s, String screen, int? listId) {
  final place = placeName(screen);
  final up = listId == null ? const <TaskList>[] : s.index.listPath(listId);
  if (up.isNotEmpty) {
    return [
      'Projects',
      for (final l in up)
        if (!l.isSection) l.name,
      if (place.isNotEmpty) place,
    ];
  }
  if (place.isEmpty) return const [];
  return pathTo(calmSections(s), place) ?? [place];
}

/// Picks a place; null if you closed it. [here] is the page you had open.
Future<List<String>?> pickSectionPath(
  BuildContext context, {
  required List<SectionNode> roots,
  required List<String> current,
  required List<String> here,
  MarkupPalette palette = MarkupPalette.bug,
}) => Navigator.of(context).push<List<String>>(
  MaterialPageRoute(
    fullscreenDialog: true,
    builder: (_) => SectionPickerPage(
      roots: roots,
      current: current,
      here: here,
      palette: palette,
    ),
  ),
);

class SectionPickerPage extends StatefulWidget {
  const SectionPickerPage({
    super.key,
    required this.roots,
    required this.current,
    required this.here,
    required this.palette,
  });
  final List<SectionNode> roots;
  final List<String> current;
  final List<String> here;
  final MarkupPalette palette;

  @override
  State<SectionPickerPage> createState() => _SectionPickerPageState();
}

class _SectionPickerPageState extends State<SectionPickerPage> {
  late var _path = widget.current;
  late final _open = <String>{
    for (var i = 1; i <= widget.current.length; i++)
      joinSection(widget.current.sublist(0, i)),
  };
  final _find = TextEditingController();

  @override
  void dispose() {
    _find.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final p = widget.palette;
    final q = _find.text.trim();
    TextStyle style(double size, [FontWeight w = FontWeight.w500, Color? c]) =>
        TextStyle(
          color: c ?? p.text,
          fontFamily: p.font,
          fontSize: size,
          fontWeight: w,
        );

    Widget row(
      List<String> path,
      String label, {
      double indent = 0,
      bool? open,
    }) {
      final id = joinSection(path);
      final on = id == joinSection(_path);
      return InkWell(
        key: ValueKey('section-$id'),
        borderRadius: BorderRadius.circular(10),
        onTap: () => setState(() {
          // Tap a folder: pick it and open it; again: close it.
          if (open != null && (!open || on)) {
            open ? _open.remove(id) : _open.add(id);
          }
          _path = path;
        }),
        child: Container(
          constraints: const BoxConstraints(minHeight: 46),
          padding: EdgeInsets.fromLTRB(12 + indent, 8, 10, 8),
          decoration: BoxDecoration(
            color: on ? p.hot : null,
            borderRadius: BorderRadius.circular(10),
          ),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  label,
                  style: style(
                    15,
                    on ? FontWeight.w700 : FontWeight.w500,
                    on ? p.onHot : p.text,
                  ),
                ),
              ),
              if (open != null)
                Icon(
                  open
                      ? Icons.expand_more_rounded
                      : Icons.chevron_right_rounded,
                  color: on ? p.onHot : p.sub,
                ),
            ],
          ),
        ),
      );
    }

    final rows = <Widget>[];
    if (q.isEmpty) {
      void walk(SectionNode n, List<String> above) {
        final path = [...above, n.name];
        final folder = n.children.isNotEmpty;
        final open = _open.contains(joinSection(path));
        rows.add(
          row(
            path,
            n.name,
            indent: above.length * 20.0,
            open: folder ? open : null,
          ),
        );
        if (folder && open) {
          for (final c in n.children) {
            walk(c, path);
          }
        }
      }

      for (final r in widget.roots) {
        walk(r, const []);
      }
    } else {
      final found = findSections(widget.roots, q).take(40).toList();
      for (final f in found) {
        rows.add(row(f, joinSection(f)));
      }
      if (!found.any((f) => f.last.toLowerCase() == q.toLowerCase())) {
        rows.add(row([q], 'Use “$q”'));
      }
    }

    return Scaffold(
      key: const ValueKey('section-page'),
      backgroundColor: p.bg,
      appBar: AppBar(
        backgroundColor: p.bg,
        foregroundColor: p.text,
        surfaceTintColor: Colors.transparent,
        title: Text('Section', style: style(22, FontWeight.w800)),
      ),
      body: SafeArea(
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 10),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  SectionLine(path: _path, palette: p),
                  const SizedBox(height: 10),
                  TextField(
                    key: const ValueKey('section-find'),
                    controller: _find,
                    style: style(15),
                    onChanged: (_) => setState(() {}),
                    decoration: InputDecoration(
                      hintText: 'Find a section, or type your own',
                      hintStyle: TextStyle(color: p.sub),
                      prefixIcon: Icon(Icons.search_rounded, color: p.sub),
                      filled: true,
                      fillColor: p.panel,
                      enabledBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(p.radius),
                        borderSide: BorderSide(color: p.outline ?? p.sub),
                      ),
                      focusedBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(p.radius),
                        borderSide: BorderSide(color: p.hot, width: 1.5),
                      ),
                    ),
                  ),
                ],
              ),
            ),
            Expanded(
              child: ListView(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                children: rows,
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 10, 16, 12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (widget.here.isNotEmpty)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 10),
                      child: Text(
                        'You had ${joinSection(widget.here)} open.',
                        style: style(13.5, FontWeight.w500, p.sub),
                      ),
                    ),
                  Row(
                    children: [
                      if (widget.here.isNotEmpty) ...[
                        Expanded(
                          child: OutlinedButton(
                            key: const ValueKey('section-here'),
                            style: OutlinedButton.styleFrom(
                              foregroundColor: p.text,
                              minimumSize: const Size.fromHeight(50),
                              side: BorderSide(color: p.outline ?? p.sub),
                            ),
                            onPressed: () =>
                                Navigator.pop(context, widget.here),
                            child: const Text('Use current page'),
                          ),
                        ),
                        const SizedBox(width: 10),
                      ],
                      Expanded(
                        child: FilledButton(
                          key: const ValueKey('section-choose'),
                          style: FilledButton.styleFrom(
                            backgroundColor: p.hot,
                            foregroundColor: p.onHot,
                            minimumSize: const Size.fromHeight(50),
                          ),
                          onPressed: () => Navigator.pop(context, _path),
                          child: const Text('Choose'),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// A path in a box: Projects › Clay › **Clay Stash**.
class SectionLine extends StatelessWidget {
  const SectionLine({
    super.key,
    required this.path,
    required this.palette,
    this.onTap,
  });
  final List<String> path;
  final MarkupPalette palette;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final p = palette;
    final base = TextStyle(color: p.text, fontFamily: p.font, fontSize: 15);
    return Material(
      color: p.panel,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(p.radius),
        side: BorderSide(color: p.outline ?? p.sub),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Container(
          constraints: const BoxConstraints(minHeight: 52),
          alignment: Alignment.centerLeft,
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          child: Text.rich(
            TextSpan(
              style: base,
              children: [
                if (path.isEmpty)
                  TextSpan(
                    text: 'Pick a section',
                    style: TextStyle(color: p.sub),
                  ),
                for (final (i, x) in path.indexed) ...[
                  if (i > 0)
                    TextSpan(
                      text: sectionArrow,
                      style: TextStyle(color: p.hot),
                    ),
                  TextSpan(
                    text: x,
                    style: i == path.length - 1
                        ? const TextStyle(fontWeight: FontWeight.w800)
                        : null,
                  ),
                ],
              ],
            ),
            key: const ValueKey('section-line'),
          ),
        ),
      ),
    );
  }
}
