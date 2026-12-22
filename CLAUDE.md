# Calm Tasks

A calm, good-looking to-do app (Any.do is the starting point) whose point is
what other apps lack: **nested lists (categories → sub-categories), subtasks
to any depth, and notes on every task**, plus a **home screen widget**.
Flutter, Android first; iOS / desktop / web later from the same code.

## Commands

```bash
flutter pub get
flutter analyze     # must be clean before committing
flutter test        # no device needed; SQLite tests use sqflite_common_ffi
flutter build apk --release   # CI does this (no Android SDK in cloud sessions)
```

Material is imported from `package:material_ui/material_ui.dart` (this
Flutter version split it out of the SDK).

## Layout

```
lib/
  core/        pure Dart, unit-tested: models, dates, task_logic (buckets,
               ordering, list/subtask trees, search), palette
  data/        TaskRepository (+ MemoryTaskRepository for tests),
               SqliteTaskRepository, TaskStore (ChangeNotifier, all data
               in memory, writes through)
  platform/    home_widget_bridge.dart (channel `calm_tasks/widget`),
               app_updater.dart (channel `calm_tasks/update`),
               file_vault.dart (`calm_tasks/files`: copy in, open, delete),
               notifications.dart (`calm_tasks/notifications`: permission)
  ui/          theme.dart (Calm colours), screens, widgets/;
               calendar/ (Day / Week / Month, maths in core/calendar.dart;
               shows every dated task, subtasks too; week starts per locale);
               projects/ (Tasks in sections / Notes / Files tabs)
android/app/src/main/kotlin/.../
  MainActivity.kt          channels; launch actions quick_add[:day],
                           open_task:<id>, calendar:<day>
  Widgets.kt               refreshAll = both widgets + reminders + midnight
  TodayWidgetProvider.kt   widget: header, + button, list, tap = toggle
  TodayWidgetService.kt    list rows
  CalendarWidgetProvider.kt  Day/Week/Month widget, per-widget mode+day in
                           prefs (back to today each new day); month grid
                           ids generated with widget_calendar.xml
                           (CalendarIds.kt: regenerate both together)
  CalendarWidgetService.kt day/week list rows
  Reminders.kt / ReminderReceiver.kt  alarms + notification (Done, Snooze)
  SystemReceiver.kt        boot / update / clock change / midnight
  WidgetDb.kt              reads/ticks tasks straight from calm_tasks.db
  Dates.kt                 day maths on java.util.Calendar (no java.time)
```

## Rules

- `core/` has no Flutter imports. Logic goes there, with tests.
- **The widget reads the app's SQLite file directly** (`WidgetDb.kt`). Any
  change to the `tasks` / `lists` columns, the date format (`yyyy-MM-dd`
  local) or the "finish a task finishes its subtasks" rule must be made in
  both Dart and Kotlin. Schema changes bump `_schemaVersion` with a
  migration; never drop user data.
- **Lists have a kind** (`ListKind`, stored as its index: only append):
  list, folder, project, section. Sections are sub-lists of a project, so
  filtering, moving and deleting work unchanged; `listTree()` hides them
  (pickers pass `sections: true`). Notes and attachments belong to a list
  (tables `notes`, `attachments`, schema v2). Attachments are copied into
  `filesDir/attachments/<listId>/` and opened through the FileProvider;
  deleting the record deletes the copy (`TaskStore.onFilesRemoved`).
- **Reminders** (`tasks.reminder` = minutes before, null = none; untimed
  tasks count from 9:00, `defaultReminderMinutes`, same in `Dates.kt`). The
  database is the truth: every change calls `Widgets.refreshAll`, which
  cancels and re-sets the next 60 alarms. A new due time gets an on-time
  reminder; clearing the date clears it.
- The app reloads from the database on resume (the widget may have ticked
  tasks off). After every saved change `TaskStore` calls `onChanged`, which
  refreshes the widget.
- Subtasks live in their parent's list; moving a task moves its subtasks.
  Deleting a task deletes its subtasks (Undo restores them with the same ids).
  Deleting a list deletes its sub-lists and their tasks (asks first).
- Look: calm blues. Colours live in `ui/theme.dart` (`Calm`), list colours in
  `core/palette.dart`, fonts Inter (body) + Manrope (headings), bundled.
  Light and dark. Touch targets ≥ 44 px. No emoji in the UI.
- Signing: CI reads the `ANDROID_SIGNING` secret (`password:base64 PKCS12`,
  alias `calmtasks`). Never commit a keystore. Without the secret, builds use
  a throwaway key and can't update an existing install.
- CI (`.github/workflows/build.yml`) analyzes, tests, builds the APK with
  `--dart-define=APP_BUILD=<run number>` and puts it plus `version.json`
  (`build`, `commit`, `apk`) on the `latest` release (main only).
- In-app updates (`platform/app_updater.dart`, `core/update_info.dart`):
  checks `version.json` at start / resume (≤ every 4 h) and from
  Settings; downloads the APK to `cache/updates/` and MainActivity
  (channel `calm_tasks/update`) opens the installer through a
  FileProvider. **The repo must stay public** (no login on downloads).
  Local builds (APP_BUILD 0) never offer updates.

## Roadmap

Bottom bar: Today, Calendar, (+), Lists, Search (Search pushes a page).
The + adds on the calendar's chosen day while Calendar is open.

1. ✅ Projects (folders, sections, notes, files). ✅ Reminders.
   ✅ Calendar widget.
1. ✅ Calendar (day / week / month). ✅ In-app updates.
1. ✅ Lists with sub-lists, tasks with nested subtasks + notes, Today view
   (Overdue / Today / Tomorrow / Upcoming / Someday), search, widget.
2. Repeating tasks, tags. Projects later: files on single tasks, drag
   between sections, archive.
3. Drag to reorder, quick-add that understands "pay rent every 1st",
   rich-text notes / checklists in notes, attachments.
4. Settings (theme, first day of week), backup/export.
5. Sync and other platforms.
