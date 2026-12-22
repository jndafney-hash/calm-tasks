import 'dart:async';
import 'dart:convert';

import 'package:material_ui/material_ui.dart';
import 'package:pdfrx/pdfrx.dart';

import 'app.dart';
import 'data/sqlite_task_repository.dart';
import 'data/task_store.dart';
import 'platform/app_updater.dart';
import 'platform/file_vault.dart';
import 'platform/home_widget_bridge.dart';
import 'ui/habits/habit_style.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  // PDFs in notes.
  unawaited(pdfrxFlutterInitialize());
  final widgets = HomeWidgetBridge();
  final repo = await SqliteTaskRepository.open();
  final store = TaskStore(repo, onChanged: widgets.refresh)
    ..onFilesRemoved = FileVault().deleteAll;
  await store.load(seed: repo.isNew);
  // The Habits widget draws the same icons (from the app's icon font).
  await repo.saveSettings({
    'habit_icon_codes': jsonEncode([for (final i in habitIcons) i.codePoint]),
  });
  if (repo.isNew) await widgets.refresh();
  final updater = AppUpdater();
  runApp(CalmTasksApp(store: store, widgets: widgets, updater: updater));
  updater.check();
  FileVault().tidyNoteFiles(store.noteFiles);
}
