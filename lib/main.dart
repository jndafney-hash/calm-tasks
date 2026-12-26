import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pdfrx/pdfrx.dart';

import 'app.dart';
import 'ui/projects/clay_ui.dart' show renameClayProjects;
import 'data/sqlite_task_repository.dart';
import 'data/task_store.dart';
import 'platform/app_updater.dart';
import 'platform/backups.dart';
import 'platform/file_vault.dart';
import 'platform/home_widget_bridge.dart';
import 'ui/habits/habit_style.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  // Release builds keep nothing in the phone's shared log.
  if (kReleaseMode) debugPrint = (String? message, {int? wrapWidth}) {};
  // PDFs in notes.
  unawaited(pdfrxFlutterInitialize());
  final widgets = HomeWidgetBridge();
  final repo = await SqliteTaskRepository.open();
  // Just restored a backup from another phone: point its file paths here.
  final from = repo.restoredFrom;
  if (from != null) {
    await repo.rewritePaths(from, (await FileVault().filesRoot()).path);
  }
  final store = TaskStore(repo, onChanged: widgets.refresh)
    ..onFilesRemoved = FileVault().deleteAll;
  await store.load(seed: repo.isNew);
  await renameClayProjects(store);
  // The Habits widget draws the same icons (from the app's icon font).
  await repo.saveSettings({
    'habit_icon_codes': jsonEncode([for (final i in habitIcons) i.codePoint]),
  });
  if (repo.isNew) await widgets.refreshNow();
  final updater = AppUpdater();
  runApp(CalmTasksApp(store: store, widgets: widgets, updater: updater));
  updater.check();
  Backups.instance = Backups(repo, store);
  unawaited(Backups.instance!.autoBackup());
  FileVault().tidyNoteFiles(store.noteFiles);
  FileVault().tidyAttachments(store.attachmentFiles);
}
