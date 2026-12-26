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
               ordering, list/subtask trees, search), palette,
               habits.dart (Habit, HabitLog, HabitIndex: dueOn, streaks),
               task_fields.dart (phone/email/website/address/custom)
  data/        TaskRepository (+ MemoryTaskRepository for tests),
               SqliteTaskRepository, TaskStore (ChangeNotifier, all data
               in memory, writes through)
  platform/    home_widget_bridge.dart (channel `calm_tasks/widget`),
               app_updater.dart (channel `calm_tasks/update`),
               file_vault.dart (`calm_tasks/files`: copy in, open, delete),
               notifications.dart (`calm_tasks/notifications`: permission),
               links.dart (`calm_tasks/links`: dial, text, mail, web, map)
  ui/          theme.dart (Calm colors), screens, widgets/;
               calendar/ (Day / Week / Month, maths in core/calendar.dart;
               shows every dated task, subtasks too; week starts per locale);
               projects/ (Tasks in sections / Notes / Files tabs);
               habits/ (list, editor, detail, HabitStrip + ProgressRing);
               calendar/week_grid.dart (time grid + habit dots)
android/app/src/main/kotlin/.../
  MainActivity.kt          channels; launch actions quick_add[:day],
                           open_task:<id>, calendar:<day>, habits
  Widgets.kt               refreshAll = both widgets + reminders + midnight
  TodayWidgetProvider.kt   widget: header, + button, list, tap = toggle
  TodayWidgetService.kt    list rows
  CalendarWidgetProvider.kt  Day/Week/Month widget, per-widget mode+day in
                           prefs (back to today each new day); month grid
                           ids generated with widget_calendar.xml
                           (CalendarIds.kt: regenerate both together)
  CalendarWidgetService.kt day/week list rows
  Reminders.kt / ReminderReceiver.kt  alarms + notification (Done, Snooze);
                           habit reminders too (Done, +1 for amounts)
  Habits.kt                HabitDb + HabitRow.dueOn (mirrors Dart dueOn)
  SystemReceiver.kt        boot / update / clock change / midnight
  WidgetDb.kt              reads/ticks tasks straight from calm_tasks.db
  Dates.kt                 day maths on java.util.Calendar (no java.time)
```

## Rules

### Security and battery (user's request: "no hackers", battery considerate)

- Everything stays on the phone. Network calls: the update check,
  weather (when on), food search, and package status from UPS / FedEx / Ship24 (only with the user's own keys). Updates: `version.json` must point into this repo's release
  (`releaseBase`) and carry `sha256` (CI writes it); the download must
  match it before the installer opens. Android also refuses an APK
  signed with another key.
- Intents that open the app with an action (widgets, notifications) are
  made with `LaunchKey.open(context)`: a random per-install key; actions
  without it are ignored (MainActivity is exported for the launcher).
  Never add an exported component without a reason; `SystemReceiver`
  only accepts system broadcasts, midnight uses `MidnightReceiver`.
- Paths from the database are untrusted (restored backups): delete only
  inside the files folder (`FileVault.isInside`); share only
  `attachments/` and `note_pdfs/` through the FileProvider.
- Restores: path checks, size limits, one `db`, and
  `SqliteTaskRepository.looksValid` before staging.
- Locked notes hold `SecureWindow` (FLAG_SECURE: no screenshots, blank in
  Recents). Release builds drop `debugPrint`.
- Battery: widget redraws are coalesced (`HomeWidgetBridge.refresh`,
  1.2 s, flushed when the app hides); widgets' own wakeups every 6 h
  only (midnight alarm + changes do the rest); hidden tabs get
  `TickerMode(false)`; no endless animations (water sways 3 times after
  a change; focus ring breathes only while running); timers tick only
  while a screen shows them.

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
- **Habits** (tables `habits`, `habit_logs(habit_id, day, value)`, schema
  v3). Kind (yes/no, amount) and repeat (daily, weekdays bitmask bit0 = Mon,
  N per week, N per month) are stored as indexes: only append. A day is
  done when value ≥ goal. `dueOn` decides what Today / calendar show (a
  Monday-only habit isn't on Tuesday; N-per-week ones drop off once met)
  and is repeated in `Habits.kt` for reminders: change both. A habit
  reminder fires on the next due, not-done day (≤ 7 days ahead), id
  900 000 000 + habit id.
- **Habit categories and logs** (schema v4): `habit_categories` (seeded
  Hygiene, Fitness, Nutrition, Education, Mind; user-editable) decide what a
  new habit logs: done/not, an amount, or `measures` (JSON fields: number,
  distance, duration, text; `core/habit_log.dart`). A habit copies them and
  can change its own; `category_id` null = blank slate. `habit_entries`
  (amount, `data` JSON, note) is a journal; `habit_logs.value` stays the
  per-day truth (Kotlin, streaks): an amount entry adds its amount, a fields
  entry sets 1, deleting the last fields entry of a day sets 0. Pace/speed
  come from a distance + duration pair. `habits.step` = what one tap adds,
  `glass` = show as the Today water card (`WaterGlass`: slow sway always,
  rise with overshoot + droplets + bubbles on add; no sway under tests, so
  pumpAndSettle settles; `AnimationBehavior.preserve` because battery saver
  sets reduce-motion and hid it on the user's phone). Water card: − button
  (Undo), tap the count or ✎ = `showWaterDay` sheet (−/+, each glass with
  time + delete, Clear all; `TaskStore.restoreEntry` for Undo) and the home screen Water widget
  (`WaterWidgetProvider.kt`, first glass habit; +1 / undo write entries too).
- Icons: `habitIcons` index is stored, **append only**; `habitIconGroups`
  must cover all (tested). Colors: `colorFamilies` grid + custom HSL in the
  shared `ui/widgets/color_picker.dart`, used everywhere a color is picked.
- **Task details** (`task_fields`, schema v3): several per task, optional
  label. Tap opens via `Links` (phone opens the dialer, never calls);
  search matches them. Deleted with the task, back with Undo.
- The app reloads from the database on resume (the widget may have ticked
  tasks off). After every saved change `TaskStore` calls `onChanged`, which
  refreshes the widget.
- Subtasks live in their parent's list; moving a task moves its subtasks.
  Deleting a task deletes its subtasks (Undo restores them with the same ids).
  Deleting a list deletes its sub-lists and their tasks (asks first).
- Look: calm blues by default. Fonts Inter (body) + Manrope (headings),
  bundled. Touch targets ≥ 44 px. No emoji in the UI. List colors in
  `core/palette.dart`.
- **Themes** (`core/theme_palette.dart`, pure Dart, tested): `Palette` holds
  every color; `ThemePreset` (hue + saturation) rotates the Ocean palette
  (Ocean = the original colors, unchanged). Custom = `ThemePreset.fromColor`.
  `buildTheme(brightness, preset:, black:)` in `ui/theme.dart`; use
  `scheme.*`, `doneColor(context)`, `overdueColor(context)`, not `Calm.*`
  colors, in widgets. Settings → Appearance (`ui/settings/appearance_screen.dart`).
- **Settings table** (schema v5, `settings(key, value)`): `AppSettings`
  keys theme, theme_color, theme_mode, theme_black, widget_theme,
  widget_color, widget_mode, widget_opacity, `tag_color.<tag>`, plus
  `widget_style` (written by Dart, read by Kotlin) and `habit_icon_codes`.
- **Widget colors:** Dart computes them (`AppSettings.widgetStyleJson`:
  mode, alpha, light + dark color sets) into `widget_style`; Kotlin only
  reads it (`WidgetStyle.load`, falls back to colors.xml). Backgrounds are
  white `widget_shape_*` ImageViews tinted with `setColorFilter` +
  `setImageAlpha` (works on API 24); checks, + buttons and rings are
  bitmaps from `WidgetArt` (cached). Every widget uses `WidgetStyle`.
- **Widgets:** Today, Calendar (month days carry a habit ring: share of
  due habits done), Water (4×2, big glass; a tap plays a 14-frame fill
  burst via `partiallyUpdateAppWidget`), Habits (4×2, 8 cells with their
  own PendingIntents: tap = step / tick; habits with fields open the log
  sheet through `MainActivity` action `LOG_HABIT` → `log_habit:<id>`).
  Habit icons draw from Flutter's `MaterialIcons-Regular.otf` asset with
  `habit_icon_codes`; first letter if that fails.
- **Tags** (`core/tags.dart`): never stored, always read from text
  (`#word`, needs a letter, lower-cased): task title + note, habit names,
  log notes, project notes. `TaskStore.tags` / `tagged(tag)` /
  `tagColor`. UI: `TagTextController` (colors tags while typing),
  `TagSuggestions` (chips under a field), `TagText`, `TagChip` →
  `TagScreen`. Search: empty shows tags, `#x` searches tags.
- **Subtasks** (`ui/task/subtask_list.dart`): `SubtaskList` on the task
  page and, compact, inside task rows (tap "↳ 2/5" to open, `openSubtasks`):
  tap = open, ⋯ Edit text = rename in place, hold = drag (`TaskStore.reorderSubtasks`), ⋯ =
  date / reminder / priority / make a task (`makeTopLevel`) / delete, › =
  the subtask's own full page. `changeDue` is the shared date logic.
- **Update 4 in notes** (Quill embeds, data in `NoteAttachment`):
  `ink` = path of a strokes JSON (`core/ink.dart` `InkPage`: 1000-unit-wide
  page, pressure per point, paper style; `ui/ink/drawing_screen.dart`
  pen / pencil / highlighter / stroke eraser, undo, "Only the pen draws"
  (turns on when a stylus first touches; pref `ink_pen_only`), two fingers
  scroll; drawings always sit on light paper so ink colors hold in dark
  mode; `inkEdits` ticks on save so previews redraw). `audio` = JSON
  {path, ms} (`ui/notes/voice.dart`: record m4a, `VoicePlayer` with
  just_audio, one plays at a time). `pdf` = JSON {path, name, pages}
  (`ui/notes/pdf_note.dart`: pdfrx viewer, "Write on page N" renders the
  page as the drawing background; handwriting per page in
  `<pdf>.p<N>.ink.json`, drawn over the page; `pdfrxFlutterInitialize` in
  main). Locked notes (schema v7 `notes.locked`): `platform/note_lock.dart`
  (local_auth, the phone's own lock; open 5 min or until the app is
  hidden); cards, project / tag lists and search show only the title;
  `displayTitle` is "Locked note" when untitled.
- Subtasks: tap opens the subtask's page; renaming is "Edit text", first in
  the ⋯ menu (tap-to-rename was too easy to set off, user's request).
- **Today modes** (pref `today_mode`): Tasks = days (Overdue … Upcoming)
  then **Anytime** (was "Someday": user found it bleak) grouped under each
  project / list (`groupByHome`). Projects = one card per top-level list or
  project + Inbox (`TaskIndex.summaries`: progress ring, next up with a
  tick, overdue / due this week, notes, + to add), on `projectShade` (a
  deeper version of the theme). User picked both.
- **Bubbly feel** (`ui/widgets/bouncy.dart`, user loves the design and
  asked for light, bubbly interactions): `Bouncy` squishes on press and
  springs back with a wobble (task rows, note cards, project cards, filter
  chips, habit buttons, the + button; lets go when a finger starts
  scrolling); `PopIn` for tasks made < 2 s ago; `CheckCircle` pops and
  sends out a dot burst (`BurstPainter`) when ticked. All small, with
  `AnimationBehavior.preserve`.
- **Swipes** need a drag past half the row (`swipeThreshold`, task_tile.dart); a flick alone does nothing; buzz at the point. Swipe-to-tick was removed at the user's request (too easy to trigger): tasks swipe only to delete (left); tick with the circle.
- **American English** in everything shown (color, canceled, kilometers…).
- **Copy** (`ui/widgets/copy_text.dart`): hold a task row = Copy name /
  Copy with notes and subtasks (`taskAsText`: "[x]"/"[ ]" checklist,
  nested by two spaces), subtask ⋯ and note long-press menus have Copy text.
- **Reorder lists**: ⇅ on the Lists screen → `ReorderListsScreen` (one
  level at a time, tap a list with lists inside to go in;
  `TaskStore.reorderLists`).
- Update 4 setup: `MainActivity` is a `FlutterFragmentActivity` and the
  launch themes are AppCompat (local_auth needs both); RECORD_AUDIO and
  USE_BIOMETRIC in the manifest. Note files live in `files/note_photos`,
  `note_ink`, `note_audio`, `note_pdfs`; `FileVault.tidyNoteFiles` keeps
  what `TaskStore.noteFiles` lists (`NoteContent.attachments`).
- **Notes** (schema v6): `notes` rows with `list_id` 0 are Notes-tab notes
  (`folder_id`, null = no folder); > 0 belong to a project (both show in
  Notes and search). `content` = Quill delta JSON, `body` = its plain text
  (search, tags, previews; keep both in step), `color` tints the card.
  `note_folders` nest (`parent_id`); deleting a folder moves its notes up,
  never deletes them. Pure helpers in `core/notes.dart` (`NoteContent`:
  text, lines + list styles, checklist counts, photo paths; `FolderTree`).
  UI in `ui/notes/`: `NotesScreen` (folder chips, subfolder rows, pinned,
  grid / list = `pref('notes_view')`), `NoteEditorScreen` (flutter_quill,
  own toolbar, photos via `FileVault.pickNotePhotos` into
  `files/note_photos/`, unused ones removed at start by
  `tidyNotePhotos`). Quill themes itself from Flutter's built-in material
  library, so the editor sits in an `fm.Theme` made from the app's colors.
  `MaterialApp` registers `FlutterQuillLocalizations`.
- **Habit stats** (`HabitIndex.strength` / `bestStreak` / `weekdayRates` /
  `weeklyCounts`, tested): shown by `ui/habits/habit_stats.dart` on the
  habit page (strength ring, year heatmap, 12 weeks, best days).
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

Bottom bar: Today, Calendar, (+), Notes, Habits (tab indexes 0–3; the
`habits` launch action opens tab 3). Lists and projects open from the list
button at the top of Today. Search is a magnifier button on every main
screen. The + adds on the calendar's chosen day while Calendar is open, a
note on Notes (in the open folder), a habit on Habits. Agreed plan:

- Update 1 ✅: Today (habits due today as round buttons, progress ring,
  tasks), habits, calendar shows tasks + habits, task details.
- Update 2 ✅: habit categories (own ones, None, Education), fields +
  notes on every log, several logs a day, fitness progress (charts, bests),
  water glass card + Water widget, many colors and icons.
- Update 2.5 ✅: themes in Settings (blue stays the default; other color
  themes, light / dark / system, widget colors and see-through level read
  by the Kotlin widgets), #hashtag tags everywhere (typed inline, become tags), habit
  stats page (year heatmap, strength, best weekdays), habits home screen
  widget, habit rings in the calendar widget.
- Update 3 ✅ (user's must-haves): subtasks fully editable like tasks (open
  one: rename, notes, date/time, reminder, details, its own subtasks);
  the Notes section must not take anything away from tasks (task notes,
  meeting-style tasks with time + details stay). Then Notes (Samsung Notes-like): colored folders + subfolders,
  pinned, grid/list, rich text (flutter_quill), checklists, photos, search.
  Bar becomes Today, Calendar, (+), Notes, Habits; Lists move to a button
  at the top of Today.
- Update 4 ✅: handwriting/drawing (in-house), voice notes (record,
  just_audio), locked notes (local_auth), PDFs (pdfrx). Also: copy text,
  reorder lists, two-line habit names on Today.
- Update 5 ✅ (user picked all four):
  - **Repeating tasks** (`core/repeat.dart`, `tasks.repeat` text like
    `w1:1,4`, schema 8). Ticking one (`TaskStore._roll`) keeps a done copy
    as the record and moves the task to its next date (after today),
    subtasks unticked; "Done · back …" snackbar with Undo (`rolls`).
    Ticked on the widget: rolled at the next load (app open / resume).
  - **Smart add** (`core/smart_add.dart`): dates, times, repeats typed in
    quick add are highlighted (`TagTextController.highlights`), shown
    under the field, ✕ keeps the words as typed. US dates (m/d).
  - **Backup** (`data/backup.dart` format, `platform/backups.dart`,
    `Backups.kt`): one gzip file `.calmtasks` (db snapshot via VACUUM
    INTO + every user file folder). Save via Android's Save screen;
    weekly automatic backup into a chosen folder when the app opens (keeps
    4); restore stages the db (`<db>.restore`), swaps it in at next start,
    rewrites file paths if the files folder differs, restarts the app.
    Optional password (`data/backup_crypto.dart`, package `cryptography`):
    file wrapped as `CALMTASKS-LOCKED` = PBKDF2-SHA256 (310k) + AES-256-GCM
    in 1 MiB chunks (AAD = chunk no. + last flag). The derived key (not
    the password) is kept in pref `backup_key` so weekly backups lock
    themselves. Restore asks for the password.
  - **Bubbly cards** (`ui/widgets/bubble_card.dart`, user loves the water /
    hygiene card look): `BubbleCard` (tint wash, shine, colored shadow) is
    the card everywhere (tasks, habits, notes, calendar, projects, lists);
    `BubbleIcon` for round icons. Use them for new cards.
  - Habits widget: circles tick, any other tap opens Habits.
  - **Tools bar** (`ui/tools/tools_bar.dart`, on Today where Focus was):
    sideways pills: Focus timer, Shopping, Packages, Food journal. A
    running focus timer still shows its card above.
  - **Shopping list** (`core/shopping.dart`, `data/shopping_list.dart`,
    prefs `shopping` + `shopping_known`): Walmart has no cart API; items
    linked to a product (pasted walmart.com/ip/… link, remembered by name)
    go to the cart via `affil.walmart.com/cart/addToCart?items=id|qty`.
  - **Packages** (`core/parcels.dart`, `platform/parcel_tracker.dart`,
    pref `parcels`): carrier guessed from the number; live status
    straight from UPS (OAuth client credentials at onlinetools.ups.com,
    `GET /api/track/v1/details/<n>`, prefs `ups_id`/`ups_secret`) and
    FedEx (apis.fedex.com OAuth + `POST /track/v1/trackingnumbers`, prefs
    `fedex_id`/`fedex_secret`), both free developer keys the user makes;
    Ship24 (pref `ship24_key`) only on a paid plan (its free tier has no
    API, user found). Others: status set by hand (`setStage`). Checked on open/resume at most every
    3 h, never in the background; delivered ones tidied after 14 days.
  - **Food journal** (schema 10: `foods`, `food_log`, `recipe_items`;
    `core/nutrition.dart`, `data/nutrition_store.dart`, `ui/food/`):
    28 nutrients (US daily values as default goals); log entries copy the
    food's name and nutrients so later edits don't change past days.
    Search = USDA FoodData Central (pref `usda_key`, else DEMO_KEY) +
    Open Food Facts (no key, User-Agent `CalmTasks/1.0 (Android)`);
    barcodes from OFF. Recipes: one serving = sum of ingredients / makes.
    Pinned nutrients (pref `nutri_card`, ≤ 4) show on the Today card and
    the **Food widget** (`FoodWidgetProvider.kt`, reads food_log, any tap
    opens the journal via `ACTION_OPEN_FOOD` → action `food`).
  - Barcode scanning: `mobile_scanner` (unbundled ML Kit from Play
    services, `android/gradle.properties`), CAMERA only while scanning
    (`ui/widgets/scanner.dart`).
  - **Project extras** (schema 9): `lists.archived` (archived lists and
    their sections leave Today, calendar, widgets, reminders; Lists ›
    Archived); `attachments.task_id` (files/photos on tasks, also in the
    project's Files; deleted task's files come back on Undo, tidied at
    start); hold-and-drag tasks onto a section in a project
    (`DropToSection`; hold still = the task menu).
  - **Focus timer** (`core/focus.dart`, `ui/focus/`, `Focus.kt`,
    `focus_sessions` table): one shared `FocusController.of(store)`,
    run saved in pref `focus_run`, times from wall-clock end times
    (caught up on resume); screens tick it (`FocusTicker`). Ongoing
    countdown notification + "done" alarm. Totals on task, project, Today.

- Hygiene card (`ui/habits/routine_card.dart`): categories listed in pref
  `today_cards` get their own Today card (their habits leave the habit
  row). Setup sheet picks steps from `hygieneItems` (habits in the
  Hygiene category; unpicked = archived). Bubbles pop + burst on done,
  orb fills with foam, bubbles float up at "Squeaky clean"; tap a done
  step to undo. Animations run only on change.
- Weather (`core/weather.dart`, `platform/weather_service.dart`,
  `ui/weather/`, `WeatherLocation.kt`): Open-Meteo, off until turned on
  in Settings. Location: phone's approximate location if allowed
  (one-shot, ACCESS_COARSE_LOCATION, no tracking), else a typed city
  (geocoding search). Coordinates rounded to ~1 km. Fetched on open /
  resume at most hourly, cached in pref `weather_cache` (stale kept on
  failure). Today: `WeatherBackdrop` sky behind the header (plays ~22 s over a 96 px open sky band (build 153),
  then holds still; replays on pill tap), pill + forecast sheet.
  Calendar: icon per day (month, week), line in the day header.

Left: sync and other platforms (needs an online service: decide with
the user).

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

## Test run (Settings › Test run): the user's case log

- **Ideas:** anything tagged `#testrun` (tasks, unlocked notes) or typed on
  the screen. The user ticks a batch and sends it to Claude through
  Android's share sheet (`Links.share`, copies if it can't open), then marks
  it sent. Prefs: `testrun_ideas`, `testrun_sent`, `testrun_results`.
- **Testing:** `assets/testrun/cases.json` (`id`, `build`, `area`, `title`,
  `do`, `expect`) plus the user's own cases (pref `testrun_my_cases`,
  "Write a test case", editable, steps included in the report); ✓ / ✗
  plus notes per case; "Send report to Claude". Typed text is kept as a
  draft (prefs `testrun_draft_*`) when leaving; Enter adds an idea.
- **Every build that adds or changes a feature must add its cases** to
  cases.json (ids `b<build>-...`, plain American English, one action and
  one expected result each). When building from #testrun ideas the user
  sent, add a case for each one. Drop cases for removed features.
- **Water quick amounts** (pref `water_quick`, `lib/core/water.dart`;
  default 16.9 / 32 / 64, up to 4, `none` = off): extra add buttons on
  the Today water card and the Water widget, only when the water habit's
  unit isn't glasses. The widget's pencil opens the app's editor
  (`MainActivity.ACTION_WATER_AMOUNTS` → action `water_amounts`).
- **Appointments** (Today's third switch tab, `today_mode` =
  `appointments`, `lib/ui/appointments/appointments.dart`): ordinary
  tasks in an "Appointments" list (pref `appt_list`, made on first add,
  teal 0xFF2A9D8F) so reminders, calendar, widgets and backups just work;
  the place is an Address task field. The tab is teal (`appointmentShade`):
  New appointment sheet (what, date, time / all day, where, notes,
  reminder default 1 h), upcoming by day, Past collapsed. In person (Address
  field) or Remote: meeting link saved as a Website field labeled
  "Meeting link" (`meetingOf`), card shows "Join Zoom" / Meet / Teams.
- **Areas → Projects** (user's design, build 51): Today's Projects tab
  shows areas (top-level `ListKind.folder` lists: name, color, order via
  sortOrder, ⋯ edit / move / delete — deleting keeps its projects, moved to
  No area) with their projects as cards; "+ Area", "+" per area,
  suggestions on first use. A project page is a stack of **blocks** the
  user adds and orders (`core/blocks.dart`, pref `blocks.<projectId>`):
  task lists and shopping lists (each a project section; shopping has
  "Add N to Shopping list"), Notes, Files. Old projects get loose tasks +
  each section + notes + files. Move a project between areas from its ⋯.
- **Several reminders per task** (schema v11): `reminder` = the earliest
  one, `more_reminders` TEXT = the rest ("60,0"); `TaskItem.reminders`,
  `withReminders`, `pickReminders` (tick sheet). Reminders.kt schedules
  one alarm per reminder (pref keys "taskId:index"; index 0 keeps the old
  intent URI, snooze = index 99); WidgetDb only selects `more_reminders`
  if the column exists.
- **Project logos** (`ui/projects/project_logo.dart`): ⋯ › Add a logo picks
  a picture into `<files>/logos/` (backed up), pref `logo.<listId>`; shown
  inside the progress ring on the project page and Today card.
- **Shopping options** (`core/shop_options.dart`, pref `shop_options`):
  per product name, options (brand, size, H-E-B/Walmart price + aisle,
  Walmart id) typed in by the user (no store API gives aisles; H-E-B has
  no price API). `ShopItem.optionId`; last pick remembered. List: Compare /
  At H-E-B / At Walmart (pref `shop_store`, store modes sort by aisle),
  totals per store. Picking an option with a Walmart id links the item.
- **Plants** (`core/plants.dart`, `data/plants.dart`, `ui/plants/`): pref
  `plants` (name, guide key, photo under `<files>/plant_photos/`, water
  every N days, waterings). Built-in guide `assets/plants/guide.json` (63
  plants, editable schedule). Tools pill "Plants / N thirsty".
  `PlantWidgetProvider.kt`: thirstiest plant, round photo + water ring,
  leans/fades when thirsty; Watered writes pref `plants_watered`
  (id → times, folded in by `mergeWidgetWaterings`) and plays a 16-frame
  one-off animation. `TaskStore.refreshWidgets()` redraws after pref edits.
- **Project icons**: ⋯ › Change icon or picture: `projectIcons` (const
  list, pref `icon.<id>`) or own picture (logo). ⋯ › Add files.
- **Focus dial** (`_DialPainter` in focus_screen.dart): clock face with
  minute ticks, a wedge for the time left (winds up with easeOutBack per
  phase/round), a second-hand dot that moves only while running. Stats as
  BubbleCards.
- **Hobbies** = what the code calls areas (user renamed them; only the
  visible words changed). "New hobby" / "New task" use `BigAddButton`
  (same look as New appointment).
- Appointments are kept out of the Tasks view (`home(..., without:)`,
  `leftToday(without:)`, no filter chip); the calendar shows everything.
- Today views have fixed colors (`todayModeColor`: tasks blue, projects
  green, appointments coral) used by the tab and `BigAddButton`
  (`ui/widgets/big_add_button.dart`).
- Tags also live in plants (name/place/notes), shopping item names,
  package labels, appointment title/notes: `TaskStore.toolThings`
  (read from prefs), `TagHits.tools`; #testrun there (and in habit
  names / log notes) becomes an idea.
- **Test Run ideas → cases.** Each idea has an `IdeaBrief` (pref
  `testrun_briefs`: details, steps one per line, files in
  `<files>/testrun_files`, shared with the report via ACTION_SEND_MULTIPLE).
  The report ends with "(ref <key>)". When making cases from ideas, add
  them to cases.json with `"steps": [...]` (the checklist) and
  `"idea": "<ref>"`: the idea then moves to "Now test cases". Ticked
  steps are `CaseResult.ticked` (json `s`). Own cases with 2+ lines of
  steps also show as a checklist.
- **Date/time picking** (`ui/widgets/when_picker.dart`, `WhenPicker`): day
  pills (Today, Tomorrow, Next week = next Monday, Next month, optional
  Anytime), a "Type a date" field (`parseTypedDate` in smart_add.dart), an
  inline `CalendarDatePicker`, time pills Morning/Afternoon/Night (prefs
  `time_morning|afternoon|night`, minutes; Settings › Time shortcuts),
  Other time, No time. Used by the appointment sheet and `pickDue`.
  The appointment sheet's day is set once (didChangeDependencies used to
  reset it on every redraw: the "date doesn't take effect" bug).
- Today views: the whole page is shaded with the view's color
  (`modeShade`); appointmentColor is coral to match. Tasks leaves out
  appointments and everything in projects/hobbies/goals (`home(without:)`
  set). Undated = **Backlog** (Bucket.someday label).
- **Goals** are folders like hobbies with pref `goal.<id>` = '1'
  (`isGoal`); Projects view: New hobby | New goal, GOALS then HOBBIES;
  ⋯ › Make it a goal / hobby.
- The view color is a layer between WeatherBackdrop and the list: a
  gradient clear at the top (weather shows) that fills in as you scroll
  (`_scrolled`, 0→1 over 240 px, from ScrollUpdateNotification; no
  animation loop).
- Today's tool pills (`ToolsBar`) include Test Run; long-press + drag
  reorders them (`ReorderableListView`, ids in pref `tools_order`; new
  pills go last).
- Appointment Where: as you type (4+ letters, 0.5 s pause) suggestions
  come from Photon (photon.komoot.io, OpenStreetMap; free, no key; only the
  typed text is sent). Google Places needs a paid key: not used.
  `core/places.dart` parses them and builds Google Maps links (search,
  directions); `platform/place_search.dart` (`placeSearch`, tests swap it).
  Card: only the address text is a link, and it opens Google Maps
  directions (no separate Directions link: user asked).
- The big + (`ui/widgets/add_menu.dart`): tap = `addForView` (Today follows
  `today_mode`: task / Project·Hobby·Goal bubbles / appointment; Calendar:
  Task or Appointment on the picked day; Notes: note; Habits: habit).
  Hold = `showAddAnything` bubbles. Under the view switch, "All tasks /
  projects / appointments" (`ui/home/all_screens.dart`, `allRoute(mode)`).
- WhenPicker: no "Type a date" field anymore (user: the calendar is
  enough). With `onRepeat` it shows Repeat pills (Doesn't repeat, Every
  day, Weekdays, Every <weekday>, Monthly on the Nth, Every year,
  Custom… via `pickRepeat`); the appointment sheet uses it and the card
  shows the rule.
- Test Run › Sent (box icon in the app bar, `SentScreen`): sending a
  report stamps the tested (✓/✗) results (`markReportSent`, Undo =
  `unsend`); they leave Testing (`TestRun.active`) and show in Sent by
  report time, with "Test again" (`testAgain`). Sent ideas go there too
  (no "Mark sent?" dialog any more; Undo in the snackbar). Reports only
  ever contain `active` cases, so nothing is sent twice. Start over keeps
  Sent.
- Projects view +: layered radial menu (`showProjectRadial` in
  add_menu.dart): tap + → "Add project" bubble; hold it → Hobby and Goal
  fan out. Projects are green (natural look): mode 0xFF4E8F5B, `hobbyColor` leaf,
  `goalColor` forest; new ones pick from `greenShades` (palette.dart).
  The view has two sections, Hobbies then Goals (`_KindHeading` with count
  and + link).
- Saved places (`core/saved_places.dart`, pref `saved_places`;
  `ui/places/saved_places.dart`): Home and Work always (rename/address,
  no delete) + your own, each with an icon key (`placeIcons`) and color.
  Settings › Saved places edits them; the appointment sheet shows them
  as pills under Where ("Set Home" opens the editor first).
- Test Run trash (now part of the one Trash can; was `TrashScreen`): Finished (any ✓/✗,
  sent or not; Restore = `testAgain`), Deleted (pref `testrun_trash`,
  cases and ideas; Restore / Delete forever), Sent ideas. Testing shows
  only `toTest`; a ✓ leaves at once, a ✗ stays until the page closes.
  Queue numbers (pref `testrun_queue`) + sort menu (pref `testrun_sort`:
  queue / A–Z / source) via `TestRun.ordered`; `test_run_bits.dart` has
  `QueueChip`, `SortButton`, `SourceLink` (`sourceRoute` opens an idea's
  task, appointment, note, habit…).
- New tasks open the full task page (`newTask` in task_detail_screen.dart,
  `TaskDetailScreen(isNew: true)`): name focused, smart-add hint with ✕
  under it, parsed on leaving; empty (no name, note, subtasks) = dropped.
  Used by the + / Add anything / New task / Calendar day / list adds; the
  quick-add sheet is left only for the home widget's add link.
- One Trash can (`ui/trash/trash_screen.dart`, `TrashCanScreen`; model
  `core/trash.dart`): Deleted = pref `trash_bin` (TaskStore `putInTrash`,
  `restoreTrash` with new ids, `purgeTrash`; 30 days then gone, files
  kept meanwhile via noteFiles/attachmentFiles) + Test Run's deleted
  cases/ideas; Finished = done tasks, archived lists/habits, bought
  shopping, tested cases (computed). deleteTask/deleteList/deleteNote/
  deleteHabit trash by default (`trash: false` for empty-new discards);
  plants/shopping/packages remove() trash too (`restoreFromTrash`).
  `TrashButton(section:)` in each section's top bar opens it filtered.
- Tags section (`ui/tags/tags_section.dart`, `TagsSection`): pills of
  this entry's tags then the most used, up to 2 lines, then a ⋯ +n pill
  → sheet with search / "New tag". Tapping adds/removes "#tag" in the
  given controller (`addTag`/`removeTag` in core/tags.dart; `others` =
  other fields of the entry, `fixed` = tags in a note body, which open the
  tag page). On task, appointment, note, habit, plant, shopping, package
  forms and the list/project editor (projects: pref `tags.list.<id>`,
  `TaskStore.listTags`, in `TagHits.lists`).
- `pickList` (where it goes): 3 swipe pages (PageView + pills): Lists
  (Inbox + plain lists, not the Appointments list) / Projects (Hobbies,
  Projects, Goals; nested folded, ⌄ opens) / Appointment ("Make it an
  appointment" → `ListChoice(appointment: true)`; callers use
  `ensureAppointmentList`, task page gives it tomorrow 9:00 if no day).
  `pickerPageOf` picks the start page; the task page is tinted by it
  (tasks blue / projects green / appointment coral) with a kicker pill.
- Fill-type widgets draw by amount, not height (`core/fill_level.dart`:
  `trapezoidHeightFor` for the glass, `circleHeightFor` for the orb);
  new ones should too. Scroll slosh: `ScrollSlosh` (MaterialApp builder)
  sums vertical scroll; a widget makes `Slosh(this, setState)` and
  `listen(ScrollSlosh.of(context))`, then paints `tilt`/`phase`/`energy`.
  The spring's ticker stops when it settles (battery).
- Keep your place (`ui/widgets/keep_place.dart`): `KeepPlace` in the
  MaterialApp builder saves each page's main vertical list offset
  (`place.<id>`, `setQuietPref`, no redraw) on scroll end and restores it
  once when the list first appears. id = nearest `PlaceId` (project.<id>,
  list.<id>, task.<id>…; `Place` widget for Today's views) else the
  nearest "...Screen" type name. Unsent text: `Draft(store, id,
  controller)` (pref `draft.<id>`) on new-entry forms; restored drafts are
  selected; call `sent()` on submit, `dispose()` before the controller.
- Test Run link on every page: `TestRunLink(page:)` / `.sliver()` at the
  bottom of each screen's main list → sheet (Suggestion / Bug report) →
  `TestRun.addIdea(page:, bug:)` (idea json `p`, `b`; Suggestion.from =
  page, `.bug`; report lines "[Bug · Page] …"). New screens get one too.
- Habit logs read "30 min", "1h 20m", "25:30" (`parseDuration`) and
  "3.1 mi" (`parseLooseNumber`); unreadable boxes show errorText. The habit
  editor's Save is always enabled and says what's missing (`_missing`).
- Every address entry uses `AddressInput` (ui/places/saved_places.dart):
  search suggestions + saved-place pills. Appointment sheet, Details ›
  Address dialog, and the appointment page's Where card (`_WhereCard`,
  first address field). New address boxes must use it too.
- Test Run cases (assets/testrun/cases.json, top-level `rev`): each has
  `added` (date), `priority` 1 red … 4 white (default 3), `why` ("What
  this checks"), `steps`, `expect`, `build` (hidden until that build is
  installed). Bump `rev` and rewrite the list as changes ship: Refresh
  (top bar) fetches it from main on GitHub (`testrun_cases_latest`), old
  ids drop off. Replace stale cases rather than piling them up.
- Ideas and Testing share `TestRunFilterBar` (search, Section, Priority,
  Tag) and `MetaRow` on cards; your priority/section/tags live in pref
  `testrun_meta` (key → p/s/t). Works files a case at once (shrinks away,
  Undo); Problem opens the note, File it sends it on.
- Related entries: pref `related` = list of [refA, refB] (`task:<id>`,
  `list:<id>`), both ways (`core/related.dart`, `TaskStore.relatedOf` /
  `link` / `unlink`). `RelatedCard(ref:)` at the bottom of the task page
  (not subtasks) and project page: linked entries + two "Add …" buttons
  for the other kinds (`newTask(relatedTo:, appointment:)`,
  `newProject(relatedTo:)`). Join button: `JoinMeetingButton`, on the
  Today card and at the top of Details.

## Test Run: play, colors, order (build 98)

- Importance = color: 1 red, 2 orange, 3 yellow, 4 green (bugs; bug
  reports start green). Inside a color, your drag order (pref
  `testrun_rank`, `TestRun.byColor`/`setOrder`) numbers cards #1, #2…
  (`RankBadge`, drag by the number). Default sort is Priority.
- ▶ on a case (`playCase`) sets pref `testrun_playing` and goes to Today
  (`ui/app_nav.dart`: `appNavigator`, `appMessenger`, `goToToday`);
  `TestRunPlayer` floats over every page (MaterialApp builder Stack). All
  steps ticked → Pass (works → Trash can › Finished, Undo) / Fail
  (problem → Test Run opens on that case, note open). × stops, ↗ opens it.
- Today pill: "Test Run · N ideas · M to test".
- Trash can: When pills (Today / 7 / 30 days / Older) + "Pick a day"
  calendar (only days with something), newest/oldest arrow.
- Ideas mirror cases: `ideaTitle` (IdeaBrief `title`, key 't', else
  the first line cut short), steps, MetaRow, color number + drag, a Send
  button per card (sent → green icon, tap to unsend); chips Not sent /
  Sent / All (pref `testrun_idea_show`). No quick "jot" bar.
- Ideas ↔ cases: `casesOf`/`ideasOf` (the case an idea became, plus pref
  `testrun_links` idea key → case ids, `linkIdea`). `LinkedItems` shows
  "Related" pills on both cards and in the idea editor.
- The quick sheet (`TestRunLink`) has title, steps, notes, color, section
  and tags (drafts `testrun.quick*`).
- Send = `suggestionReport`: a build request per idea (title, color ·
  section · tags, "In my words" and "Details (exactly as I wrote them)"
  quoted with `>`, steps, files) asking for a linked case ("idea": ref,
  build). Make cases with `"idea"` set so they link. Case cards show
  "Build N". The quick sheet takes screenshots/files too.
- Ideas and Testing: `KindPill` All / Features / Bugs (pref
  `testrun_kind`; bug = bug report or green). Testing has no status chips:
  it shows waiting cases; search offers "show them" for answered ones
  (`CaseFilter.all`, chip "With answered ones" ×).

## Habit goals (build 107)

- `core/goals.dart`: `HabitGoal` (name, unit, start → target, due,
  categoryIds = whole categories, habitIds = single habits, check-ins).
  `progress` follows check-ins (either direction); `weekSummary` gives
  "Nutrition 5/7 days" per category plus single habits.
- `data/goals.dart`: `GoalStore` (pref `habit_goals`). Once (pref
  `goals_moved`), old Projects goals (pref `goal.<id>`) become goals of
  the same name and the folder stays as a hobby with its projects.
- UI `ui/habits/goals_ui.dart`: Goals section at the top of Habits,
  `GoalCard`, `GoalScreen` (Check in), `GoalEditor`. Projects shows
  hobbies only; `newArea(goal: true)` opens the goal editor.
- One queue (Sort › "Your queue" = `TestRunSort.priority`): `inQueue`
  (your drag order, never-moved ones after by color) numbers ideas and
  cases 1…n, no repeats; `moveInQueue` keeps others' places when dragging
  a filtered part. `RankBadge` is a small grey number with a grip. Send
  all goes in queue order.
- SnackBars: every one with an action has `persist: false` and 10 s;
  the theme adds a close ×. Keep that for new ones.

## Test Run Home (build 111)

- Tabs: Home (0), Ideas (1), Testing (2). `ui/settings/test_run_home.dart`.
- Cart = pref `testrun_batch` (idea keys / case ids; `batch`, `setInBatch`,
  `addToBatch`, `batchItems`). Answering a case adds it. `BatchButtons`
  under every card: "Add to build N" / "Send now".
- Next build = `TestRun.nextBuildAfter(appBuild)` (+2: branch run, then main).
- Checkout `checkout()` → `batchReport` (core): New features, Bug fixes,
  Problems to fix, Look at again, Worked; marks sent, empties, Undo.
- Home also: Queued ideas (folded, queue order) and Changelog (cases by
  build, ✓/✗/○, Try again = every Problem).
- Case cards show a "Build N" pill; Sort › Build number (`TestRunSort.build`) groups by build, newest first.
- Build bar (`BuildTracker`, `core/build_progress.dart`, `platform/build_watch.dart`): GitHub's public runs list every 30 s while Home is open and a build runs; ETA from recent run times; ready → Update. Hidden in dev builds.
- New idea sets priority, section (+ New section: pref `testrun_sections`, `allSections`), tags, place in queue (`QueueStepper`, `moveToPlace`) and Add to build; drafts `newidea_meta/place/build`. Cards: "#N in queue" pill (`MetaRow.queue`); case ⋯ › `showDetailsSheet`.
- Next build number (build 119): `nextBuildNumber(run)` = max(you + 2,
  `nextBuildFromRuns` (a running or passed-but-unshipped check takes the
  next main number, so +3), last sent batch (pref `testrun_sent_for`) + 2).
  Checkout and Send now call `noteSentFor`. Runs come from
  `refreshNextBuild` (≤ every 2 min) and `BuildTracker` → `buildsFromRuns`.
- Priorities: 1 red Urgent … 3 yellow Medium, 5 white Low, 4 green Bug
  (`priorityOrder`, `priorityRank`). No send buttons on Ideas/Testing.

## Goal milestones and Journal (build 119)

- `Milestone(value, name)` on `HabitGoal.milestones` (json `ms`);
  `passed(before, after)` says which a progress update crossed.
  "Check in" is now "Update progress" (card Update button too);
  `celebrate()` pops a one-shot 🎉 dialog. `MilestoneBar` on card + screen.
- Calendar lists a day as Tasks / Appointments / Projects
  (`ui/calendar/journal_ui.dart` `dayKinds`, `sectionedTaskSlivers`).
  Summary button → `DaySummaryScreen` (headline, stats, cards, mood, note),
  saved by `JournalStore` (pref `journal`, date → `DayEntry`, core in
  `core/journal.dart`). Calendar saves the last week's days on open
  (`catchUpJournal`); `JournalScreen` lists them (book icon on Calendar).
- Sending (build 119, user's request): `suggestionReport` / `batchReport`
  hold only the user's words, details, steps, file names and refs, under
  "Calm Tasks build N (I'm on M)": no labels, no instructions. Keep it so.
- The mini checklist (`TestRunPlayer`) drags anywhere on screen; offset
  saved in pref `testrun_mini_pos` ("dx,dy").
- Build 121: the Ideas tab is "Suggestions" with New feature / Bug report
  buttons (`IdeaEditor.route(key, bug)`). The editor: the idea is a
  numbered list of lines (`_lines`, joined by newlines into the text),
  Details is "Notes", no Steps field; Add to build and Send now are a
  matching pair at the top (keys idea-in-build / idea-add-send).
- Build 123: project pictures go through `LogoCropScreen`
  (`ui/projects/logo_crop.dart`: InteractiveViewer under a rounded-square
  frame, `logoRounding` 0.28 = the slot's corners; Use draws the framed
  part to a 512 × 512 PNG, kept via `FileVault.storeBytes('logos')`).
  The Icon sheet has Paste and "Crop this picture". Paste reads the
  clipboard's image through `calm_tasks/files` `pasteImage`
  (MainActivity `pastedImage()`, copies to cache). Suggestions have Paste
  next to Screenshot / File (`pasteTestRunFile`).
- App icon (build 125): adaptive, `mipmap-*/ic_launcher_background.png`
  (blue gradient, bubbles, sparkles) + `ic_launcher_foreground.png` (white
  bubble, check, three dots in the safe zone), monochrome =
  `drawable/ic_launcher_monochrome.xml`; `ic_launcher.png` = the whole
  round icon for older phones.
- Build 127:
  - Queue: the grip is a 22 px `ReorderableDragStartListener`; whole
    cards also drag after a long press (`ReorderableDelayedDragStartListener`);
    the number is a pill (`rank-number`) → `editQueuePlace`. Home's
    Queued suggestions is a `ReorderableListView` too.
  - Problems no longer auto-join the cart (`mark` only adds Works). They
    stay in Testing (`problem-decide`) until put in a build or sent.
  - Later builds: pref `testrun_planned` {key: build}, `planFor`,
    `promoteDue(next)` (on opening Test Run), `later` → Home "LATER
    BUILDS". `BatchButtons` ▾ offers `buildChoices` = next, +2, +4, +6.
    Changelog Try again rows have `_RetryMenu`.
  - Priority clamp was 1..4 (Low = 5 became Bug): now 1..5.
    `isBugIdea` = marked bug or green; `setIdeaBug`; `KindToggle` in
    the idea editor; `suggestionReport(isBug:)` groups Features/Bugs.
  - Typing: Test Run drafts use `setQuietPref`; the idea editor and case
    notes save 400 ms after typing stops (flushed on dispose).
  - Drafts: `Draft` no longer refills silently; `_DraftGroup` (one per
    page) shows `offerDraft` (root overlay): Yes fills (and redraws the
    page), × / typing first → `DraftBox` (pref `drafts_box`). Drafts
    screen: filters by source, Continue (`draftsToFill`) opens the editor
    filled. Reached from hold-+ menu, Trash can, Test Run.
  - Address search: `placeNear(store)` → `WeatherService.roughLocation`
    (coarse location if allowed, else weather city; 1 decimal) sent as
    Photon lat/lon bias. Tests stub `placeNear`.
  - Project icons are circles (`logoRounding` 0.5); crops saved round.
  - Goals: green `goals-panel` with "Your goals"; Habits get a label.
  - Projects: `BlockKind.research/budget/log` (`data/project_extras.dart`,
    prefs `proj.research|budget|budgetcap|log.<id>`), Today project card
    has + (`addToProject`, turns the block on via `ensureBlock`) and an
    arrow to open.
- Build 135:
  - Today project cards: no Next up; one pill per section (`blocksOf`,
    `blockTitle`, `blockCount` in project_screen.dart) with its count.
  - Research = things to look up: search button (`searchUri`), tap to
    write what you found (`updateResearch`, ticks it), open ones first.
  - `BlockKind.ideas/contacts/specs`: simple lists (`ProjectEntry`,
    prefs `proj.<kind>.<id>`, `EntrySliver`, `askEntry`); contacts call /
    email / open via `contactUri`.
  - Bundled cases.json is decoded with `rootBundle.load` + utf8: past
    50 KB `loadString` uses an isolate that never finishes in widget tests.
- Build 139:
  - No `autofocus` anywhere (user: the keyboard waits for a tap).
  - New task page (`isNew`): Save button (`task-save`); leaving without
    it deletes the task and keeps the words as drafts `task.title|note`
    (source `task`, reopens via `newTask`).
  - `KeepPlace` is no longer wired in app.dart (pages start at the top).
  - `sendIdeas` marks sent / drops from the batch even if the page was
    rebuilt while sharing; sent ideas get no queue number.
  - `PropertyPill(arrow: true)` ▾ on the list pill; picker ‹ › arrows.
- Build 141: project summary (`proj.summary.<id>`, under the name on the
  project and Today card) and status (`ProjectHold` in
  `proj.status.<id>`: green / yellow + taskId / red + reason; yellow reads
  green once its task is done). `StatusPill`, `HoldupBanner`,
  `editProjectStatus` in project_extras_ui.dart; Today card shows a dot.
- Build 143: new suggestions finish with `IdeaFinishButtons`
  (test_run_home.dart: Add to build ▾ `finish-build[-N]`, Send now
  `finish-send`, Save `finish-save`) in IdeaEditor and the Test Run link
  sheet; the editor's top button says Save.

## Shopping sections, project idea page (build 145)

- Shopping items have `section` (json `sec`), `ref` (`task:<id>`) and
  `fromTask`. Sections: pref `shopping_sections` (default Grocery),
  `shopping_folded`, looks in `shopping_style` ({name: [icon, color]}
  indexes into `shopIcons` / `shopColors`; `sectionLook` gives defaults:
  Grocery green basket, Project/Appointment/List › by source).
- Tag sync (`ShoppingList._syncTags`, on every reload): open subtasks of an
  undone task tagged `#shopping-<name>` go to section `<Name>`; plain
  `#shopping` goes to `sourceSection` (Project › path, List › path,
  Appointment › title, Inbox). Synced subtask ids in `shopping_tagged`
  so a removed item doesn't come back. Ticking either side ticks both.
- Section headers: tinted card, icon pops in once (elasticOut, no loop),
  count, fold, + add, ⋮ Icon & color / Remove. Item sheet: section chip
  (`item-section`) and `From: <task>` (`item-from`).
- Project ideas open `ProjectIdeaPage` (ui/projects/idea_page.dart):
  stars, effort, stage, Spark (`ideaSparks`), `ideaQuestions` answers;
  saved on ProjectEntry (`q`, `s`, `e`, `g`) via `saveEntry`.
- Case editor: title first; your sections + New section, like New idea.

## Shopping revamp (build 147)

User shops groceries at Walmart (mostly), H-E-B, Target; retail at Best
Buy, Amazon, Michaels. Goal: one-stop shop, never forget things.
- Stores (`core/shop_stores.dart`, pref `shop_stores`): `storePresets`
  (each store's own site search with {q}); default = the user's six. Own
  stores: name, website (search = Google `site:`), optional search link.
  `StoresScreen` (ui/tools/shop_extras.dart), app bar storefront button.
- Item sheet `WhereToBuy`: a chip per store → `ShoppingList.linkFor`
  (saved product link ★ > Walmart id > store search with brand). ⋮ /
  long press: save link (`saveLink` finds the store by domain; dialog
  prefilled from clipboard, never saved silently), price (`setPrice`).
  `ShopOption.links` (`l`) / `prices` (`p`, other than hp/wp), `cheapest`.
- Usuals (pref `shop_usuals` {key: {n, d: days bought, e: every, z:
  snoozed until}}): `toggle` → `bought`. `buyEvery` = median gap (≥ 2
  buys) or set. `RunningLow` card when due and not on the list; × snoozes
  3 days. `showUsuals` sheet: tick + Add, save a usual, ⏱ how often.
- Recipes: `showRecipeAdd` — a pasted recipe link (`platform/recipe_fetch`,
  only that URL is fetched; schema.org JSON-LD `recipeIngredient`) or a
  Food recipe's ingredients; added `asIs` (no "2 milk" qty parsing) with
  `ref: recipe:<name>` (item shows For: <name>).
- Live prices: none yet. Best Buy has a free official Products API (user
  key) = the realistic next step; Walmart's needs approval; H-E-B,
  Target, Amazon, Michaels have no public price API (don't scrape).

## App shortcuts (build 149)

- `FieldKind.app` (index 5, kinds are stored by index: append only):
  value = package, label = app name. Details card shows it as
  `AppShortcutButton` ("Open <name>", the app's icon); Add detail › App
  opens `pickPhoneApp` (ui/app_shortcuts.dart). Tasks and appointments.
- Projects: `PrefAppShortcuts`, pref `proj.apps.<id>` ([{pkg, label}]),
  under the status pill; long press removes.
- Native: `Apps.kt` on channel `calm_tasks/links` (`apps`, `appIcon`,
  `openApp`); manifest `<queries>` MAIN/LAUNCHER (no QUERY_ALL_PACKAGES).
  Icons are cached PNGs; a bad or missing icon falls back to a plain one.
- Today (build 149): `_collapsed` starts as {upcoming, someday} each
  launch (not remembered, user's request). Today's header: sun, primary
  color, count pill; its tasks on a `DecoratedSliver` (`today-panel`,
  primary 7 %).

## Fitness card (build 151)

- `ui/habits/fitness_card.dart`: `fitnessItems`, `showFitnessSetup`
  (shared `showRoutineSetup` / `routineCategory` in routine_card.dart,
  category "Fitness", reuses an existing one). Today shows `FitnessCard`
  for that category in `today_cards` (else `RoutineCard`).
- Card: ring per activity (`fit-<id>`); tap → one activity (`fitness-back`
  ‹, `MoveFigure`, last 7 days, `fitness-log`, log sheet). `moveFor(name)`
  picks a `Move`; `FigurePainter` draws it. Plays 4 cycles then stops
  (replays on tap and once when logged): never an endless loop.

## Build 153

- Test Run: every send is logged (`TestRun.sends`, pref `testrun_sends`,
  last 40: build, time, items, exact text, files); Home › SENT
  (`SentLog`) groups by build, sheet with Copy / Send again. Undo of a
  send removes its record. Changelog stays open; its Try again / Builds
  groups fold (`_Fold`, pref `testrun_folded`). "Open" on the added
  message goes to Home.
- Build bar: `BuildStage.working` after a send, before CI (timed by
  `usualTurnaround`, learned send→ready minutes, pref
  `testrun_turnaround`); labels say "ready around <clock time>".
- TestRunLink opens `IdeaEditor.from(page)` (the New idea page: numbered
  lines, no steps; Feature/Bug toggle; filed under the page). The old
  quick sheet is gone.
- Habits: Habits | Goals tab (pref `habits.tab`). Tap a habit's icon or a
  category header icon → `showStyleSheet` (icon + color, saved live).
  New/edit habit and category pages have the TestRunLink.
- Goals: `HabitGoal.every` (days), `logs` (`GoalLog`: time, note, files,
  value), `inspiration` (pictures, `goal_files`). `core/goal_words.dart`:
  built-in quotes and tips by topic from the goal's name (no network).
  `ui/habits/goal_checkins.dart`: quote card, CheckInSection, check-in
  sheet, InspirationStrip, `GoalCheckInsSummary` (in the day Summary).

## Build 155

- IdeaBrief `expect` ('e', "What I expect") and `now` ('n', bugs:
  "What's happening now"); report lines "Happening now:" / "Expected:".
- Ticked tasks/subtasks leave lists after the check pop:
  `visibleDone` = not done or done < `doneLinger` (400 ms) ago;
  `CheckCircle.onSettled` → `store.refresh()` redraws (no timers).
  SubtaskList hides done subtasks; Trash › Finished lists ticked subtasks
  of open tasks ("Subtask of …").
- TestRunLink at the bottom of every scrolling page (not on full-screen
  tools: drawing, PDF, scanner, logo crop, note editor, Test Run).
- Habits page category headings are plain (dot, name, count; tap =
  restyle). Round icons made them look like habits (build 153 bug).

## Build 157

- Place picker `pickList(several:, also:, keepCurrent:)`: "Several places"
  chip ticks many; `ListChoice.also` = extra places. Callers keep/move the
  task to `listId` and `store.copyTaskTo(id, place)` (copy + open
  subtasks, not done) for each of `also`; `showCopiedTo` snack.
- Task hold menu (`taskCopyMenu`, also on appointment rows): Copy to…
  (several, current not pre-ticked) and Move to….
- Changelog: `casesAtLeastAsNew` (rev, then newest build, then count)
  picks between the bundled list and Refresh's saved one
  (`testrun_cases_latest`). Rev alone kept a build-135 list forever.
- `nextBuild`: last sent-for build counts as is (not +2): batches sent
  before it starts join it.
- Search: `#changelog`/`#change`/`#changes` → `changelogQuery` +
  `searchChanges` (`ChangeMatches`, by build); plain searches show 3
  changes + "See all". Changelog header has a search icon.

## Calm Tasks status note (`.calm/status.json`)

The user's Calm Tasks app (Settings › Vibe code projects) follows this
repo and reads `.calm/status.json` on the default branch, the newest CI
run's branch and the branches pushed last. It turns the project yellow
("Waiting on me") while a question is open. Keep it current:

- Asking the user something you need answered before going on: write
  `{"state": "question", "question": "<one short line>", "session":
  "<this session's https://claude.ai/code/… link>", "updated": "<UTC ISO
  time>"}`, commit only that file and push it to your working branch.
- Starting work on a request: `"state": "working"` (same fields, no
  question). Answer received or work shipped: `"state": "idle"`.
- Planned builds: add `"coming": [{"build": 225, "stage": "planned",
  "eta": "~1 h", "items": ["What's in it", "…"]}]` (soonest first;
  `stage` planned / testing / queued / building) whenever you tell the
  user what's coming in which build. Calm Tasks shows it as "Coming up";
  a build drops off once it's released. Keep it in sync with what you
  say in chat.
- Commit `.calm/status.json` on its own (CI ignores `.calm/**`, so it
  doesn't make a build or shift build numbers). Only the fields above:
  no secrets, emails or other personal data (the repo is public).
- **Renders** (mockups for the user to look at and pick from): don't
  only send them in chat. Save the picture as
  `.calm/renders/<id>.webp` (or `.png`/`.jpg`; under ~500 KB; ids use
  letters, digits, `.`, `-`, `_`; a changed picture gets a new id) and
  list it in the status note: `"renders": [{"id": "r-release-sheet",
  "title": "Release day sheet", "image": ".calm/renders/r-release-sheet.webp",
  "options": ["Page indigo", "Neon edge"], "about": "<the bug or idea>",
  "build": 314, "added": "<UTC ISO time>"}]` (options get letters A, B, C…
  in order; leave `options` out when there's nothing to pick). Build 349:
  add `"idea": "<the idea's ref (idea:…) or title>"` when a render is
  for one idea, so it shows in that idea's Discussion log. Commit
  the picture and status note together, on their own, and push to your
  working branch: Calm Tasks shows a blue ✋ (questions are orange) and a
  notification within about a minute. The user's answer comes back in
  chat as "🖼️ Render answer: <title> (<id>) / Pick: C · … / Notes: …".
  Once answered, take that entry off `renders` (keep the picture).
  Mockups only: no personal data in pictures (the repo is public).
- Builds to test and failed builds come from GitHub releases and CI by
  themselves; don't write them here.

## Build 159: vibe code projects

- `core/vibe.dart` (pure): repos, `.calm/status.json` notes, releases,
  `vibeState` (question > failed > building > ready > working > quiet).
- `data/vibe_sync.dart` `VibeSync.of(store)`: public GitHub only, no
  token. `sync()` ≤ every 15 min (Today opening, Settings "Check GitHub
  now"); off in tests (`VibeSync.enabled`). New repos → projects in the
  "Vibe code" folder (same-name projects linked); deleted ones ignored.
  Logo from `iconPaths` once if `logo.<id>` was never set. Per repo
  pushed in 30 days: runs + activity (2 API calls), raw status files,
  `releases/download/latest/version.json`. Prefs `vibe.*`.
- `ProjectExtras.status`: manual red wins; else a vibe `needsYou` makes
  it yellow with `auto` set. Holds now keep `since`, red `back` (check
  back); `proj.statuslog.<id>` + `statusDays(30)`.
- UI: `ui/projects/vibe_panel.dart` (panel, dense Today line, status
  history, GitHub and Claude dialog); Today sorts `stuckFirst`;
  Settings `VibeCard`; Test Run build card lists `buildsInFlight`.
- CI ignores `.calm/**` pushes.

## Build 161: vibe code part 2

- Board view (`ui/projects/project_board.dart`): pref `proj.board.<id>`,
  wide `proj.wide.<id>`, hidden `proj.boardhide.<id>` (block keys).
- Per-project ideas: `ProjectEntry.files`; `VibeSync.unsentIdeas`,
  `ideasReport`, `markIdeasSent` (`vibe.sentids.<id>`, `vibe.sends.<id>`);
  panel `VibeIdeas`, `addVibeIdea`.
- Shared images: MainActivity copies ACTION_SEND image/* (≤6, ≤15 MB)
  into `testrun_files` → action `shared_images:a|b` → `shareToIdea`.
- Widget `VibeWidgetProvider` reads `pref.vibe_widget`
  (`VibeSync.writeWidget`, after sync / setHold / tested); rows open
  `open_project:<id>`.
- `vibe.shipped` log (release went up during a sync) → `ShippedSummary`
  in the day summary. Momentum from run days kept 120 days.

## Build 163: packages in Shopping

- `ui/tools/shop_tabs.dart` `ShopTabs`: List | Packages; both screens
  take `tabs` (AppBar bottom). `ShoppingScreen.route()` = tab 0,
  `PackagesScreen.route()` = tab 1 (Today shortcut).
- `Parcel`: `shop` 'sh', `forWho` 'fw', `notes` 'no', `photos` 'ph'
  (`package_photos/`, in backups), `manualAt` 'ma'; `ParcelEvent.mine` 'm'.
  `keepMine` keeps your updates and a status you set until newer carrier
  news. `tidy` keeps `hasStory` packages.
- Sort `ParcelSort` (pref `parcels.sort`), `groupParcels`.
- `ui/tools/package_page.dart`: `ParcelProgress` (one-shot slide + hop,
  `parcelProgress`), `ParcelScreen`. Contacts: `FileVault.pickContact`
  → MainActivity `pickContact` (ACTION_PICK, name only, no permission).
- Today scroll (build 163): the CustomScrollView has its own controller per
  view and a `PageStorageKey` (with a switch counter), and the weather
  layer is always in the Stack, so rebuilds don't send it to the top.
  Switching view still starts at the top. Not a scroll memory across
  visits (user removed that in 141).

## Build 165: dad joke / quote of the day

- `core/daily_lines.dart`: built-in `dadJokes` / `dailyQuotes` (stable
  ids j1…, q1…: add at the end), tags, `pickLine` (no thumbs-down, not
  recent, liked tags weigh more). `data/daily_picks.dart` prefs
  `daily.rate`, `daily.recent.<j|q>`, `daily.pick.<j|q>`.
- `ui/home/daily_card.dart` `DailyCard` under the ToolsBar on Today:
  swipe = joke ↔ quote, tap = punchline, hold = favorites. Off in widget
  tests (`DailyCard.enabled`), like VibeSync.
- Releases since 163 push to main before the branch (keeps main runs odd).

## Build 167: project supplies (Materials / Tools / Furniture / Equipment)

- `BlockKind.supplies` blocks carry a `SupplyRole` and a `label` (default
  the role's name; `suggestLabel` offers Clay, Filament… from the project
  name). One block per role; `ProjectBlock.key` = `supplies:<role>`.
- Items are ordinary `ShopItem`s: ref `proj:<listId>:<role>`, section
  `Project › <project>` (same as #shopping), `sub` = the field's label,
  plus `need` (amount text) and `offer` (`Offer`: title, store, price,
  link, image). Shopping shows `sub` as subsections with a total. Renaming
  the project or field moves its items (`ShoppingList.relabel`). `add()`
  never merges into a supply item.
- Find & compare (`ui/projects/supplies_ui.dart`): Google Shopping via
  SerpApi with the user's own key (pref `serp_key`, `platform/price_search.dart`,
  12 h memory cache; only the search words + key are sent). Without a key:
  chips open each saved store's own search (with the preferred brand).
- Brands: built-in top brands by topic (`topBrands`), preferences per topic
  in pref `shop_brands` (`BrandPrefs`, tap cycles prefer → skip → either).
  `rankOffers`: skipped brands out, preferred brands then your stores first,
  then cheapest.

## Build 169

- Status notes: `ProjectHold.reason` is the note for every color; a green
  hold with a note is stored (otherwise cleared). The status sheet has
  "Add a note" (`askStatusNote`). `HoldupBanner` shows for green + note.
- Task flags (pref `task.flags`, `{taskId: {s: yellow|red, n: note}}`) only
  for tasks in a project (`projectOfTask`). Set from the task's hold menu
  (`flagTask`); shown on `TaskTile`. `ProjectExtras.status` takes the worst
  open flagged task when the set hold isn't red (red beats yellow/green).
- Related links: refs `task:`, `list:`, `note:<id>`, `shop:<itemId>`.
  `RelatedCard` on tasks, appointments, projects, notes and shopping items;
  "Link something" (`pickRelated`) searches everything.
- Hobbies (folders) open `ProjectScreen` (tap the hobby's name on Today):
  same blocks, plus a "Projects in …" chip row.
- Test Run ideas: `IdeaBrief.examples` ('x') and `areas` ('a', empty = all
  relevant areas, `AreasPicker` pills). "Section" reads "Source" in the UI
  (data unchanged). The Claude message lists title, Source · Priority ·
  Tags, Areas affected, Expected, Examples, Notes, Steps, files and ref.

## Build 171

- Today: switching view (Tasks / Projects / Appointments) never jumps to
  the top. `_scrollFor` remembers each view's offset (`_spots`); a view
  you haven't visited opens at the offset you were at. (Replaces build
  163's "a mode switch starts at the top"; the user asked, idea
  1798053342188346.)

## Build 173 (Money: Plaid through the user's own server)

- `server/plaid-worker/worker.js` (Cloudflare Worker) + `SETUP.md`. Plaid
  keys and access tokens live only there (secrets; tokens AES-GCM with
  ENC_KEY in KV `TOKENS`). Routes: link-token, exchange, items, sync,
  accounts (+ liabilities), remove. Bearer APP_KEY, constant-time compare.
  Never put real secrets in the repo. Tested locally with mocks.
- App: `core/money.dart` (Txn, MoneyCat, Plaid category map, merchant
  rules, mergeSync keeps your edits/category/note, health score,
  recurring), `data/money_store.dart` (prefs `money_server`, `money_key`,
  `money.ledger|accounts|items|cursors|rules|scores|synced|lock`; sync on
  open at most every 6 h, injectable `post`), `platform/plaid_connect.dart`
  (plaid_flutter 6, minSdk raised to 25), `ui/money/` (Health default,
  Ledger with every field editable, Accounts; setup walkthrough with
  generated APP_KEY / ENC_KEY). Today Tools pill "Money". Credit scores
  are typed in (no API for personal apps). Optional phone lock (NoteLock).
- Idea 1798051183348137.

## Build 175

- Project status: one card (`statusDetails`) for every color. Green = note;
  yellow / red = "What's the hold up?" (open tasks, optional pick) + note;
  red adds Check back. Red may carry a task ("Held up by: …"). Keys:
  `hold-task-<id>`, `status-note-text`, `status-note-save`, `hold-back-N`.
  Idea 1798045302508126.
- Test Run: `Verdict.partly` ("Not quite", yellow −) between works and
  problem; `Verdict.bad` = partly or problem (treated like problems:
  note, kept for Claude, report line "− Not quite:"). Testing card:
  ✓ Good / − Not quite / × Fail, a Notes button at the top right
  (`mini-notes`), and ↗ opens Test Run scrolled to the case (`_focusKey`).
  Idea 1798055119963983.

## Build 177 (import from a link)

- `core/link_import.dart`: `extractLinks`, `parseProductPage(html, url)`
  (schema.org Product JSON-LD incl. @graph, ItemList, ProductGroup,
  AggregateOffer sellers; Amazon fallback; Open Graph / meta), `packOf`,
  `sizeIn`, `storeFromHost`. `platform/link_fetch.dart` fetches (phone
  UA, 3 MB cap, 3 at a time; `LinkFetch.get` injectable for tests).
- `ui/tools/link_import_screen.dart` (`LinkImportScreen.open`): paste,
  Read, cards with picture / name / store prices / pack / quantity, "Add
  link only" for pages it can't read. Entry points: Shopping app bar
  (`shop-import`), item sheet "From a link" (`option-import`, adds
  options), project supplies (`supply-import-<role>`).
- `ShopOption` gained `image` and `names` (stores not in your list);
  `ShoppingList.optionFrom / addImported / importOptions`.
- Idea 1798059481934494.

## Build 179: Home / Tools / Settings

- Bar (`app.dart` RootShell): Home (Today) · Tools · + · your shortcut
  (pref `bar_slot`, default `tool:calendar`; hold it to change) · Settings.
  IndexedStack = [HomeScreen, ToolsScreen, SettingsScreen].
- `ui/hub/tools_hub.dart`: `allTools` (ToolDef id/label/icon/color/open),
  `toolBadge` live counts, shortcuts (pref `shortcuts`, keys
  `tool:<id>` / `project:<id>` / `list:<id>`), `pickShortcut`. Calendar,
  Notes, Habits open as `ToolPage` (back arrow + own +); `calendarDay` is
  the Calendar tool's day (widget links set it via `openCalendar`).
- `ui/hub/all_tasks_screen.dart` (filters open/today/upcoming/overdue/
  no date/done, list picker, search, sort; prefs `alltasks.*`) and
  `all_projects_screen.dart`.
- + tap = `showAddAnything` (grouped Plan/Life/Get/Make); hold = the
  Today view's own add (`addForView(…, 0)`).
- Joke/quote: `DailyCard(greeting:)` replaces Today's greeting text;
  swipe greeting → joke → quote. Share sheet (joke/quote/both), tap the
  punchline or the eye to hide it again. No separate Today card.
- `VibeSync.refetchLogo` + "Get the icon from GitHub again" in the logo
  sheet (cache-busted raw URL, default branch from the repo API).
- Each tool on Home (`ui/hub/home_tools.dart`): pref `home.<id>` =
  pill / card / off (`HomeShowPicker` in the Tools tile's hold menu).
  The 7 classic pills default to pill, the rest to off. `HomeToolCards`
  (under ToolsBar) draws a BubbleCard per carded tool from `cardLines`.
- Home sections fold: `FoldChevron` (habit_widgets.dart). HABITS (pref
  `home.collapsed.habits`) folds water/routine/fitness cards only; habit
  circles always show. PRODUCTIVITY (pref `home.collapsed.productivity`,
  read in `_body`) hides the Tasks/Projects/Appointments switch + list.

## Build 181: one Test Run for every project

- `TestRun(projectId:, appName:)`: every `testrun_*` pref is namespaced
  (`p<id>.testrun_*`) for projects. `TestRun.of` = Calm Tasks,
  `forProject(store, id)`, `shown(store)` = pref `testrun.project`
  (`setActive`). Test Run pages use `shown`; Tools/Today/search use `of`.
  Projects skip #testrun tasks/notes/habits/tool things (Calm only).
- Project cases: `VibeSync._refresh` reads `<repo>/<default>/.calm/
  testrun.json` (same format as assets/testrun/cases.json) into pref
  `vibe.testrun.<id>`. `currentBuild` = newest case build; `changesIn(b)`
  = that build's titles (the changelog).
- `BuildVerdict` (core/testrun.dart; pref `testrun_builds`) +
  `ui/settings/build_verdict.dart` sheet (`bv-*` keys); "Tested it" and
  Test Run Home's `project-build-verdict` open it; marks tested.
- `ProjectSwitcher` (title) / `pickTestRunProject` / `testRunProjects`.
  IdeaEditor: from a page = Calm Tasks; `idea-for` chip switches; other
  projects drop the page.
- VibePanel: `Changelog` ("New: …", expandable) and a Test Run button.
- Reports take `app:` (project name). TrailerSaver's CLAUDE.md has the
  `.calm/testrun.json` rule; other repos need it too.

## Build 183: project page refresh + Test Run card

- `VibeSync.refreshProject(listId)`: repos/<repo> → `_refresh` (status,
  runs, release, testrun.json) + summary if empty. `RefreshButton`
  (`project-refresh`, project_screen.dart) spins until done, then
  `refreshCases()` on the project's run.
- `ProjectTestRunCard` (projects/project_test_run.dart, keys
  `project-testrun-<id>`, `ptr-<idea|bug|ideas|testing|verdict>-<id>`):
  sets the active Test Run then opens it. The project's Ideas list stays
  on the page (user wants ideas as a standard field there).

## Build 185: Fitness card summary

- `FitnessCard` pages: 0 = `_Summary` (ring done/total, `fit-next` +
  `fit-log-next`, small `MoveFigure` `fit-figure-<id>`, Mon–Sun
  `_WeekDot`s, `fit-streak` from `fitnessStreak`), 1 = `_All` circles.
  Horizontal fling switches; `_PageDots` (`fit-page-0/1`), `fit-more`.
  Page isn't saved (opens on the summary).
- `_One` adds `_DayStats`: `fit-stat-streak/best/month`, TODAY chips per
  numeric measure (`summarize` of today's entries, speed via `Pace`),
  GOALS whose `habitsIn` include it (`goalLine`).

## Build 187: project colors in Test Run

- `ui/settings/run_theme.dart`: `RunTheme(run:)` wraps TestRunScreen and
  IdeaEditor; projects get `buildTheme(brightness, seed:)` (ColorScheme
  .fromSeed, fidelity). Seed = icon color (`learnProjectSeed`:
  `ColorScheme.fromImageProvider`, cached in pref `logo.seed.<id>` as
  `<path>|<argb>`, cleared wherever `logo.<id>` is set), else list color.

## Build 189: send to the project's chat, live builds, update in Test Run

- `sendToClaude(..., run:)`: with a chat link (`claudeChatFor` =
  `VibeSync.sessionOf`, Calm = its linked project) it copies and opens the
  chat; with files it asks (`send-chat` / `send-share`). Tests: mock
  `calm_tasks/links` and the clipboard, and don't await it unpumped.
- `ProjectBuildBar` (vibe_panel.dart): `buildsInFlight` past
  max(tested, release), ready ones left to the banner; 5 s ticker +
  `VibeSync.refreshRuns` (1 request) every 90 s only while something
  builds and it's mounted. Keys `vibe-builds-<id>`, `vibe-build-top-<id>`,
  `vibe-build-<n>`.
- Sync stores Calm's newest `assets/testrun/cases.json` in
  `testrun_cases_latest`, so the ready banner's `Changelog` has lines.
- Test Run Home (Calm only) shows `UpdateCard(inset: false)`.

## Build 191

- Popup run: `TestRun.play` saves pref `testrun.player` (project id or
  ''); `TestRun.player(store)` feeds TestRunPlayer (not `shown`).
  `_after` snackbar: Undo + `mini-next-case` (opens that run's Testing tab
  on `nextAfter`).
- VibePanel: Calm (ownRepo) shows `vibe-howd-<id>` "How did build
  $appBuild go?" until `TestRun.of.buildVerdict(appBuild)` exists. Dense
  panel has `RefreshButton(small:)` (`today-refresh-<id>`); RefreshButton
  lives in project_test_run.dart.
- `runIcon(store, projectId)` (test_run_screen.dart) = project logo
  (Calm = its linked project), used in ProjectSwitcher (`testrun-icon`),
  the picker, and the For: chip.
- Habits: start date = `createdAt` (editable, `habit-start-<n>` chips);
  extra reminder times in pref `habit.reminders.<id>` ("480,1200", needs the
  main reminder); Reminders.kt schedules the next upcoming of all times.
- Shopping: `storeSectionOf(name)` / `compareWalk` (shop_options.dart);
  rows show the section when no aisle (`shop-section-<id>`).

## Build 193

- Fitness card: a category named Fitness always gets its Today card when
  it has due habits (not only via `today_cards`). Today offers
  `offer-fitness` chip ("Add the Fitness card", x = pref `fitness.offer`
  no) whenever no Fitness card is showing.

## Build 195

- `vibeState`: ready (untested release) now wins over building; the
  live bar shows separately. `ProjectBuildBar` always sits in VibePanel
  (hides itself); "m:ss so far" on the top build; when nothing's live and
  the newest run succeeded < 24 h ago: `vibe-builds-done-<id>` green bar +
  bouncing ✓ "All builds done".
- HoldupBanner (now stateful): a ready banner on Today has
  `ready-changes-<id>` ▾, `ready-summary-<id>` "New: …" (`shortChange`),
  `ready-list-<id>`; listens to the project's TestRun (cases load async).
  The dense VibePanel no longer shows its own Changelog.
- `report_route.dart`: `ReportRoute` (nextBuild = cart via addToBatch, or
  a bug idea added to the cart; sendNow = sendToClaude; later = bug idea in
  Suggestions), `routeReport`, `ReportRoutePicker`, `VerdictDot`,
  `VerdictBar`.
- showBuildVerdict: page 0 = the build's cases (`bvc-ok/no/skip-<id>`,
  `bvc-open-<id>` steps, `bvc-note-<id>`, `bv-later`, `bv-next`); page 1 =
  verdict (prefilled from marks), tags, notes, `bv-to-<route>`, `bv-save`.
  No cases → straight to page 1.
- TestRunPlayer: ✓ (`mini-pass`) marks and plays the next case; − / ✗
  (`mini-partly`/`mini-fail`) open in-popup note (`mini-bad-note` opens a
  dialog, `mini-bad-text`/`mini-bad-ok`: no TextField in the popup, it
  floats outside the Navigator's Overlay), `mini-to-<route>`,
  `mini-bad-done`. The popup hides (`_away`) while its dialogs are open.
  Still draggable (`mini-drag`, pref `testrun_mini_pos`).

## Build 197

- PriceSearch: `PriceService` serpApi (pref `serp_key`) then serper
  (backup, pref `serper_key`, POST google.serper.dev/shopping, header
  X-API-KEY, `parseSerperShopping`). A 429 / "run out" marks the service
  out for the month (`price.out.<svc>.<yyyy-mm>`) and the next is tried.
  Counts in `price.used.<svc>.<yyyy-mm>`. Persistent cache `price.cache`
  (normalized query, 7 days, newest 40). Keys stay local; only the words
  go out.

## Build 199

- `data/api_limits.dart`: `ApiQuota`, `ApiLimits.all/shown/dismiss/check`.
  SerpApi: exact numbers from its free `account.json` (saved after each
  search, pref `price.quota.serpApi`), else counted vs pref
  `price.limit.serpApi` (250). Serper: one-time credits
  (`price.used.serper.all` vs `price.limit.serper`, 2500). Low = ≤ 20 % or
  ≤ 10 left. One notification per period (`api.warned.<id>`), via
  `Notifications.post` (native "post" on `calm_tasks/notifications`).
  Today: `ApiLowBanner` (`api-low-<id>`, × `api-low-x-<id>` →
  `api.dismissed.<id>`).

## Build 201

- Fitness card (`fitness_card.dart`): one page only, the circles (`_All`,
  key `all`). The summary page, page dots and "next up" were removed. The
  header has a `MoveFigure` with a random `Move` per card state
  (`fit-figure-<move>`; plays 4 cycles, then still).
- Project areas: `AreaKind` {hobby, home ("Home & Life"), venture
  ("Ventures")} in `home_screen.dart`, pref `area.kind.<id>` (empty =
  hobby). Headings `kind-home` / `kind-venture`; `newArea(kind:)`; area ⋯
  "Move to …".

## Build 203

- Change lists for projects without `.calm/testrun.json`: `RunInfo.title`
  (GitHub `display_title`, kept in the snapshot) → `changesFromTitle`
  (drops "Build N:", splits on `;` / `, `; merges and status notes give
  nothing). `TestRun.changesFallback` (set by `makeProject`) is used by
  `changesIn` when no case has that build.

## Build 205

- H-E-B has no price API and blocks scraping: `ui/tools/heb_check.dart`.
  `HebCheckButton` (`heb-check-<id>`, hidden in "At Walmart" and on done
  items) → `checkOnHeb`: opens `list.linkFor(item, heb)`; an
  `AppLifecycleListener` asks `askHebPrice` (`heb-price-field`,
  `heb-price-save`) when you come back (right away if it couldn't open).
  `ShoppingList.setPrice` stores the date in pref `shop.checked`
  (`<store>:<name key>` → yyyy-mm-dd); `checkedAt`; rows show
  "· checked today / Dec 3" (`checkedLabel`).

## Build 207

- Ready banner ▾ (`_readyBox`): `changesSince(run, testedOf(id), build)`
  = every build after the one you tested (≤ 30 back) with changes,
  newest first; "New since N:" and `ready-build-<id>-<n>` headings when
  more than one. Points go through `summarizeChange` (drops "(…)", text
  after " — ", max 8 words); the closed line uses `shortChange` (4 words).

## Build 209

- Projects may publish `changelog.json` at the repo root (TrailerSaver
  does: `{app, repository, downloads, builds: [{build, date, title,
  changes: [...]}]}`, newest first). Vibe sync fetches it into pref
  `vibe.changelog.<id>`; `parseChangelog` → build → changes (title if no
  changes). `makeProject`'s `changesFallback` uses it before the commit
  title.

## Build 211

- App standards (`data/app_standards.dart`, `ui/projects/app_standards_ui.dart`):
  list in pref `standards.list` (default 7), marks in `standards.<listId>`
  ({id: {s: green|yellow|red, n}}). Unset + seen on GitHub (release,
  vibe.testrun, vibe.changelog, status note) = yellow, else red.
  `ProjectStandards` (`std-<id>-<std>`) + `BuildStrip` (`buildDots`, bars
  by verdict, height = build time, 3 KPIs) replace VibeIdeas and Momentum
  in `VibePanel`. Sheet: `std-set-<state>`, `std-note`, `std-save`,
  `std-ask` (sendToClaude). Test Run home: `StandardsAcrossApps`
  (`std-cell-<id>-<std>` app icons in colored rings; hold `std-row-<std>`
  to rename/move/remove).
- Today: habits not in a card → `_OtherHabitsCard` (`other-habits`).
- Projects: `showArrangeSections` sheet, rows drag only by
  `arrange-bar-<key>` (ReorderableDragStartListener); opened by the ≡
  `arrange-<key>` on each section header or ⋯ > Rearrange sections.
- Test Run tabs show Suggestions · Home · Testing (Home a filled pill,
  `tab-home`); `TestRunScreen.route(tab:)` keeps 0 = Home, 1 =
  Suggestions, 2 = Testing (mapped to positions). Test Run home shows
  `VibePanel` for Calm Tasks too (its linked project, `links[ownRepo]`),
  else BuildTracker.

## Build 213

- Goals board (`ui/habits/goal_board.dart`: CorkBoard, PaperNote, PushPin,
  TapeStrip, Polaroid, NoteBar, MilestoneDots, CorkLabel; `goalColor` /
  `tiltOf` from the goal id). `GoalsSection` = "My board" (`goals-panel`),
  `GoalCard` = the note (`goal-<id>`, Hero `goal-note-<id>`), hold + drop
  on another note = `GoalStore.move`. `GoalScreen` = the goal's board
  (`goal-hero`, milestone tags `milestone-<v>` → sheet with
  `milestone-remove`). `goalGreen` is now the board brown.
- `ProjectBuildBar`: builds oldest first; `builds-order-<id>` flips it
  (pref `builds.newest_first`). Change lists stay newest first.
- VibeSync links this app's repo to a project named like it ("Calm"
  counts: `_sameName` = exact, else a 4+ letter prefix), once
  (`vibe.own.linked`), if your account has the repo.
- `UpdateControls` (`ui/widgets/update_controls.dart`): Settings and Test
  Run Home (`testrun-update`, Calm Tasks only).
- `MoveFigure` loops while any of it is on screen (status listener +
  the Scrollable's position listener, `_onScreen`); rests once scrolled
  fully past. `MoveFigure.loop` is off in tests.
- Today: loose habits are a row right under the HABITS heading
  (`other-habits`), not a card (`_OtherHabitsCard` removed).

## Build 215

- Header sky (`ui/weather/weather_effects.dart`): storybook style. `_face`
  (eyes/blink/cheeks/mouth by `_Mood`), `_buddy` face cloud, smiling sun,
  birds, teardrop rain with ripples, turning flakes + `_snowman`, moon in a
  nightcap with z's and a shooting star, grumpy cloud + `_bolt` (soft
  flash). `WeatherBackdrop` loops while visible (`covered` = Today's
  `_scrolled`, rests at ≥ 0.97), off in tests (`WeatherBackdrop.loop`) and
  with reduced motion.
- `ui/weather/screen_weather.dart`: `ScreenWeather` over the whole Today
  page (IgnorePointer): rain on glass, snow + drift, wind gusts + leaves
  (wind ≥ 15 mph / 24 km/h, when not rain/snow). Plays 2 min, fades out over
  the last 4 s; tapping the sky replays. Off in tests (`ScreenWeather.enabled`).

## Build 217

- Today ready box (`HoldupBanner._readyBox`, dense): the build's test cases
  as a checklist (`ready-case-<id>` marks works), "N to check", and
  `readyButtons` (Download/Update + Tested it). The dense `VibePanel` hides
  its own copies when `readyBoxShown`.
- `StatusDot` (project_extras_ui): 16 px dot + halo in a 40 px target, pops
  on change, opens `editProjectStatus`. Used on Today project cards.
- `ui/settings/build_changelog.dart`: `BuildChangelog` = every case by
  build, newest first, filters All / Not checked / Failed. The one
  changelog: Test Run's changelog, the project page's `VibePanel`, and
  `ChangelogScreen` (Today card "Changes" pill) all use it.
- `ui/widgets/drag_bar.dart`: `DragBar` = the hold-to-drag handle
  (`ReorderableDelayedDragStartListener`, tick on start, no tooltip: its
  hold fights the drag). Today projects reorder by it (sets
  `projects.manual.<areaId>`, which turns off stuck-first sorting), plus
  Reorder lists and Rearrange sections.

## Build 219

- `ui/projects/question_box.dart`: Claude's question as its own blue
  status (`askColor`). `QuestionBox` (Today: in `HoldupBanner` dense;
  project page: pinned sliver under the header), `WavingHand` (waves once
  on show, no loop), `HandBadge` (on the logo), `answerQuestion` opens
  `sessionOf` (copies the question if there's no link).
- `StatusDot(question:)`: blue with a hand; tap answers, hold sets status.
  Today card gets a blue ring; `stuckFirst` ranks questions above red;
  `_QuestionsStrip` when ≥ 2 wait.
- `VibeSync.noticeQuestions` after sync/refresh: one notification per new
  question (pref `vibe.asked.<id>`), cleared once it's answered.

## Build 221

- Calm Tasks' own project behaves like any other: `testedOf` is only what
  you marked (no longer "installed = tried"), so its ready box and
  Tested it show; Update only if `appBuild` < the ready build. The
  "How did build N go?" button is gone. The build bar always shows, with
  "Claude is working on it" under it while working.

## Build 223

- Projects view shows one area kind at a time (`shownKind`, pref
  `projects.kind`). The kind title has a ▾ (`kind-switch`) →
  `pickShownKind` sheet. `_KindAddButton`: "New hobby / venture / Home &
  Life" in the kind's color, plus a round ▾ menu to add another kind
  (switches to it first). Loose projects show under Hobbies.
- `buildsInFlight`: a passed branch run counts as on its way only for 10 min and only if no newer main run exists (App Shortcuts' stuck "Building" bars).

## Build 225

- "Coming up" (`ui/projects/coming_up.dart`, in `VibePanel` dense and
  full, so card, page and Test Run match): `VibeNote.coming`
  (`ComingBuild` build/stage/eta/items) from `.calm/status.json`;
  `comingBuilds(snapshot)` drops released or finished builds and takes
  the stage from live runs (main running = building/queued, branch check
  running for build-1 = testing). Folded, searchable, matches highlighted.

## Build 227

- `ui/projects/hold_refresh.dart` `HoldToRefresh`: long-press a project's
  logo (Today card, project page) → `refreshProject` + `refetchLogo`,
  logo spins, snackbar.
- `answerQuestion` starts `watchForAnswer`: `refreshProject` every 20 s
  for 5 min until the question is gone, so the hand clears quickly.

## Build 229

- Live mode: `VibeSync.startLive/stopLive` (app.dart: started after the
  first frame and on resume, stopped when hidden/disposed). `liveTick`
  every 30 s: busy projects (`isBusy`: any non-quiet state, or a note
  updated < 3 h ago) each tick, others every 10th. `liveCheck`: runs +
  `contents/.calm/status.json?ref=<branch>` (branches saved as
  `vibe.branches.<id>` by `_refresh`) via the API with ETags (`_etags`,
  304 = free), release every 4th tick or when a main run finishes (a new
  release → full `refreshProject`). `rateLeft` from GitHub's header: < 15
  left → busy projects drop to every 5 min. `watchForAnswer` uses
  `liveCheck`.

## Build 231

- Today's HABITS: loose habits (no card) are the last thing inside the
  folding column (fold hides them too), ending with `AddHabitCircle`
  (dashed, → `EditHabitScreen.route()`); more than `looseCardAfter` (6)
  → one `LooseHabitsCard` ("EVERYDAY", ring, grid). No "All habits" on
  Today.

## Build 233

- Projects mode: no `_KindAddButton` (big "New hobby" + round ▾); the
  kind heading's ▾ switches and its + adds. `AreaKind` colors are greens:
  hobby 0xFF2F6B3F (dark, = `hobbyColor`), venture 0xFF4F8A55 (medium),
  home 0xFF7FB069 (light).

## Build 235

- `ui/projects/coming_up.dart`: `BuildsBox` replaces `ComingUp` and the
  panel's `ProjectBuildBar` (which now only draws the green "All builds
  done" when nothing is on the way). `buildRows(snap, current, now)`
  merges `buildsInFlight` (live, with fraction/left) and `comingBuilds`
  (Claude's plan) by build number. Row bar: live = progress (vibe purple
  building, amber checking, red failed); queued dashed, planned dotted
  (`_DashBar`). Folded = live rows (else the next one) + "+N planned";
  open = all rows, search, `BuildOrderToggle`. `RefreshButton` is in its
  header. Keys: `coming-$id`, `coming-toggle-$id`, `coming-search-$id`,
  `coming-build-N`, `coming-bar-N`, `coming-more-$id`.

## Build 237

- Hobby page themes: `core/page_theme.dart` (`pageThemes`, `themeForName`
  keyword match) + `ui/projects/page_theme_ui.dart`: `pageThemeOf` = own
  pref `theme.<id>` (`none` = plain) → name → each parent hobby's, so a
  hobby's projects match. `ThemedHeader` wraps the project page header:
  gradient, left-side fade so text stays readable, `_MotifPainter` (code,
  clay, wheel, yarn, pixels, leaves, stars; drawn, no images) driven by a
  30 s controller that then stops (reduced motion: no animation). Header
  text uses the theme's ink (`ht`/`hs` in project_screen). ⋯ › ✨ Theme
  ideas = `showThemeIdeas`. AI-made themes need a Claude API key setting
  the app doesn't have yet (later). `clay.mode.<id>` = pottery switches
  clay to the wheel theme (239).

## Build 239

- Ready box (`HoldupBanner`): bold title + `ready-start-<id>` "Start test"
  (plays the first unchecked case); `ready-build-<id>-<n>` links open
  `ChangelogScreen(focusBuild:, listId:)` (scrolls, yellow `changelog-focus`
  outline; no cases → change list). Change lines are checkboxes
  (`ready-line-<id>-<b>-<i>`, pref `ready.lines.<id>.<b>`).
- "Tested it" → `vibe-dismiss-<id>`: `VibeSync.dismissBuild` (marks tested,
  pref `vibe.dismissed.<id>`, trash item `buildtest:<id>:<b>`), Undo /
  Trash restore = `undismissBuild`. Changelog label "Dismissed".
- Speed (every build should check this): `TaskStore.prefJson` parses a pref
  once per value; `snapshotOf` cached; `setPref` with an unchanged value
  does nothing (no app-wide redraw); only BuildsBox fetches runs.

## Build 241

- `SelfUpdateButton` (ui/projects/self_update.dart): Calm Tasks' own
  Download in the ready box downloads + installs via `AppUpdater` (progress
  fill, "Try again" on failure); off Android it falls back to Settings.
  BuildsBox adds `self-update-row-<id>` ("Build N is out · you have M") when
  the release is newer than `appBuild` and the ready box isn't showing.
- Projects tab: `_KindAddRow`, three buttons `kind-add-hobby|venture|home`
  in their greens (outline on the shown kind); tap = switch + `newArea`.

## Build 243

- Today: Overdue header = red row + `overdue-dot`, folded by default;
  pref `overdue.open` = the day it was opened. Today header: big "Today"
  + "Thu, Dec 24 · N tasks".
- Tool pills (`_Pill` in tools_bar.dart): name + `ToolPill.status` line,
  centered in the row so they keep their own height.
- Live check: status notes come from raw.githubusercontent when the API
  is low (< 10 left) or failing; a newer release is kept even if the full
  refresh can't run (it used to be dropped, leaving the card stuck).

## Build 245

- Ready box: ▶ Start test and the (underlined) title open the full How
  did it go screen (`showBuildVerdict(startAt:)`), on the first unchecked
  case (gold outline, steps open). "+N more ▾" / "Show less ▴" toggles
  every case (`_allCases`, key `ready-more-<id>`).
- How did it go result page: "IN THIS BUILD" summary (`bv-summary`, N of
  M work + bar + marks). "Delete this test" (`bv-delete`) →
  `TestRun.deleteBuildReport` (pref `testrun_deleted_builds`, Trash kind
  `buildreport`, Undo `bv-undo-delete`); changelog DELETED section with
  Restore (`changelog-restore-<b>`).

## Build 247

- Whole-page themes: `ThemedPage` (page_theme_ui.dart) wraps the project
  page (`ProjectScreen.build` → `Builder(_page)`): theme gradient behind
  everything (top 20 % = header color, no seam), a cached
  `schemeFor(theme)` with see-through surfaces (cards tinted), ink text,
  clear Scaffold/AppBar. `ThemedHeader(onPage: true)`: no box of its
  own, motif + left fade only. Key `themed-page-<id>`; `none` = plain.

## Build 249

- Projects tab add row (`_KindAddRow`) now uses `BigAddButton` (same look
  as New task / New appointment): kind icon, regular label, flex 10/11/14
  so "Home & Life" fits. `BigAddButton` gained `foreground`, 12 px side
  padding and a FittedBox label.

## Build 251

- Clay page: `core/clay.dart` (`ClayData` in pref `clay.<listId>`:
  pieces with molding/pottery stages, stash, recipes, molds, skills,
  classes, glazes, `BakeTimer`) + `ui/projects/clay_ui.dart` `ClayPanel`,
  shown on pages wearing the clay/wheel theme (`showsClay`), above the
  blocks. Molding / Pottery switch = `clay.mode.<id>`. The bake timer
  ticks only while running and rings in-app only (no OS notification).
- Home tabs share one look: `TabTitle` (big title in Today's style) +
  `BigAddButton` (17 pt, "+ Task" `add-task`, "+ Appointment"
  `add-appointment`, "+ Hobby/Venture/Home & Life"). Today's title moved
  above + Task (key `section-today`, tap folds Today); Projects' kind is
  the title (`kind-<name>`, tap = switch); `_KindHeading` removed.
- Ready box: the "New since" line (`ready-summary-<id>`, "Read all") opens
  every change; `ready-less-<id>` folds it.
- How did it go, builds without cases: changes as a checklist
  (`bv-changes`), shared with the ready box's `ready.lines.<id>.<b>`.

## Build 253

- Test Run follows the project it's opened from: `IdeaEditor(run:)` /
  `IdeaEditor.forRun(run)` (project page chips and the Today card use it,
  not the shared `testrun.project` pref). Finish buttons say
  "For <app>: build N · its Claude chat" and "Next <app> build (N)".
- Other projects' ideas get Source `naSource` ('N/A') by default
  (`TestRun.ideaSection`).
- `sendToClaude`: a project with no known chat asks for its link once
  (`askProjectChat`, saved with `VibeSync.setSession`) instead of the
  share sheet. Reports name other projects with their repo (`reportApp`).
- Today card (`ui/projects/project_card_test_run.dart`): `CardTestRunChips`
  under a Vibe project's name (Idea, Bug, ideas count, 🚀 next build ·
  queued) and `CardNextBuildBox` (queued items, Send to <app> chat, Edit).

## Build 255

- Colors: the kinds (Hobby / Venture / Home & Life buttons and titles)
  stay green. New areas of every kind pick from `areaPicks` (13) plus a
  color wheel (`pickCustomColor`, key `color-wheel`). Projects in an area
  pick from `shadesOf(area.color)` (8, light → dark, the area's color at
  index 3; default index 1), also in the edit sheet (`shade-row`).
  Saving an area with a new color runs `followAreaColor`, which keeps each
  project's shade (`nearestShade`). Existing colors aren't changed.

## Build 257

- + menu (`showAddAnything` → `widgets/add_anything.dart` `showAddSheet`):
  add tiles two per row (Task, Project, Note, Habit, Goal, Plant, Test Run
  idea, Drafts; no Appointment, no search), then PINNED & MOST USED tool
  pills (`addPills`: pins `add.pins`, default shopping+food, then use
  counts `add.uses`, 6 in all). Hold a pill = pin/unpin; Edit pins sheet.
  ⠿ grip (`add-tools-grip`) drags the section above/below the list
  (`add.toolsFirst`).

## Build 259

- **Gaming page** (`ui/projects/gaming_ui.dart`, `core/gaming.dart`): any
  page wearing the Arcade theme (`PageMotif.pixels`, e.g. named Gaming /
  Games) shows `GamingPanel` above its blocks. Data = pref
  `gaming.<listId>` (`GamingData`: devices, games, transfers), memoized per
  saved value in `gamingOf`. Mode pref `gaming.mode.<id>` (emu / modern).
- Devices are shared by both modes (`Device.uses`), with vibe tags, specs
  from `deviceCatalog` (`lookupDevice`, aliases like "rp5"), `power`
  0–100. `tierFor(game, device)` grades S/A/B/C/✕ from power vs the
  system's / demand's need; your own grade and settings win.
- Pages: `gaming_game_page.dart` (gp.png style + Best way to play),
  `gaming_device_page.dart` (specs, storage, software with update badges,
  games, accessories, notes, Calm Companion pairing).
- Calm Companion (repo `jndafney-hash/calm-companion`, PROTOCOL.md v1):
  QR `calmcompanion://pair?…` → `CompanionLink`; `fetchCompanionReport`
  (`platform/companion_client.dart`) GETs `/v1/report` with the Bearer
  token over the LAN; `applyCompanionReport` maps it. Android allows
  cleartext HTTP for this (`res/xml/network_security_config.xml`); never
  log the token.
- Today: a gaming project card shows `GamingTodayStrip` (both modes'
  Playing now art). Project card icons now peek over the card's top edge
  (`_PeekTile`, user picked option B). Hobby sections fold (pref
  `home.fold.<areaId|0>`) to a row of project icons (`_FoldedProjects`).

## Build 261

- Hobby pages: `ui/projects/panel_home.dart`. `panelHome` = topmost list in
  the path wearing a panel motif (pixels, clay, wheel, printer, terrarium).
  The Gaming/Clay/Kit panel shows only there; child projects show
  `_PanelLink`. Data is saved per hobby (`gaming.<home>`, `clay.<home>`,
  `kit.<home>`); `panelJson` falls back to a child's older data.
- Today: a hobby that is its own panel home shows one `HobbyTodayCard`
  (`ui/home/hobby_today.dart`): animated motif (`ThemedHeader onPage`),
  3 stats, items moving, projects as icons, MiniDock. Due reminders hop
  (`_Bounce`, 3 hops then rest). Tap = hobby page.
- Shortcut dock (`ui/widgets/shortcut_dock.dart`, pref `proj.dock.<id>`,
  migrates `proj.apps.<id>`) on every project; MiniDock on Today cards.
- `core/hobby_kit.dart` + `ui/projects/hobby_kit_ui.dart`: shared engine
  for 3D printing and Plants. Themes `printer`, `terrarium`.
- Header animations play ~30 s, then rest; reduced motion = still.

## Build 263

- `ui/projects/vibe_hobby.dart`: a hobby with apps linked to GitHub
  (`isVibeHobby`) shows `VibeTodayCard` on Today: app row (`vibe-app-<id>`,
  light, spinning ring while building, waving ✋ on a question), tap = the
  app's info in the card (`vibe-details-<id>`: CardNextBuildBox +
  VibePanel dense), tap the open one again = its page. Needs-you apps
  open by themselves. The hobby page shows `VibeHobbyPanel` with
  Building / Testing (pref `vibe.mode.<id>`); tapping an app opens it.
- `CodeBackdrop` behind themed pages (`ThemedPage`): code typing for the
  code motif, drifting emoji for pixels/clay/wheel/printer/terrarium.
  30 s then rests; still with reduced motion.
- Notifications (`data/build_bells.dart`, `BuildBell.kt`): bells on builds
  (pref `vibe.bells`, mirrored to Android SharedPreferences; WorkManager
  checks public CI runs every 15 min while any are left). 🔔 per build in
  BuildsBox (`BuildBellButton`). `AppNotify` per app (pref
  `vibe.notify.<id>`): last (default on) = automatic bell on the newest
  planned/building build, each, ready, question, failed. Turning an
  automatic bell off is remembered (`vibe.bells.off`). Same notification
  id on both sides (Java String.hashCode).
- Plan editor (`ui/projects/plan_editor.dart`, pref `vibe.plan.<id>`):
  reorder / move / add / remove items of builds not started yet, at most
  5 a build by default (`planLimit`, pref `vibe.plan.max`, 1–12). Shown in Builds via `withPlan`; "Send to
  Claude" copies the new plan and opens the chat. Dropped once Claude's
  note is newer than the sent edit.
- **Planning rule:** at most 5 items per build in `.calm/status.json`
  `coming` (the user's limit).

## Build 278

- Companion on a hotspot: `reachCompanion` (companion_sync.dart) tries the
  saved address, else `findCompanion` (platform/companion_client.dart)
  knocks on the port across this phone's own private /24s
  (`companionScanHosts`, gaming.dart) and keeps a host only if the report
  accepts the token; the moved address is saved. Calm Companion build 3
  adds "Trust this network" (firewall rule for the phone only).

## Build 276

- Cyberpunk page themes `neon`, `synthwave`, `acid` (code motif) with
  `PageTheme.accent`/`accent2`: `ThemedPage.schemeFor` makes them
  primary/secondary (dark text on them). Picked per project in ⋯ › ✨
  Theme ideas (shows the accent dots). Render the user chose from:
  claude.ai artifact "Vibe Coding: cyberpunk color render".
- Builds box: a failed branch check with a newer main run is dropped
  (`buildsInFlight`, `vibeState` `superseded`). Failed = "Didn't finish",
  soft rose chip and bar.
- Vibe Today details (`_AppDetails`): the header row is the open target
  (`vibe-open-<id>`); the bell is a pill (`vibe-notify-<id>`) at the right.

## Build 273: starting fresh (after the data loss)

- `data/hobby_starter.dart` + `ui/home/hobby_starter_ui.dart`: "✨ Your
  hobbies, ready to go" below the areas on Projects › Hobbies; picks
  Gaming / Clay / 3D printing / Plants / Vibe Coding (names give the pages).
  Vibe Coding becomes `vibe.folder` and gathers linked apps; sync adds the
  rest. Hidden when none are missing or with ✕ (`hobby.starter.hide`).
- Water: `addWaterHabit` (habit_style.dart); "💧 Add the water card" chip in
  HabitStrip's no-habits row when there's no glass habit.
- Backups: daily (20 h gap, keep 7); `ui/settings/backup_ask.dart` asks
  once (`backup.asked`) to pick a folder.
- CI (build.yml, main only): x86_64 APK opened on an API 34 emulator before
  "Publish"; a crash on start fails the run and nothing is published.
- `isWaterHabit` (habit_style.dart): glass, or an amount habit named
  "water", gets the water card. Themed pages give sheets/dialogs/menus a
  solid color (`solid` in ThemedPage) so pale ink stays readable. Projects
  mode no longer adds its own Test Run link (it showed twice).
- Note: the crash fix shipped as build 271 (branch runs took 269/270).

## Build 271: crash on start fixed

- Builds 263-267 crashed before Flutter started: R8 stripped
  `WorkDatabase_Impl.<init>` (WorkManager, added for build bells), so
  androidx.startup's InitializationProvider threw. `android/app/proguard-rules.pro`
  keeps RoomDatabase subclasses, androidx.work.impl and workers.
- `.github/workflows/startup-check.yml` (working branches only, also on a
  change to `.calm/startup-check`): builds an x86_64 release APK, opens it on
  an API 34 emulator and prints the crash buffer in the job log. Run it after
  any Android dependency or manifest change. Artifacts can't be downloaded
  here; read the "Show crash" step in the job log.

## Build 267: Stores, box art, companion refresh

- `core/library.dart` (pure): `OwnedGame` (source:id, from = 'steam' /
  'xbox' / 'device:<id>'), `parseSteamOwned` (IPlayerService/GetOwnedGames),
  `parseXboxTitles` (OpenXBL titleHistory, games only), `ownedFromReport`,
  `mergeLibrary` (a source's new list replaces its old one), `libraryRows`
  (one row per `normTitle`), `importLibrary` (new → backlog with
  `Game.stores`/`art`/`steamId`; existing games only gain stores/art),
  `settleTransfers` (done once the title is installed on that device).
- `data/library_store.dart`: pref `gaming.library.<listId>` (+ `.at.<id>.<from>`);
  `syncSteam`, `syncXbox`, `fromReport`, `findArt` (Steam CDN
  library_600x900 by appid, else SteamGridDB autocomplete → grids 600x900),
  `fillArt` (≤ 40 at a time, one at a time). Keys: `SealedKey` in
  `platform/ai_key.dart` (prefs key.steam / key.openxbl / key.steamgriddb,
  sealed like AiKey), each sent only to its own host.
- `data/companion_sync.dart`: `applyReport` (device + library + transfers),
  `autoRefreshCompanions` (Gaming page open, ≤ every 30 min a device,
  unreachable skipped). `fetchReport` swappable in tests.
- `ui/projects/stores_screen.dart` (🏪 Stores, from the Backlog card):
  Steam / Xbox / "GOG, Epic and more" (Calm Companion build 2 reads GOG
  Galaxy's DB, Epic catcache, Heroic), library list with store pills, Add N
  to backlog, Box art, Remove keys. PlayStation: link it in GOG Galaxy, or by hand.
- `GameArt` draws `Game.art` over the colors (fades in, colors stay on error).
- Device tiles: orange ⬆N bubble when apps on it are flagged for update.

## Build 265

- ✨ Hint chat (`ui/projects/hint_chat_screen.dart`, `core/hint_chat.dart`,
  `data/hint_store.dart`): per game, pref `hints.<listId>.<gameId>` (newest
  30 turns; Claude's content blocks kept and sent back unchanged). Raw HTTP
  to api.anthropic.com/v1/messages (Dart has no official SDK):
  `claude-opus-5-6`, adaptive thinking, effort medium,
  `anthropic-version: 2026-10-21`, `fallbacks: "default"` +
  `anthropic-beta: server-side-fallback-2026-07-01`; `stop_reason: refusal`
  shows a gentle message. System prompt = game, store/console, device,
  progress, where you left off, saved tips; No spoilers by default (pref
  `hints.spoilers`). Quick asks (`hintQuick`) on the ✨ Stuck? card and above
  the box. Pictures: 📷 (`takePhoto`, camera app into files/hint_shots,
  asks CAMERA first since the manifest declares it) or 🖼️, shrunk natively
  (`shrinkImage`, long side ≤ 1568 px JPEG 85), sent as base64.
- API key (`platform/ai_key.dart`): user's own Anthropic key, sealed with an
  Android Keystore AES-256-GCM key (`SecretBox.kt`, channel
  `calm_tasks/files` seal/unseal); only the sealed text is in pref `ai.key`.
  If the phone can't seal, nothing is saved. Never log it.
- 💸 Wishlist (`ui/projects/wishlist_ui.dart`, `core/wishlist.dart`,
  `data/wishlist_store.dart`) on Modern mode: pref `wishlist.<listId>`.
  Prices from CheapShark (no key: Steam, GOG, Epic, Humble, Fanatical, GMG…;
  grey-market key sites aren't covered), one request at a time, every 6 h
  when shown or ↻. Notification once per drop (`notified`), at or under
  your 🎯 price or any sale. Steam import: `IWishlistService/GetWishlist`
  (public profile, SteamID64 in pref `gaming.steamid`). Bought it → backlog.
- Store sign-ins (GOG/Epic/Xbox/PS) moved to 267 pending the user's answer
  (no public library sign-in; proposal: read via Calm Companion + OpenXBL).

## Build 298

- Game shelf page (`ui/projects/shelf_page.dart`, `GameShelfPage`): every
  game from every device and store plus added Games/ROMs
  (`shelfLibrary`), same tiered `GameShelf` (device: null). Opening goes
  through `openShelfEntry` (also used by the device page).
- `ShelfStrip` at the bottom of `GamingRest`: covers drift by (~30 px/s,
  one controller, off under FLUTTER_TEST / reduce motion); tap opens the
  shelf page (key `shelf-strip`).
- Game page `game-play`: Now Playing ⇄ Back on shelf (status backlog).
- Device page look = the device's own era (`GamingLook.forEra`, `d.retro`),
  not the list's mode; `device-era` switches it with the backdrop wipe.

## Build 296

- Game shelf (was Library; `GameShelf` in ui/projects/game_shelf.dart)
  replaces `DeviceLibrary` on the device page. Media per game
  (`core/game_media.dart`): store games = cases (`caseBand` store color),
  ROMs = `mediaFor` cart / miniCart (handheld systems) / disc (CD systems).
  `isRetro`: ROM sources are Retro unless switched; switches in pref
  `shelf_era_<listId>` (long press) or `Game.emulated` (chip on the page).
  Keys `library-search`, `library-card-<title>`, `shelf-era-*` kept/added.
- Widgets in ui/projects/game_media.dart: cover art everywhere (Steam
  library_600x900), the disc prints the cover, `GameLogo` = Steam
  `logo.png` else styled title. Shelf item ↔ page share a Hero
  (`MediaInfo.tag`).
- Game page: device-page look (transparent bar, `GamingLook`, backdrop),
  `GameCaseHero`: case swings open, disc slides out and spins (25 s, then
  rests; tap replays); carts lift. Era chip `game-era`.
- Builds box: with nothing building, `ProjectBuildBar` shows above the
  planned rows again (plans used to replace it).

## Build 294

- Device pictures: "Find a photo online" now shows a grid to pick from
  (`DevicePhotos.findMany`: the Wikipedia article photo, then a Commons file
  search `commonsSearchUri` / `hitsFromCommonsSearch`: free licenses only, no
  logos/box art/SVG, best name match first; images only from
  upload.wikimedia.org). The automatic first lookup still uses `find`.
- Fallback "Search store photos" (`retailImageSearch`): opens Google Images
  in the browser, limited to Best Buy/Amazon/Walmart/Target/GameStop. The app
  fetches nothing from Google; you copy an image and "Paste a picture"
  (`pasteAndSave`, the `pasteImage` channel method).
- `DevicePhotoEditor` (ui/projects/device_photo_editor.dart): pinch/drag
  crop, turn, flip, reset; saved as a new PNG (`saveEdited`, no re-cut).
  Size slider = `Device.photoScale` ('pz', 0.7–1.8) scales the hero picture.

## Build 292

- Hobbies with their own Today card (hobby card or Vibe card) have no header
  row on Today any more (no name, fold arrow, + or ⋯): the card is the header.
  `_HobbyOptions` wraps the card: long press → New project
  (`hobby-opt-new`), Rename, Move up/down, Move to…, Delete. Projects without
  a card keep the header.
- New hobby asks only for the name (`_askNameAndColor(showColors: false)`);
  Home & Life and ventures still pick a color.
- Gaming looks sheet: Retro/Modern segments use Glow icons too.

## Build 290

- Gaming Today card (`ui/home/gaming_today.dart`, `GamingTodayCard`): plum→indigo
  gradient, Glow line icons, `_Chomper` strip (an original critter eats console
  silhouettes, 8 s loop; once under FLUTTER_TEST), Now Playing (Retro games
  first) and Devices sideways, PROJECTS, then the apps row
  (`ShortcutDock(onCard: true)`, phone apps via +). Every hobby Today card ends
  with that apps row.
- `ui/projects/glow_icons.dart`: `GlowIcon` / `GlowGlyph` (CustomPainter, no
  emoji). `GamingCard` shows `glyphForCard(id)` and `plainTitle(title)`.
- `Device.era` ('retro'|'modern'|'' = `guessRetro(name)`), `Device.retro`;
  switched on the device hero (`device-era`). Retro tiles: PressStart2P + warm
  edge; Modern: Manrope + cool glow.
- `Device.health` ('hl'): cc build 7's `health` report (temps, load, RAM free,
  uptime, battery cycles/percent, disks), shown by `DeviceHealthView`
  (section id `health`).
- Device page is full screen: transparent AppBar with no title,
  `BackdropPart.screen`, the hero has no box of its own.
- "Emulation" is "Retro" in visible text (the `useEmulation` key is unchanged).

## Build 288: subtle Gaming, no pinned top, mode motion

- `gamingSlivers` is one `SliverToBoxAdapter` (key `gaming-<id>`, rest in
  `gaming-rest-<id>`): the 282 pinned top made scrolling feel odd. Don't pin.
- Palettes: subtle tints only (Retro plum/clay/berry, Modern
  indigo/teal/midnight); patterns dots|off and grid|off. The user disliked
  the loud 282 schemes: keep it subtle.
- Page header: `_gameMode` in page_theme_ui maps the pixels theme to
  `pixels-warm` / `pixels-cool` by `gaming.mode.<id>`.
- Motion: mode-switch wipe is a soft stripe pass (Retro, `StepCurve`) or a
  light sweep (Modern); `_Landing` steps + 🪙 (Retro) or spring + shimmer
  (Modern); `_StartBadge` PRESS START / ● LIVE, 30 s then rests.

## Build 286: warm/cool Gaming look, device page sections

- Gaming look (`gaming_look.dart`): new default schemes `plum` (Retro, warm)
  and `indigo` (Modern, cool); Retro headings PressStart2P, Modern the app
  font; `GamingLook.radius` 10 / 24; `StepCurve` for Retro's 8-bit motion;
  pattern `dots` (Retro default). GamingCard is one bubbly card for both.
- `DeviceHero` takes the look's colors (`_Hue.from`).
- Device page (`gaming_device_page.dart` + `device_sections.dart`): sections
  in `Device.sectionOrder` ('so'), reorder sheet (`device-reorder-open`);
  Storage = `Device.drives` ('dr', from cc's storage list) else manual;
  Emulators / Gaming tools / Gaming platforms from `knownApps` /
  `appKindOf` (`AppIcon`: hop vs float, 30 s then rest); Library =
  `deviceLibrary` (marked games + LibraryStore owned with from = device id +
  reportedGames), search + source pills, 24 cards then "Show more".
- Today: "All tasks" on Today's row (Tasks mode). "Now Playing" label.
- Hobby headers: name (Title Case via `titleCase`, display only, +2 pt, same color) opens the page; round fold arrow right after it (`hobby-fold-<id>`); side chevron gone.

## Build 284: Playing now first, device photos on tiles

- `DeviceIcon` shows `Device.photo` when the file exists (tiles, strip).
- Gaming page: Playing now (horizontal 2:3 game cards, `_Landing`
  bounce for games new this run, `_AddPlayingCard` at the end) comes
  first in `GamingTop`, then Devices, then tabs. The hobby's "Projects in"
  chips and a green status pill are hidden there (`gamingHere`) unless it
  has projects / a status.

## Build 282: Gaming looks + pinned top

- `gaming_look.dart`: `GamingLook` (InheritedWidget: retro?, palette, pattern)
  from the Emulation/Modern tab. Retro schemes `retroPalettes` (prefs
  `gaming.retro`, patterns `gaming.retroPat`: scanlines/pixelRain/dither/off),
  HUD `hudPalettes` (`gaming.hud`, `gaming.hudPat`: grid/hex/circuit/off).
  `GamingBackdrop` paints the pattern (30 s loop, then rests) and wipes on
  change. `GamingLooksScreen` (palette button `gaming-hud-pick`) with preview.
- Project page uses `gamingSlivers`: `PinnedHeaderSliver` with `GamingTop`
  (Devices, Playing now, tabs; compact strip once scrolled) + `GamingRest`.
  `GamingPanel` (non-sliver) still exists for other hosts.
- Fonts: PressStart2P, ChakraPetch (OFL, assets/fonts).

## Build 280: device photos + bouncy device page
- `core/device_photo.dart` (pure): Wikipedia summary → picture only if it is
  on Wikimedia Commons (`/wikipedia/commons/`; `/wikipedia/en/` = fair use,
  skipped), description must read like a device; Commons extmetadata →
  credit "Artist · License" (NC refused).
- `platform/device_photo_fetch.dart` `DevicePhotos`: find / saveHit /
  pickAndSave; only the device name goes to Wikipedia, images only from
  upload.wikimedia.org. Cutout = ML Kit subject segmentation
  (`google_mlkit_subject_segmentation`, on-device; model via Play services,
  manifest `subject_segment`); failure keeps the uncut picture. Files in
  `<filesDir>/device_photos/<id>_<stamp>.png`. Swappable fns for tests.
- `Device.photo` ('ph') / `photoCredit` ('pc').
- `ui/projects/device_hero.dart` `DeviceHero`: dark radial card, pixels,
  wobbly blob, bob/tilt, elastic pop-ins, storage bar, jiggling updates;
  loop rests after 30 s, off with reduce motion. Auto lookup once per run
  per device (`DeviceHero.tried`). Tap picture: find / own / drawing.

## Build 300: wishlist card, page, release strip

- `core/wishlist.dart`: WishItem `link`/`platform`/`history`/`release`/
  `releaseDay`/`calendarTask`; `dealScore`, `topDeals`, `parseStoreLink`
  (Steam/GOG/Epic/Xbox/PlayStation/Nintendo/Humble), `parseRelease`,
  `parseSteamDetails`.
- `data/wishlist_store.dart`: price history, Steam appdetails for dates,
  `addLink`, `toCalendar` (task "🎮 X comes out", reminder 0), daily Steam
  re-sync (`steamSyncKey`).
- Gaming card (`WishlistCard`, wishlist_ui.dart): TOP 5 DEALS covers
  (`_DealTile`, key `wish-<id>`; cheapest five if nothing is on sale),
  COMING OUT `ReleaseDays` (wishlist_page.dart): horizontal ListView,
  3.3 cells across on a phone / folded, 7.3 when width ≥ 600, 60 days,
  keeps scrolling. `wish-open` → `WishlistPage`, `wish-calendar` →
  `ReleaseCalendarPage`. `addWish` sheet: paste button, a store link
  shows `wish-add-link`.
- Not yet (302): share from store apps (Android intent), store connect
  UI polish, price history chart.

## Build 302: the Game shelf as a bookcase

- `GameShelf` (game_shelf.dart): Games (cases) and ROMs (carts, discs)
  are switched, not stacked (`_roms`, keys `shelf-kind-games|roms`;
  LB/RB via a HardwareKeyboard handler). Sorted by `shelfLetter` (# then
  A–Z), laid out on full shelves (`_per` from the width), a yellow tab
  `shelf-letter-<L>` on the first of each letter. Chips `shelf-chip-<k>`:
  store (Games) or system (ROMs), by count.
- `fill: true` (GameShelfPage): header stays, `ListView.builder` with a
  fixed `itemExtent` (so A–Z can jump), the rail on the right: tall
  switch + `shelf-az` (tap/drag → `_jump`, bubble `shelf-bubble` 0.7 s,
  current letter follows the scroll). Device page card: flat switch, 10
  shelves, then "Show more".
- The All/Modern/Retro segment is gone (the switch replaces it); long
  press still switches one game between Retro and Modern.

## Build 304: shelf switch All / Games / ROMs

- `_Kind { all, games, roms }`, opens on All; switch is icons only
  (library / controller / disk GlowIcons, Tooltip + Semantics labels),
  keys `shelf-kind-all|games|roms`; RB/LB step through the three.
- One ScrollController per view (the outgoing shelf fades out on its own).
- Chips keys are `g:<source>` / `r:<system>`. In All, carts and discs
  stand at their own size (≤ 76) beside the cases.
- Shelf page header: title only (counts are in the line below).

## Build 306: bug reports and voice typing

- `ui/bugs/bug_report.dart`: `openBugReport(files, screen, projectId,
  asFeature)` sheet: app chip (Calm Tasks + vibe projects), build and
  screen chips, pictures (tap = mark up), note box (autofocus + big mic),
  Save to Test Run (`run.addIdea(bug: true)`, brief.files/now/areas) or
  Send to Claude (`sendIdeas`). Shared screenshots (`shared_images:`)
  open it; "It's a feature idea instead" → `shareToIdea`.
- `ui/bugs/markup.dart`: `markUp(path, note)` → new PNG in
  `testrun_files`; tools pen/highlight/arrow/circle/text/blur + undo,
  5 colors; one `MarkupPainter` draws screen and file. Talk bar types
  into the report's note.
- `ui/bugs/bug_button.dart`: floating 🐞 (`bug.button`, `bug.pos`), grabs
  `bugShotKey` (RepaintBoundary around the app, the bubble and Test Run
  player stay outside); `BugScreenObserver` names the top page from its
  widget type ("Gaming device page") or the tab.
- `ui/voice.dart`: `speech_to_text` (package added, Android's recognizer,
  `voice.local` = on-device first). `MicButton`, `micSuffix(context, c)`
  (null when `voice.on` is off), `joinSpoken`. Tests swap `voiceEngine`.
  Mics: quick add, task notes, habit/goal notes, appointments, shopping,
  food, Game shelf search, Hint chat, Test Run editors, sticky notes,
  note editor Dictate. Not in password/key/number fields.
- No audio is kept from voice typing (the recognizer has the mic).

## Build 310: Vibe Coding looks + wishlist sharing

- `ui/projects/vibe_look.dart`: `VibeStyle` terminal (default) / ide /
  classic, pref `vibe.style.<hobby id>` ('' = terminal). `VibeLook` =
  colors, fonts (JetBrainsMono, OFL, `assets/fonts/`), headings
  (`~/vibe-coding`, `const vibeCoding`), status lines and status colors;
  handed down by `VibeLookScope` (VibeTodayCard, VibeHobbyPanel). Every
  feature is the same in each look; only looks and words change.
- `pageThemeOf`: a page named for coding wears its hobby's look
  ('terminal' / 'ide' / 'code' = Classic PageThemes).
- Motion: `VibeMotion` (drifting code, scanlines, CRT sweep; IDE: brackets
  + purple glow; 30 s then rests), `BlinkCursor`, `StripeBar`,
  `VibeStatusIcon` (pulses while building). All still under FLUTTER_TEST
  and reduce motion.
- Glow glyphs: hammer, flask, question, failed, rocket, branch,
  terminal, code (`vibeGlyph` maps a status).
- Wishlist: text/plain SEND → `shared_text:` → `addSharedWish` (Gaming
  page with a wishlist, else first Gaming page: `wishlistHome`).
  `PriceHistory` step chart in the game sheet (`WishItem.history`).

## Build 308: devices redesign (with cc build 11)

- No Retro/Modern on devices: device page look is always Modern, the
  use/era chips, "What is it for?" and the Devices row dimming are gone
  (`Device.uses`/`era` stay in JSON, unused by the device UI). Update
  status chips and the device-page Game shelf section are gone too.
- `Device.nickname` (`nk`, `displayName`), ✎ chip under the name + menu.
- `ui/projects/device_tile.dart` `DeviceBubbleTile` (Today card + Gaming
  page): photo on blob, nickname, games/ROMs here (`gamesHereCount`),
  red updates count, cc dot (`deviceConnected` = seen < 1 h).
- cc report → `specFromReport` (family, maker+model, then a CPU only one
  catalog device has) re-picks the catalog entry; measured values win
  (`cleanCpu`, `cleanGpu`, `ramGbFromMb`, screen Hz, battery designWh),
  marked in `Device.measured` (green `CcBadge`); editing a spec adds it
  to `Device.typed` and cc leaves it alone. `installed` (title, source,
  id, size) and `romSets` from the report; `problems` shown on the
  companion card.
- Storage card = drives + `DeviceGamesHere` (split bar, biggest here,
  "See all N here" → `GameShelfPage(deviceId)`, "Full Game shelf").
  `deviceLibrary` = installed only, never every owned game.

## Build 312: device page storage + shelf, real app icons, cc logo (with cc build 12)

- `ui/projects/device_here.dart`: `CcLogo` (painted Calm Companion logo,
  green on / gray off, tap = tooltip bubble) replaces every "cc" text
  (device tile corner, hero `_ccPill` "Connected · 2 min ago" / "Paired ·
  offline", `CcBadge` spec tags, storage card header). `DeviceStorage`:
  free of total + one split bar (games/ROMs/other) + key (Apps = count),
  then one thin line per drive (`drive-N`). `DeviceShelfHere`: 3 shelves
  of installed games biggest first (`herePieces`, drive + size under each
  case), Games/ROMs switch (`here-games|roms`), "＋ N more" (`here-more`);
  a case opens `showHereGame` (size, drive, hours, other devices, Open
  game page); any other tap → `openShelfPage(deviceId:)`.
- Data: `ReportedGame.drive` (`driveOf(path, mounts)` from cc 12's game
  `path`), `driveLabel` (C:, SD card, Phone). `SoftwareItem.icon` (cc's
  base64 PNG, < 60 KB kept) + `where` (installed/start/store/folder/
  steam/android), `copyWith(update:)`. `AppIcon` draws the real icon
  (`appIconBytes`, cached decode).
- Bug report → "Open the chat": `Links.toPhotos(files)` (MediaStore,
  Pictures/Calm Tasks, API 29+, only the app's own files) so the
  screenshot is first in the chat's photo picker; a chat link can't carry
  files.

## Build 318

- Renders (`core/renders.dart` `VibeRender`, `ui/projects/render_review.dart`): `"renders"` in `.calm/status.json`, merged across every branch read (`VibeSync._takeRenders`, same ETag'd live checks: no extra calls). Saved per project in pref `vibe.renders.<id>` with your answer (`pk`/`nt`/`at`) and the picture file (`f`, FileVault `renders/`, fetched once from raw.githubusercontent, ≤ 2 MB, PNG/JPEG/WebP only, path must be `.calm/renders/<safe>.<ext>`). Gone from the note = closed (reopens if back).
- `VibeKind.render` (after question): blue ✋ (`renderColor`), questions now orange (`askColor`). `ProjectHand`, `RenderPeek` (project page + Today card), `RendersStrip` on Today → `RendersPage` (Waiting/Answered; also Settings › Vibe › Renders), `RenderReviewPage` (zoom, options A…, notes, Send = save, copy `answerText`, open the chat, `watchForAnswer(untilChange: false)`). New renders notify (per app's question setting).

- Game page: `GameEraSwitch` (Retro | Modern, keys `game-era-retro|modern`)
  sets `Game.emulated`; the page look is `GamingLook.forEra(retro:
  g.emulated)`. Shelf long press no longer switches (no-op);
  `infoFor` prefers the game's own `emulated` over old shelf overrides.
- `WishItem.art` (JSON `ar`): Steam `header_image` from appdetails (`steamPicture` keeps only https *.steamstatic.com); `CoverArt(fallback:)` tries it when the tall library picture fails (DLC, newer apps); refresh fetches it once for items missing it.
- `GamingLook.theme`: dark `bottomSheetTheme`/`dialogTheme` (panel2 over bg), list tile subtitles in `sub`, icons in `c`.
- `CardNextBuildBox(look:)`: on the Vibe coding card it uses the look's
  ink/text/sub colors on a darker panel (was dark blue on dark).

## Bug report # shortcuts (user's shorthand, build 320 bug report page)

Built-in shortcuts (the user can add more in the app; Send spells out each
one's meaning so every project's chat understands it):
- `#render`: make a mockup to review (in the app's Renders) before building.
- `#font`: I don't like the font choice. `#color`: I don't like this color decision.
- `#broken`: doesn't work at all. `#disappointed`: works, but not how I intended.
- `#collab`: I'm seeking ideas: show what's possible for what I describe,
  using what you know about me and my projects (answer with options /
  renders, don't just build).
- `#brainstorm` (build 344): something the user needs to think out and
  flesh out: add it to "Brainstorm" below, don't build it until talked
  through.
- Suggested (offered, user to confirm): `#space` wasted/cramped space,
  `#readable` hard to read, `#bubbly` make it more animated, `#hidden` hard
  to find (move it somewhere obvious), `#slow`, `#controller` (pad/touch on
  the Legion Go), `#fold` (folding phone layout), `#art` missing picture,
  `#keep` keep features/limits as they are, `#revert` bring the old one
  back, `#asap` do this first.

## Build 321

- Plan editor is easy to find: `EditPlanButton` (key `edit-plan-<id>`) on
  the Builds card header, hold a planned build row (`openPlanEditor(...,
  build:)` → `PlanEditor.focusBuild` scrolls there and glows 1.6 s), and
  "Edit build plan" in the project's ⋯ menu. A sent plan shows
  `plan-sent-<id>` ("waiting for Claude") and an outlined button.
- Bug report page (`ui/bugs/bug_page.dart`, key `bug-page`): `openBugReport`
  with a screenshot opens it (no screenshot = the old sheet). Mark up (an
  eager `_DrawPan` so drawing beats page scroll), pen colors (orange added)
  with meanings (pref `bug.meanings`, ARGB → text; asked the first time a
  color is used, `meaningPicks`), numbered by first use (`MarkupPainter
  labels`), note field (no mic), # shortcut chips (pref `bug.shortcuts`,
  `core/bug_shortcuts.dart`, defaults render/font/color/broken/disappointed;
  `BugShortcutsPage`). Send = save under Bug reports + `sendIdeas` (copy +
  open chat); `brief.now` = `bugReportText` (note, "Marks on the picture:
  1 red = …", "#tag = meaning" for each used).

## Build 324

- Render page (`render_review.dart`) wears the app's hobby Vibe look
  (`_look`: parent list's `vibe.style`, Terminal default) with
  `VibeMotion`, glow title `look.title`, `_SendButton`. ✎ Mark up loads
  the render into `MarkupController` and shows `MarkupBoard`
  (`ui/bugs/markup_board.dart`, shared with the bug page; palette from the
  look). # tags = `ShortcutChips` (bug_page.dart). Send adds
  `markLines` (marks + tag meanings) via `answerText(extra:)`, saves the
  marked PNG (`renders/marked-<id>.png`) and puts it first in Photos.
- Today hobby cards loop their motion: `ThemedHeader(loop: true)`,
  `VibeMotion(loop: true)` (Gaming's card already looped). Pages still
  rest after 30 s. Tickers stop when Today is covered or the app is away.
- Clay look picked (render r-clay-themes): **D · Craft mat**: green
  cutting-mat grid with ruler, paper cards with washi tape, CP/JetBrains
  labels, cutter-shape stamps; one Today card for Molding + Pottery with a
  switch (other mode as a small row). Coming in 326.

## Build 326

- **Clay Stash** (the user's name for it; "Clay Library" in renders):
  `core/clay_catalog.dart` (built-in brand › line › colors with close
  colors + `ClayFinish`; no brand has a color API, so it ships with the
  app) and `ClayStock` / `ClayData.library` / `primary` / `extraLines` in
  `core/clay.dart` (`clayBrands`, `clayLines`, `lineColors`, `clayColor`,
  `putStock` drops catalog colors you neither have nor want,
  `librarySummary`, `lowClay`). The old `stash` moves into brand
  `My clay` once (when `lib` isn't saved yet). `ClayPiece.colors` = keys
  `brand|line|name`.
- UI `ui/projects/clay_library.dart`: `ClayLibraryPage` (brand dropdown =
  `MenuAnchor`, picked over swipe tabs; line chips; I have / Low /
  Wishlist / Don't have + finish filters; with `pieceId` it picks a
  piece's colors), `openClayColor` sheet (count, low, wishlist, Compare
  prices → `SupplySearchScreen(query:)` in the project's Materials "Clay"
  field, Add to Shopping with `supplyRef`), `openPieceColors`, `ClayBall`
  (painted clay ball: highlight, fingerprint, finish, amber low ring,
  dashed red don't-have ring, ×N badge). Replaces the Clay stash card
  (`_Library` in clay_ui.dart); Today's Clay card counts its low colors.
- Decided: release calendar = B (week rows) + "Add to my calendar" (328);
  hobby cards render on hold; Craft mat keeps all its motion, plus the
  Clay Stash on the card and an animated clay buddy (render
  r-clay-buddy: frog, blob and snail all, taking random turns).

## Animations on projects (user's standing rule, build 357)

- Projects, their Today cards and every page inside them keep their
  animations running: no "plays 30 s, then rests" battery timers, no
  taking motion off in a redesign. Only the phone's Remove animations
  setting (`MediaQuery.disableAnimationsOf`) stills them, and tests
  (`FLUTTER_TEST`, so `pumpAndSettle` settles).
- If an animation ever looks like a real performance problem, flag it
  to the user first instead of removing it.
- Keep motion cheap: `RepaintBoundary` around painters, one controller
  per widget (tickers already pause off-screen).

## Build 385: the other hobby cards in the ring layout

- `HobbyTodayCard`'s generic path (yarn, Garden, plants, …) is a
  `ProjectRingCard` (prefix `hobby-ring`): rings = `childLists(area)`
  filled with tasks done, panel `_SubPanel` (next task, late, Open),
  `+ project` ring, the hobby's motif keeps playing as the background.
  Plain areas without a theme keep the project carousel.

## Build 383: battery always, Modeling Clay page, build plate everywhere

- `BatteryCellEmpty` (battery_cell.dart): dashed cell on the device page
  when there's no reading; unpaired taps scan the QR (`onPair`), paired
  taps Check now (`onCheck`). `_Hue` defaults in device_hero.dart were
  self-referencing (stack overflow outside the Gaming look): fixed.
- Clay: `PageTheme('clay')` is the green mat (label "Modeling clay"),
  Modak page title, squash-and-stretch balls in the header. Pottery is
  hidden (`potteryShown = false`; prefs and pieces kept). One-time
  `renameClayProjects` (main.dart, pref `clay.renamed383`): exact name
  "Clay Projects" → "Modeling Clay".
- 3D printing: `PageTheme('printer')` = plate colors (dark, orange
  accent), orange ChakraPetch title; `PrintIn` prints `PrintedPart`s in
  bottom-up in 12 layer steps once (fade with reduced motion).

## Build 381: every project card in the vibe-code layout (render r-cards-vibe-layout, approved)

- `ui/home/ring_card.dart`: `ProjectRingCard` (pop-out icon, bobs while
  `live`, squishes and opens the page; title, summary, rings ≤ 4 in a
  row else a scroller, tap = panel, second tap = open) + `RingCardLook`
  per theme. Text inside inherits the card's font (`DefaultTextStyle.merge`).
- Gaming (`gaming_today.dart`): ring per device = battery (dashed with no
  reading), panel = battery + games on it (`playingOn`) + open; no devices
  = ring per game. Fonts ChakraPetch + PressStart2P only.
- Modeling Clay (`clay_today.dart`): green mat, Modak title + Fredoka body
  (bundled, OFL), ring per piece, no Pottery switch on the card.
- 3D printing (`print_today.dart`): build plate, rings for prints then
  printers, panel = stages as layers + `PrinterDial` when linked.
- `test/build381_test.dart` checks no plain-font text on these cards.

## Build 374: builds at a glance (render r-builds-glance-2, approved)

- Front build: stage in words (`stateOf`: building now / being tested /
  starts next / planned) and "live ~<clock> · in N min" from the live bar
  or Claude's `eta` (`etaWait` parses "~1 h", "~1.5 h", "~40 min").
  Small rings show the live clock time. Today card (part all): front
  build, "// what's in <n>", then "// all builds on the way · tap one".
  Pop header: "<n> & <m> on the way" (`ringsOnTheWay`). History tab is
  the user's approved design: don't change it.

## Build 372: build tracking never goes stale (urgent)

- Cause: unauthenticated GitHub API = 60 calls/hour; live checks used
  them up and the runs list froze on its last answer.
- Status notes now always come from raw.githubusercontent.com (no hourly
  limit) in `liveCheck`; the API is kept for `actions/runs`.
- `VibeSync.runsAt(id)` (pref `vibe.runsAt.<id>`) = when runs were last
  read. Focus card shows "checked N s ago"; over 5 min stale it says so in
  yellow ("GitHub's hourly limit · add a key ›" opens Settings).
- BuildRings refreshes runs on open (if > 30 s old), then every 60 s
  with a build moving, else 3 min.
- The "Build N is out · you have M" row is gone: a `self-update-chip-<id>`
  ("⬇ get N") in the focus card chips instead (not with `glance`).
- Optional GitHub key: `SealedKey.github` (`key.github`), Settings ›
  Vibe code › GitHub key. Unsealed into `VibeSync.githubKey` in memory,
  sent as Bearer ONLY to api.github.com (never raw/github.com), never
  logged. Fine-grained, public repos read-only.

## Build 370: Current = builds on the way (urgent, render r-current-active)

- `focusRings` (build_rings.dart) lists only builds on the way: live runs
  plus Claude's `coming` (planned / queued / testing, `RingBuild.stage`,
  `eta`), soonest first; the newest released build only when nothing is
  on the way. Failed builds drop once a later one is out or on the way.
  Small rings show the wait (`build-ring-left-<id>-<n>`), a dashed ring
  for builds not on CI; the row (`// on the way · N builds`) shows only
  with 2+. A picked build that's out (bell notification) is added back.
  Past builds: History tab only. Don't bring them back to Current.
- Build 372 (user's rule): a finished build leaves Current and the Today
  card at once; nothing on the way = `build-none-<id>` "Nothing on the way
  right now" (no newest-done fallback, no bell re-add). History tab only.
- Today card pop-out (`VibeAppPop`) passes `glance: true`: no steps chip,
  steps list or self-update row; header says "N builds on the way".

## Build 370: send prints through the PC (cc 16)

- Print page `print-send-pc` (shown with a model file or a link) →
  `sendToPc(context, listId, p)` in print_ui.dart: picks a PC from
  `pairedPcs(store)` (every Gaming page's devices with a companion link),
  then `POST /v1/print/model?name=` (the file's bytes) or
  `POST /v1/print/link` (`{"url"}`) via `postCompanion`
  (companion_client.dart). 404 = cc older than 16. Success logs "🖥️ Sent
  to <PC>". `PcSend.post/read` swappable. Bambu Studio on the PC does the
  slicing and printing; nothing goes to a printer from the phone.

## Build 367: device page opens smoothly (urgent)

- `openDevice` pushes `deviceRoute` (`gaming_ui.dart`): a 320 ms
  rise-and-fade `PageRouteBuilder` instead of MaterialPageRoute's zoom.
- `DeviceHero` starts its intro, the pixel loop and the photo lookup only
  once the route's animation completes; the photo is decoded at screen
  width (`cacheWidth`) and its file is checked once per path, not every
  build. Test: build367_test.dart.

## Build 365: battery pill under the device name

- Today Gaming card device tiles (`device_tile.dart`): the `BatteryPill`
  sits under the name (the sub line drops to 1 line), never on the
  picture: "the device is front and center" (user). The ring stays.

## Build 363: 3D printing page, live printers, Filament Stash

- `core/print3d.dart` (pure): `PrintJob` (stages `printStages` idea →
  done, link/file/printer/spools/grams/minutes, photos per stage, log,
  `PrintFail`s), `Spool` (grams/full/lowAt), `PrinterInfo` (host must be
  `isLanHost`: 10/8, 172.16/12, 192.168/16; serial `isSerial`; the access
  code is never in this JSON), `PrintData` (pref `print.<listId>`),
  `moveStage`, `useFilament` (Done takes grams off evenly), `shortSpools`,
  `designLink`, `applyReport` (folds a Bambu report message, full or
  delta; tray_now 254/255 = none), `timeLeft`.
- `platform/bambu_lan.dart`: `PrinterLink.watch/release` (shared, closes
  when nobody watches), `PrinterLink.connector` swappable
  (`PrinterConnection`). MQTT over TLS to <host>:8883, user `bblp`,
  subscribe `device/<serial>/report`, one `pushall` request. Never any
  other command. Bambu's self-signed cert: SHA-256 pinned on first
  connect (`print.pin.<id>`), others refused. Code in
  `SealedKey(print.code.<id>)`, never logged. Package: `mqtt_client`
  (approved).
- `ui/projects/print_ui.dart`: `PrintPanel` (plate + tape + printed
  parts, `print-mode-prints|printer`), `PrinterDial` (ring + nozzle while
  printing; still in tests/reduced motion), queue `print-tile-<id>`,
  NEEDS YOU `print-short-*`/`print-low-*`, `FilamentStash`
  (`print-spool-tile-*`, `print-add-spool`, `print-type-*`), app tiles
  (Bambu Handy `bbl.intl.bambulab.com`, MakerWorld, Printables),
  `PrintPage` (`print-stage-<i>`, `print-photo`, `print-failed`,
  `print-used` snackbar), `openPrinterSetup`. Printer mode keeps the
  kit's maintenance/specs/parts cards (`HobbyKitPanel` with one mode =
  no mode switch). `printOf` reads the old kit `queue`/`filament` cards
  until the page is first saved (`fromKit`). Today card: `_print` in
  hobby_today.dart.
- Not yet (365): send to the printer through the PC (Calm Companion +
  Bambu Studio), MakerWorld/Printables downloads on the PC, ✨ photo →
  OpenSCAD model. Direct LAN printing stays off (needs Developer Mode).

## Build 361: Clay Stash shelf, true finishes, Match my block, scan

- `core/clay_stash.dart`: `hueGroup` (rack groups in `hueGroups`),
  `shelfStock`/`sortShelf` (`ShelfSort` color/az/have/low/want),
  `chartGhosts`, `shelfNeeds`, `shelfBrands`; barcodes `cleanCode`,
  `scanPacket`, `rememberPacket` (`ClayData.barcodes`, json `bc`: code →
  color key); `matchBlock(rgba, w, h)`: white balance from the paper
  around the edge, median of the middle 30 %, `speckled` when > 7 % of
  pixels are flecks. `ClayStock.matched` (`mt`) = color from your photo;
  `putStock` keeps matched colors.
- `ui/projects/clay_shelf.dart`: `ClayPacket` (band = `brandBand`, plain
  colors, no logos; key `clay-color-<name>` on a brand's shelf,
  `clay-shelf-<key>` on All), `ClayShelfRows` (peg rail, packets sway via
  the page's controller; still with reduced motion/tests), `ShelfPanel`,
  `ShelfGroupStart`, `paintClayFinish` (also used by `ClayBall`),
  `scanClayPackets` (`ClayScan.scan/choose` swappable), `matchClayBlock`
  (`ClayMatch.read` swappable), `chartColor`.
- `ClayLibraryPage` without a piece = the shelf (`_shelf`): All (if you
  own any clay) with sort chips `clay-sort-*` and the color rail
  `clay-rail-<group>`, brand tabs `clay-shelf-brand-<b>`, `clay-brand-menu`
  for other brands, line chips, finish chips on their own row, ghosts,
  `clay-shelf-shop`, FAB `clay-scan`. `ClayLibraryPage.chooseRoute` =
  "Which color is this?" (returns the key). With a piece it's the old
  picker. Color sheet: `clay-match`, `clay-match-reset`.
- Barcodes are never looked up online (no host approved): a new code
  asks for its color once.

## 3D printing approvals (Dec 25)

- The user approved: one printer status (MQTT) package, OpenSCAD on the
  PC (through Calm Companion), and makerworld.com / printables.com
  downloads on the PC. Not approved: Developer Mode / direct print,
  FTPS package, Python/Hunyuan3D on the PC.

## Build 359: ✨ Clay plans, shape drawings, from a picture, find pictures

- `core/clay_shapes.dart`: `ClayShape` (kind from `clayShapeKinds`: ball,
  oval, teardrop, snake, disc, cone, log, sheet, cube; color, x/y center
  and w/h in a unit square, rot) + `looseShapes` for parts without one.
  `ui/projects/clay_drawing.dart` `ClayDrawing` paints them as shaded
  clay (pops in once; still with reduced motion). `partShapes(d, part)`.
- Model: `ClayPart.drawing` (`dr`), `ClayStep.tip/roll/after`
  (`tp`/`ro`/`af`), `ClayPiece.blurb/techniques/finishedLook/found/
  planned` (`bl`/`tq`/`fl`/`fd`/`pl`), `ClayTechnique`, `FoundLink`
  (`safeLink`: https, no user info). `nearestClay(d, argb)`: owned color
  within ΔE 12, else the closest catalog/stash color.
- `core/clay_ai.dart`: `clayPlanRequest` (json_schema output, effort
  medium, ≤3 inspo pictures, stash color names; nothing else) →
  `parseClayPlan` → `applyPlan` (parts matched to the stash and redrawn
  in that color; steps with the same words keep ticks/photos; photo'd
  steps not in the plan stay). `clayFindRequest` uses web search and
  returns links only (`parseClayFind`); the app never downloads them.
  `basicTechniques(kind)` without a key.
- `data/clay_ai_store.dart` `ClayAi.plan/find`: your AiKey, only
  api.anthropic.com, through `HintStore.http` (tests swap it); continues
  `pause_turn` up to twice.
- UI: `ClayPlanCard` (`clay-plan`, confirm `clay-plan-ok`, busy
  `clay-plan-busy`) + `ClayTechniques` (`clay-tech-step-<i>` inserts
  before the first undone bake step) on the parts tab; part rows show
  `clay-part-drawing-<name>`. Steps tab current box: `clay-step-roll`,
  `clay-step-after`, `clay-step-tip`; `clay-buildup` strip.
  `ClayFindPictures` (`clay-inspo-find`, links `clay-found-<angle>-<i>`).
  `addClayPieceFromPicture` (board `clay-add-pic`, Today new ring hold)
  → front inspo, opens parts tab with `autoPlan` (only with a key).
  `showAiKeySheet` (hint_chat_screen.dart) for setting the key.
- Vibe code page (357): the project chips and On track pill are gone on
  `isVibeHobby` pages; New project is the ＋ ring (`vibe-new-project`)
  after the app rings (`VibeAppRow.onAdd`).

## Build 357: Vibe Code build view

- `BuildRings` (build_rings.dart) now: big focus ring (%, ✓ or ✕, breathing
  glow while building, chips `build-test-<id>` 🧪 test N and
  `build-steps-<id>` CI steps), then small progress rings with no number
  (`build-ring-<id>-<b>`, live + `focusRings` history, newest first), then
  what's new in the focused build (`build-ring-detail-<id>-<b>`, Test Run
  cases, `limit` + `build-ring-more-<id>`). Focus is shared per app
  (`buildFocusOf`). `part`: the app page shows `top` above the tabs and
  `news` in the Current tab; the Today pop-out and project cards
  (`CardBuildView`, vibe_panel.dart) show `all`, `dense`.
- Vibe apps have no StatusPill / HoldupBanner ("Waiting on me", "ready to
  test") on their page, project cards or Today; status text says
  "🧪 test N". Phone tabs (< 600 px wide) have icons over the names.

## Build 355: Clay pieces with photos, parts, mixing, tools; projects sideways

- `ClayPiece` (core/clay.dart) gained `kind` (`PieceKind` worryStone /
  head / full / other, json `kd`), `size`, `basedOn`, `inspo` (angle →
  photo path, `inspoAngles(kind)`), `parts` (`ClayPart` name, count,
  shape, size, `color` = stash key incl. catalog keys you don't own,
  `mix`), `tools` (`ClayTool` name, use, nice). `ClayStep.photos`,
  `ClayLogEntry.photo`. `ClayData.tools` = tools you own (json `tools`),
  remembered for every piece (`hasTool`, `missingTools`).
- `picture` = newest step photo, else inspo (front first), else null →
  `ClayPieceImage` (clay_piece_parts.dart) shows it on the cutout,
  polaroid and Today ring (decoded at shown size; emoji fallback).
- `pieceTemplate(kind)` / `withTemplate`: starter steps/parts/tools,
  filled only where empty. `addClayPiece` asks the kind (`pickPieceKind`,
  keys `clay-kind-<name>`); ⋮ `clay-piece-kind` changes it.
- `suggestMix(d, color)`: best 1–2 owned colors at ratios 1:1…3:1,
  pigment-like (weighted geometric mean of linear RGB), ΔE in Lab →
  match %, null under 55%. `storeName(c)` = "Sculpey Premo · Black".
- Piece page tabs: steps (oven/next stage + current step box
  `clay-photo-next` / `clay-step-done`, `clay-step-photo-<i>`) · inspo
  (`ClayInspoTab`, slots `clay-inspo-<angle>`, `clay-inspo-search` opens
  a Google image search in the browser, paste from clipboard) · parts
  (`ClayPartsTab`: `clay-part-<i>` tap = `pickClayColor` brand tabs,
  `clay-mix-<i>` use/buy, tools `clay-tool-<i>` tap = own it,
  `clay-tools-shop`) · clay · log. Pottery: steps, clay, log.
  `ClayPiecePage.route(…, tab:)`.
- Photos: `ClayPhotos.pick` (camera via HintStore.takePhoto, gallery,
  paste) → app folder `clay_photos` (in `FileVault.userFolders`, so
  backups carry them). Tests swap `ClayPhotos.pick`.
- Board Needs you: `clay-needs-mix-<id>` (partsToMix), `clay-needs-tool-<id>`.
- Clay Stash card (`_Library`, clay_ui.dart): named ClayBalls, brand tabs
  `clay-stash-brand-all|<brand>` (only brands you have; ★ primary first).
  Today stash row unchanged (circles). The stash page as a shelf
  (packets on hooks, pick B of r-clay-shelf-looks) + barcode scan is 357.
- Today Projects: `_ProjectCarousel` (home_screen.dart) = sideways row
  (`projects-scroll-<area>`, cards 84 % wide, one project = full width)
  + `projects-arrange-<area>` sheet (ReorderableListView, same manual
  order pref). The per-card drag bar is gone. Folded hobbies: one
  sideways row of icons.

## Build 353

- Clay redesign (render r-clay-redesign, user picked **2B · Mat board**;
  "slight edits later"). `ui/projects/clay_board.dart`: `clayTheme`,
  `clayPaperBox`, `ClayTape`, `ClayMatPainter` (still), `ClayMatBoard`
  (paper header + oven row, columns from `boardColumns` in core,
  `_Cutout` = LongPressDraggable, slides in when it changes column,
  `clay-next-<id>` moves one stage, Needs you = low clay), `ClayOvenDial`
  (ticks only while baking), `ClayPiecePage` (polaroid, `_Track` stage
  dots, tabs now/colors/steps/log), `addClayPiece`.
- `ClayPanel` sits on the mat; `_ClayCard`s are paper. The old `_Pieces`
  card is gone.
- `ClayPiece` gained `started` ('st'), `steps` (`ClayStep`, 'sp'), `log`
  (`ClayLogEntry`, 'lg'); `progress`, `boardColumnOf`, `stageColorOf`,
  `movePiece` (logs "Moved to X"), `updatePiece`.
- Today card (`clay_today.dart`): stats row and Moving along replaced by
  a status line, one `_PieceRing` per unfinished piece (`hobby-piece-<id>`,
  stage color, fill = progress), ＋ ring, and `_PiecePanel` for the tapped
  one (oven piece first): bar, next steps, Next / Open ›.
- Not yet (render ideas to talk over): photos tab, buddy cheering,
  renamed pottery stages.

## Build priority (user's standing rule, from build 346 on)

Every idea, bug and feature has one of three priorities:
- 🔴 **High** (red): ASAP, goes in the soonest available build, first.
- 🟡 **Medium** (yellow).
- ⚪ **None** (white): nice to have; squeeze it in when it's no hassle,
  otherwise it waits until we get around to it.

Order = priority first (red always before yellow, yellow before white),
then first come, first served within a priority (the order the requests
were made). The user can still drag to reorder; their order wins. When
planning builds (≤ 5 items each), fill them in that order. Priorities
set before this system are reset to none (white).

## Brainstorm (#brainstorm)

The user's Brainstorm list: things to think through together before
building (newest last; take one off once it's talked out and planned):
1. Bug report / features process (revamp).
2. Testing process (revamp).
3. Apply the Vibe Code revamp (Today card = glance, project page =
   overview, app page = detail, styles + themes) to the other projects:
   Clay (Crafty), Gaming (Arcade), etc., one at a time, render first.
4. Notifications (revamp).
5. Bring this Brainstorm list into the app itself (#collab: ideas first).

6. The + bubble/icon: the user doesn't like how it works now; flesh out
   what's wrong and a better way (render first).
7. Collaboration in the idea flow (#collab #render): "I know the
   problem but not the fix": describe the problem, Claude renders
   solution ideas (A/B/C) into the idea's Discussion log to pick from,
   mix or reject. Render r-problem-ideas. Approved ("Literally
   perfect"): shipped in build 351.

## Build 351 (render r-problem-ideas)

- `ideaKinds['problem']` = 🧩 Problem: I need ideas. `IdeaBrief.avoid`
  (`av`, Don't want / already tried), `ideas` (`ni`, how many), `now` =
  When it bugs you, `render` = "N ways to fix it". `_ideaBlock` asks for
  N ways as one render with options and `"idea": "<ref>"`.
- `stageOf`: a Problem is Discussion until picked (then kind = change).
  `stageLabel(..., renders:)`: not asked yet / waiting for ideas / ideas
  to pick.
- Add sheet: Problem swaps the fields, hides the render box, button
  "🧩 Ask Claude for ideas" → `askClaudeForIdeas` (markSent + log, then
  copy `ideaPrompt` and open the chat).
- Idea log: `_ProblemBox`; a waiting render with options gets
  `_QuickAnswer` (chips → Pick X / Mix X + Y, None of these, more =
  render page) → `answerFromLog`. `VibeRender.mix` (`mx`) / `none`
  (`no`), `chosen`, decision "Mixed B + A" / "None of these". Render
  page: ＋ Mix several, None of these.
- `logRenderDecision`: Problem + pick/mix → kind change, Must have =
  "B: <option>" lines; none → log "Asked Claude for new ideas".

## Build 349 (render r-ideas-fields-4)

- **Pen key** (`markup_board.dart`): `markMeanings` = `defaultMeanings`
  (red Remove / change this, green Keep / love this, orange Move it here,
  blue Question / not sure) until you edit (pref `bug.meanings`). Every
  pen shows with its meaning (`pen-key-<argb>`: picks it and renames);
  ＋ color (`pen-key-add`) adds one of `extraMarkColors` (pref
  `bug.colors`); Remove pen in its sheet. While drawing, the key replaces
  the numbered "What the colors mean" list.
- **Render feedback**: `VibeRender.good` / `bad` (`gd`/`bd`), 👍 / 👎 boxes
  (drafts) on the render page; `answerText` adds "👍 Good:" / "👎 Change:";
  `decision` is the one-line summary.
- **Renders ↔ ideas**: status-note renders may carry `"idea"` (the idea's
  `ref idea:…` from the sent text, or its title). `ideaForRender` uses
  it, else an idea title (6+ letters) inside the render's title/about.
  The idea log mixes in its renders (picture, ✋ waiting) and logs a
  `decision` line when you answer (`logRenderDecision`).
- **Plan it** (`showPlanIt`, `PlanItSheet`): Done when / Must have / Nice
  to have / Keep as is (`IdeaBrief.doneWhen/must/nice/keep`, `dw mh nh
  ka`), Which build (`planHint` by priority; next build = batch, or a
  coming build = `planFor`), Split it? (one idea per line, same meta,
  all planned). `_ideaBlock` now also sends kind, why, render wanted and
  the plan fields. The Ideas tab's "+ plan" stays a quick add.
- **Decisions**: `VibeSync.questionDecisions` (pref `vibe.decisions`,
  noted by `markAnswered`) + answered renders. `RendersPage(decisions:)`
  = "Renders · all apps" / "Decisions · all apps"; the Vibe Code page
  has a "Renders & decisions" bubble (`vibe-all-renders/decisions`).

## Build 347 (renders r-idea-steps, r-ideas-fields-4)

- **Idea priority** (`ItemMeta.level`, meta key `l`): 1 High, 3 Medium,
  null = 5 None. Separate from the old `priority` (`p`), so every idea's
  old priority reads as None (the reset). `ideaPriority(s)` returns the
  level; bugs are `s.bug` or old `p == 4` (`isBugIdea`). Pickers show
  `ideaLevels` / `ideaLevelName` for idea keys (`isIdeaKey`: has ':').
- **Order**: `ideaOrder` = priority, then `ideaSince` (first come, first
  served). `addToBatch` puts each key at `_slot` (after more important
  ones and older ones of its color); a level change re-slots it; drags
  (`setBatchOrder`) still win until then.
- **Discussion log** (pref `idea_log`, `logOf` / `logIdea`, ≤ 200 a
  idea): added, note (yours), changed (setMeta diffs, title), planned,
  sent, render. `stageOf`: Finished = a case with `idea` == key in a
  build (`finishedIn`); Planned = cart / planned / sent; Discussion = any
  note; else Idea.
- `IdeaBrief` gained `why` (w), `kind` (k: feature/change/bug/thought),
  `render` (r: what a requested render should show).
- `ui/projects/idea_flow.dart`: `showNewIdea` (Add an idea: app, title
  required, priority, section from `sectionOf(bugScreenName)`, kind,
  thought, why, #tags, screenshot, link, render request), `IdeaTrack`
  (4 dots), `showIdeaLog` (steps, priority, log with notes, 💬 Chat =
  copy idea + log and open the session, 📋 Plan it, Edit details).
- App page tabs: Current · Ideas (was Entries, index 1) · Planned (was
  Queue, index 2) · Tests · History. History: revert is a small ↻
  (`vibe-revert-<b>`) in the build's header; finished ideas show "✓ done".
- New idea is in the + menu (replaced "Test Run idea") and the bubble's
  hold menu (`bubble-idea`).

## Build 344

- Today Vibe card: icons centered in thin progress rings (`vibeRing`:
  blue building, ink = out/ready, amber = you, red failed; spins with no
  bar), faint `VibeRingKey`. One app is always picked (needs-you, else
  first): its icon is a tab (`look.pop`) joined to `VibeAppPop` (pops in,
  easeOutBack on scale only): that app's builds from Current
  (`_popBuilds`, ≤3; tap = `pickRingKey` + Current tab + open), what's in
  the moving one, its ShortcutDock, "Open <app> ›", CodeBackdrop behind.
  Stats row, NEEDS YOU list and the area dock are gone.
- Vibe Code page (`VibeHobbyPanel`): status line + cursor, 🎨 Themes,
  ring row + key on code, Needs you, Building now, Ready to test, Coming
  up, Just shipped (`justShipped`, opens History tab 4), Failed, Ideas
  inbox. No Building/Testing switch, Momentum or My apps.
- Themes: `core/vibe_palette.dart` (`VibePalette`, presets Matrix /
  Cyberpunk / Retro tech / Ice, `readable()` contrast fix, Messages API
  request with structured JSON, `parsePaletteReply`). Pref
  `vibe.palette.<hobby id>`; `vibeLookOf` and `pageThemeOf` apply it to
  the card, the page and every app page. `vibe_themes.dart`: sheet with
  the layout picker, swatches, "Describe a vibe" → `PaletteMaker` (AiKey,
  api.anthropic.com only, only the words go out), Apply / More like this;
  made ones kept in `vibe.palettes.mine.<id>` (6).
- Related: `RelatedCard(counts: true)` → `RelatedCounts` (chips per kind,
  zeros dimmed, one kind open at a time, ＋ kind, "Open all" = `allOfKind`)
  on the Vibe Code page and app pages. App pages drop the ShortcutDock;
  Current shows the key under the build rings.
- `#brainstorm` added to the bug report shortcuts' defaults.

## Build 342

- Current tab: `BuildRings` (`ui/projects/build_rings.dart`, render
  r-build-rings) replaces the Builds box + newest-builds changelog
  (`VibePanel(builds:)`). A ring per build on CI plus the newest finished
  one; tap = that build's CI steps (`VibeSync.runSteps`, GitHub
  `/actions/runs/<id>/jobs`, only for the picked ring, ≥ 90 s apart) and
  "What's in N" (its Test Run cases, else planned items, else commit title).
  `RunInfo.id` is now parsed and kept in the snapshot.
- 🔔 per building ring (`BuildBellButton`); bell notifications now carry
  `vibe_build:<repo>|<n>` (Dart + BuildBell.kt) and open the app page on
  Current with that ring picked (pref `vibe.ring.<id>`, read once).
  `vibe_fail` does the same.
- History tab (5th, `ui/projects/vibe_history.dart`, render r-build-history
  option C): `VibeSync.historyOf` (pref `vibe.history.<id>`, every finished
  main build, kept from each sync) + Test Run case builds, newest first,
  search, failed marked. Revert: typed build number confirms; sends
  `revertPrompt` (keep migrations/data) via `sendToClaude`, pref
  `vibe.revert.<id>` shows "Reverting to N…". Android can't downgrade, so a
  revert is a new build with the old code.
- `BuildChip` "▶ N" by the app's name on every tab (render r-build-bell;
  no running-build pill: the rings show that). Tap = History.

## Build 340

- **Battery page** (`ui/projects/battery_page.dart`, render r-battery-page):
  tapping the `BatteryCell` beside the device (Hero `battery-<id>`) pushes
  `BatteryPage.route`: big battery, % , time left / to full
  (`core/battery_history.dart` `batteryEta`: newest same-state stretch
  within 3 h, ≥ 5 min and ≥ 1 % moved), 6 h chart, stats, alerts. Polls
  `/v1/report` every 2 min while open (not in tests).
- **Retro** = `GamingLook.of(context)?.retro ?? device.retro`:
  `_PixelPainter` (4×N pixel blocks, white frame, pink shadow, scanlines,
  8-bit bolt), `retroBatteryColor`, pixel font. Modern = liquid cell.
- History: prefs `battery.hist.<deviceId>` (`data/battery_store.dart`),
  recorded by `applyReport`, merged with the background check's readings.
- **Alerts**: prefs `battery.alert.<deviceId>` (`BatteryAlert` low/level/
  full). `syncBatteryWatch` (also on every report, the address can move)
  sends host/port/token to `BatteryWatch.kt` (prefs `battery_watch`,
  WorkManager 15 min, LAN HTTP `/v1/report`, keeps 6 h of readings for the
  app). Low fires once per discharge (re-armed when charging or +5 %),
  full once at 100 % (re-armed under 95 %). Token never logged. Tapping
  opens the app (no deep link yet). In widget tests platform-channel
  futures never complete: don't await them in UI paths.

## Build 338

- **Device battery** (`ui/projects/battery_cell.dart`, render
  r-device-battery, user picked A): `batteryOf(device)` reads Calm
  Companion's `health` (`batteryPercent`, `charging`); stale = not
  connected in the last hour (`deviceConnected`). `BatteryCell` (glass
  cell, wave or pixel steps for `device.retro`, bubbles + ⚡ charging, red
  pulse < 20 %) sits beside the picture in `DeviceHero`. `BatteryRing` +
  `BatteryPill` on `DeviceBubbleTile` (Today card, device lists).
  Not yet: "full at / time left" (needs a few reports kept) and the
  low-battery notification.

## Build 336

- **Four tabs** on a vibe app's page (`ui/projects/vibe_tabs.dart`,
  render r-vibe-merge-v4; user's order Current · Queue · Entries · Tests;
  pref `vibe.tab.<listId>`), in the Vibe Coding hobby's look
  (`vibeLookFor`). Replaces VibePanel + ProjectTestRunCard and the pinned
  QuestionBox / RenderPeek on the page:
  - Current: "Decide now" (QuestionBox, RenderPeek; yellow count) then
    VibePanel (Builds box, ready, changelog). Claude's plan shows in the
    Builds box (edit = change it); no approve step (user's call pending).
  - Queue = the cart (`batchItems`; drag → `TestRun.setBatchOrder`,
    swipe → `dropFromBatch`, ✎ → IdeaEditor), later builds (`later`),
    send → TestRunScreen tab 0 (checkout).
  - Entries = unsent, untrashed, unplanned suggestions (`entriesOf`):
    search, All/Bugs/Ideas, sort, "+ queue" (`addToBatch`), New.
  - Tests: ProjectTestRunCard on top; by build/name/area, To test /
    Passed / Failed / All, fold (`setFolded('vt:<group>')`), tap →
    TestRunScreen tab 2 focus.
- **Live build numbers** (`liveNumbers` in core/build_progress.dart):
  each moving row in the Builds box shows %, "~N min left · done ~time",
  so-far time, `_LiveShine` sweep; ≥ 97 % = "Taking longer than usual".
  Header compacts under 430 px. GitHub is still polled every 90 s while
  something moves (not 20 s: the unauthenticated limit is 60/h).
- Notification taps set the tab (`setVibeTab`): tests → Tests, else Current.

## Build 334

- **+ bubble** (`ui/bugs/bug_button.dart`, still `BugButton`; render
  r-always-there, option C): tap = `showAddAnything`; hold = Today
  (`popUntil` first + `showRootTab(0)`), Report a bug (`bug-button`, grabs
  the screen) and up to 2 shortcuts (`bubble.shortcuts`, Tools ids) bloom
  out; drag to move (`bug.pos`); `editBubbleShortcuts` sheet also hides it
  (`bug.button`).
- **Notification links** (`data/notify_links.dart`, `ui/notify_open.dart`):
  `Notifications.post(open:)` → native `MainActivity.notifyOpen` (LaunchKey
  intent, `ACTION_OPEN_LINK`, regex-checked) → `_handleAction` →
  `openNotifyLink`. vibe_test → app page + TestRunScreen(tab 2, first case
  of that build); vibe_render → RenderReviewPage; vibe_fail/question → app
  page. The background build bell uses the same links. New notifications
  get a link too.
- Bug report page and markup board: light palette (`MarkupPalette.bug`,
  `glow: false`); ShortcutChips use `color:` (beats the chip theme).
- Render review: `VibeLook.readFont` (Manrope) for body text, chips and
  options; titles keep the look's head font.
- Vibe Coding merge (planned 336, renders r-vibe-merge-v2/-v3): app pages
  get Current · Queue · Entries · Tests in the Vibe look; renders,
  questions and plan approvals sit in Current › Decide now.

## Build 332

- **Vault** (`lib/core/vault.dart`, `data/vault_store.dart`,
  `platform/vault_key.dart`, `ui/vault/vault_screen.dart`, Tools › Vault):
  logins, API keys, cards, loyalty cards, secure notes, plus your locked
  notes. Pref `vault.v1`: a random 256-bit data key, wrapped by an
  Argon2id key from the master password (19 MiB, 2 passes), encrypts the
  items with AES-256-GCM (AAD `calm-vault-*-v1`). Nothing is plain text at
  rest; the password is never stored. Fingerprint unlock = the data key
  wrapped again by an Android Keystore key (`VaultKey.kt`, user auth
  required, invalidated by new fingerprints). 5 wrong tries → 30 s wait,
  doubling, capped at 1 h. Locks on leaving the app and after idle
  (`vault.autolock`, default 2 min). FLAG_SECURE while open
  (`SecureWindow`), the bug button takes no picture (`SecureWindow.on`),
  `NoTypingNet` keeps it out of Recently typed, no drafts. Copy uses a
  sensitive clip that clears after 30 s. Never log or sync vault data.
- **Jokes & Quotes** (`data/saved_lines.dart`, `ui/notes/jokes_quotes.dart`):
  pref `lines.saved`; first read migrates `DailyPicks.liked`. Save buttons:
  `SaveLineButton` on Today's joke/quote and the Goals quote. Pinned tile at
  the top of Notes; search finds them.
- **Hint chat screenshots:** the share sheet's "Ask for a game hint
  instead" → `shareToHint` game picker → hint chat with the images.
- **Page fields** (`ui/projects/page_sections.dart`): the Gaming page's
  own sections reorder/hide per mode (`sections.<listId>.<mode>`); the
  Fields sheet also adds general fields (Tasks, Notes, Files…) via
  `ensureBlock`. Projects already reorder/remove their fields.

## Build 330

- Never lose typing (user's request after losing a long note):
  - Item drafts (`Draft`, keep_place.dart): render answer notes + pick
    (`render.<listId>.<id>`, pick in pref `draft.<key>.pick`, silent
    restore), bug report page/sheet (`bug.page` / `bug.sheet`, with the
    "Pick up where you left off?" offer), hint chat (`hint.<list>.<game>`),
    build verdict notes (`verdict.<project>.<build>.<field>`). `sent()`
    on send so the next one starts blank.
  - Safety net: `ui/drafts/typing_watch.dart` (`TypingWatch`, started in
    `_ThemedAppState`) follows the focused EditableText and keeps 20+
    characters in `data/typing_net.dart` (pref `typing_net`, 7 days, 30
    entries; 1 s after typing, on blur, on app pause; skips obscureText,
    readOnly, number/phone/password keyboards). Drafts screen ›
    "Recently typed" (Copy / delete / Clear all). Under FLUTTER_TEST it
    keeps on blur only (no timers).
  - test/build330_test.dart fails if a `lib/ui` file with a multi-line
    box (`maxLines: null` / `minLines:`) has no Draft and no reason in
    `_noDraft`.
- Device setup (cc 15 `companion`): `CompanionSetup` on `Device.setup`
  (json `cs`), `checks()` → `_AllSet` box on the Calm Companion card
  (`companion-all-set`): up to date, updates itself, background, ROM
  folders; each failing one says how to fix it.
- "+ App" on a paired device: `ui/projects/app_picker.dart` (`AppPicker`,
  `fetchDeviceApps` swappable) over `GET /v1/apps`
  (`fetchCompanionApps`, `fetchCompanion(link, path)`); search, icons, ✓
  for ones you have, "Type a name instead" (pops `SoftwareItem('')`).
- Storage: `uniqueDrives`/`uniqueStorage` drop Android's second "Phone"
  (/data + /storage/emulated/0) and same-size twins, in reports and in
  saved devices (fromJson).
- Prices: `clayPriceGuide` (typical block price + oz per line) →
  `EstimateTag` (amber, "~ … · estimate", tap for why) on a clay color's
  sheet. Supply search: `perOunce` from the size in the title
  (`ouncesIn`), "No price" for listings without one, and a note when the
  saved answer (`PriceSearch.savedAt`) is a day or more old.
- Still on hold (user's map review): Test Run/Bug reports → Vibe Coding
  merge, bug batches + contact sheet, reorder/delete build lists.

## Build 328

- Clay Today card = `ui/home/clay_today.dart` (`ClayTodayCard`, Craft mat
  look): `_MatPainter` grid + ruler + sweeping light, paper card with
  washi tape, `ClayBuddyStage` on top, stash balls hop (low pulse),
  Molding / Pottery switch on the card (`clay-today-mode-*`). One 6 s
  controller; runs once under `flutter test`, still with reduce motion.
- `ui/projects/clay_buddy.dart`: frog / pink blob / snail, drawn in code,
  stop-motion steps (8 fps) with "boil"; a new buddy each loop, never the
  same twice (user's pick: "all of the above randomized"). Also on the
  Clay page (`clay-page-mat`).
- Bake timer notification: `saveClay` calls `Notifications.bake` when the
  bake changes; Android `Bake.kt` (ongoing countdown + "Out of the oven"
  alarm via `BakeReceiver`), like Focus.
- Release calendar Month view = week rows (pick B): day pills, day cards
  (≤ 3 games visible, scroll inside), `_CalAdd` ＋ → `WishlistStore.toCalendar`.
- Renders › Answered › Republish (#top request): `VibeRender.reopen()` + `reopened` (json `ro`) keeps it under Waiting even after the status note drops it; answering clears it.
- Moved to 330: device setup status, "+ App" picker. Bug batches render
  (r-bug-batches-clean): picked A, one contact sheet. Number by REPORT (1, 2, 3…; 2a/2b for more pictures); a report with no picture keeps its number and says "no picture" in the text.
