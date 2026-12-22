import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/models.dart';
import '../../core/task_logic.dart';

/// Puts [text] on the clipboard and says so.
Future<void> copyText(BuildContext context, String text, {String? what}) async {
  final messenger = ScaffoldMessenger.maybeOf(context);
  await Clipboard.setData(ClipboardData(text: text));
  messenger
    ?..hideCurrentSnackBar()
    ..showSnackBar(
      SnackBar(
        duration: const Duration(seconds: 2),
        content: Text(what == null ? 'Copied' : 'Copied $what'),
      ),
    );
}

/// A task as plain text: its name, its notes, then its subtasks as a
/// checklist ("[x]" done, "[ ]" not), nested by two spaces.
String taskAsText(TaskIndex index, TaskItem task) {
  final b = StringBuffer(task.title.trim());
  if (task.note.trim().isNotEmpty) b.write('\n\n${task.note.trim()}');
  final subs = StringBuffer();
  void walk(int id, int depth) {
    for (final c in index.childrenOf(id)) {
      subs.write(
        '\n${'  ' * depth}${c.isDone ? '[x]' : '[ ]'} ${c.title.trim()}',
      );
      walk(c.id, depth + 1);
    }
  }

  walk(task.id, 0);
  if (subs.isNotEmpty) b.write('\n$subs');
  return b.toString();
}
