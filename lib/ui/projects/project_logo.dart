import 'dart:io';

import 'package:material_ui/material_ui.dart';

import '../../data/task_store.dart';
import '../../platform/file_vault.dart';

/// A project's own picture (e.g. the app's icon), pref `logo.<listId>`:
/// a file under the app's `logos` folder, chosen from the phone.
String? logoPathOf(TaskStore store, int listId) {
  final p = store.pref('logo.$listId');
  return p == null || p.isEmpty ? null : p;
}

/// Lets the user pick a picture and makes it the project's logo.
Future<void> pickProjectLogo(
  TaskStore store,
  int listId, {
  FileVault? vault,
}) async {
  final path = await (vault ?? FileVault()).pickLogo();
  if (path == null) return;
  final old = logoPathOf(store, listId);
  await store.setPref('logo.$listId', path);
  if (old != null && old != path) {
    try {
      await File(old).delete();
    } catch (_) {}
  }
}

Future<void> removeProjectLogo(TaskStore store, int listId) async {
  final old = logoPathOf(store, listId);
  await store.setPref('logo.$listId', '');
  if (old != null) {
    try {
      await File(old).delete();
    } catch (_) {}
  }
}

/// The logo, rounded, or [fallback] when there is none (or it's gone).
class ProjectLogo extends StatelessWidget {
  const ProjectLogo({
    super.key,
    required this.path,
    required this.size,
    required this.fallback,
  });

  final String? path;
  final double size;
  final Widget fallback;

  @override
  Widget build(BuildContext context) {
    final p = path;
    if (p == null) return fallback;
    return ClipRRect(
      borderRadius: BorderRadius.circular(size * 0.28),
      child: Image.file(
        File(p),
        width: size,
        height: size,
        fit: BoxFit.cover,
        cacheWidth: (size * 3).round(),
        errorBuilder: (_, _, _) => fallback,
      ),
    );
  }
}
