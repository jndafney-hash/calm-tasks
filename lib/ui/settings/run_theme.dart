import 'dart:io';

import 'package:material_ui/material_ui.dart';

import '../../data/task_store.dart';
import '../../data/test_run.dart';
import '../projects/project_logo.dart';
import '../store_scope.dart';
import '../theme.dart';

/// The color a project's pages take: picked from its icon (cached in
/// pref `logo.seed.<id>` as `<logo path>|<argb>`), else the list color.
Color? projectSeed(TaskStore store, int listId) {
  final path = logoPathOf(store, listId);
  final cached = (store.pref('logo.seed.$listId') ?? '').split('|');
  if (path != null && cached.length == 2 && cached[0] == path) {
    final v = int.tryParse(cached[1]);
    if (v != null) return Color(v);
  }
  final l = store.index.list(listId);
  return l == null ? null : Color(l.color);
}

final _working = <int>{};

/// Reads the icon's main color once (in the background) and caches it.
Future<void> learnProjectSeed(TaskStore store, int listId) async {
  final path = logoPathOf(store, listId);
  if (path == null || _working.contains(listId)) return;
  final cached = (store.pref('logo.seed.$listId') ?? '').split('|');
  if (cached.length == 2 && cached[0] == path) return;
  final f = File(path);
  if (!f.existsSync()) return;
  _working.add(listId);
  try {
    final scheme = await ColorScheme.fromImageProvider(
      provider: FileImage(f),
      dynamicSchemeVariant: DynamicSchemeVariant.fidelity,
    );
    await store.setQuietPref(
      'logo.seed.$listId',
      '$path|${scheme.primary.toARGB32()}',
    );
  } catch (_) {
    // Not a readable picture: the list color will do.
  } finally {
    _working.remove(listId);
  }
}

/// Colors everything under it after [run]'s project icon, so each
/// project's Test Run looks different at a glance. Calm Tasks keeps the
/// app's own theme.
class RunTheme extends StatefulWidget {
  const RunTheme({super.key, required this.run, required this.child});
  final TestRun run;
  final Widget child;

  @override
  State<RunTheme> createState() => _RunThemeState();
}

class _RunThemeState extends State<RunTheme> {
  int? _learning;

  @override
  Widget build(BuildContext context) {
    final id = widget.run.projectId;
    if (id == null) return widget.child;
    final store = StoreScope.of(context);
    if (_learning != id) {
      _learning = id;
      learnProjectSeed(store, id).then((_) {
        if (mounted) setState(() {});
      });
    }
    final seed = projectSeed(store, id);
    if (seed == null) return widget.child;
    final base = Theme.of(context);
    return AnimatedTheme(
      duration: const Duration(milliseconds: 350),
      data: buildTheme(base.brightness, seed: seed),
      child: widget.child,
    );
  }
}
