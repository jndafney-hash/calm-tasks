# 2. Architecture and technology stack

## Stack

| Layer | Choice |
|---|---|
| Language / UI | Dart 3 (SDK `^3.14.3`), Flutter **3.50.3** stable (pinned in CI). Material comes from the separate `material_ui` package (this Flutter version split Material out of the SDK): import `package:material_ui/material_ui.dart`. |
| Platform | **Android only** (app id `com.calmtasks.calm_tasks`, minSdk 25, arm64 release APK). No `ios/`, `web/` or desktop folders exist. |
| Native | Kotlin in `android/app/src/main/kotlin/com/calmtasks/calm_tasks/` (28 files): widgets, alarms, backups, keystore, WorkManager background checks. AndroidX core-ktx 1.15, appcompat 1.7, work-runtime-ktx 2.10. |
| Storage | SQLite through `sqflite` (one file, `calm_tasks.db`, schema v11) + a `settings(key, value)` table holding JSON "prefs" + app-private files. No cloud sync. |
| Network | `dart:io` `HttpClient` wrappers (`platform/web_json.dart`, `parcel_tracker.dart`, `vibe_sync.dart`…); no http package. |
| Crypto | `cryptography` (AES-GCM, PBKDF2, Argon2id), `crypto` (SHA-256 for updates), Android Keystore via Kotlin. |
| CI / releases | GitHub Actions (`.github/workflows/build.yml`): analyze → test → signed APK → emulator start-up check → publish to the `latest` release (main only). |
| Companion | Calm Companion, separate Flutter app (Windows / Linux / Android), LAN HTTP server, `qr_flutter`, `gamepads`, `path_provider`. |
| Optional server | `server/plaid-worker/` Cloudflare Worker (JavaScript) the user hosts for Plaid bank sync. |

## Layers

Dependencies point **down only**:

```
ui/  ──►  data/  ──►  core/
 │          │
 └──►  platform/  (talks to Android over MethodChannels, and to the web)
```

- **`core/`** (61 files): pure Dart, **no Flutter imports**. Models, rules,
  parsers, maths: dates, task trees, habits, repeats, smart add, tags,
  nutrition, gaming, clay, 3D printing, vibe/CI parsing, vault format.
  Nearly all of it is unit-tested.
- **`data/`** (31 files): state and persistence. `TaskStore`
  (`ChangeNotifier`) holds **all** lists, tasks, notes, habits and prefs in
  memory and writes through to `TaskRepository`
  (`SqliteTaskRepository`, or `MemoryTaskRepository` in tests). Feature
  stores (`NutritionStore.of(store)`, `VibeSync.of(store)`,
  `WeatherService.of(store)`…) hang off the one `TaskStore` and keep their
  data in its prefs. There are 15 `ChangeNotifier`s in all.
- **`platform/`** (24 files): the outside world. Android channels, HTTP
  calls, the file vault, keys. Each call is wrapped so it never throws into
  the UI. Most expose a swappable static function so tests can fake them.
- **`ui/`** (198 files): screens and widgets. `StoreScope` (an
  `InheritedNotifier`) gives every widget the store; `UpdateScope` gives
  the updater.

## Start-up (`lib/main.dart`)

1. In release builds, `debugPrint` is silenced, so nothing goes to the shared log.
2. `pdfrx` starts up for the PDF viewer.
3. `SqliteTaskRepository.open()` runs migrations. If a backup was just restored, it rewrites the file paths in the database to this phone's files folder.
4. `TaskStore(repo, onChanged: widgets.refresh)` loads everything into memory, seeding sample data on a first run. Then the one-time migrations run (for example `renameClayProjects`).
5. The habit icon code points are saved for the native Habits widget.
6. `runApp(CalmTasksApp)` starts the app. Then: update check, automatic backup, and tidying of unused note files and attachments.

`RootShell` (`lib/app.dart`) reloads from the database on resume, because a
widget may have ticked tasks off while the app was closed. On resume it also
refreshes weather, parcels and Vibe sync, and catches up the focus timer.

## Android side

| Channel (`calm_tasks/…`) | Purpose |
|---|---|
| `widget` | Refresh widgets, launch actions (quick add, open task, calendar day, habits, food…) |
| `update` | Open the installer for a downloaded APK through the FileProvider |
| `files` | Copy files in, open, share, pick contacts and images, paste images, the file vault |
| `notifications` | Permission state, notification links |
| `links` | Dial, text, mail, web, map intents |
| `backup` | Android Save/Open screens, the folder tree for automatic backups |
| `focus` | Ongoing focus notification and its "done" alarm |
| `location` | One coarse location fix for weather |

Other native pieces:
- **Widgets read the app's SQLite file directly** (`WidgetDb.kt`). Their colors come from `widget_style`, which Dart computes.
- **Alarms and receivers:** `Reminders.kt` and `ReminderReceiver.kt`; `SystemReceiver.kt` for boot, update and clock changes; `MidnightReceiver`.
- **WorkManager jobs:** `BuildBell.kt` (CI build finished) and `BatteryWatch.kt` (device battery alerts).
- **Keystore:** `SecretBox.kt` (sealed keys) and `VaultKey.kt` (Vault fingerprint unlock).
- **Other:** `Bake.kt` (clay bake timer) and `Apps.kt` (installed apps and their icons).
- **R8 rules** in `android/app/proguard-rules.pro` keep WorkManager's Room classes, after builds 263-267 crashed on start without them.

## Design system in code

- **Colors:** `core/theme_palette.dart`. `Palette` is worked out from a
  `ThemePreset` (hue + saturation) that rotates the "Ocean" blues.
  `ui/theme.dart` `buildTheme(...)` makes the `ColorScheme`. Widgets use
  `scheme.*` and `doneColor` / `overdueColor`, not fixed colors.
- **Fonts (bundled, OFL):**
  - Inter (body) and Manrope (headings).
  - JetBrainsMono (code look).
  - PressStart2P and ChakraPetch (Gaming).
  - Modak and Fredoka (Modeling Clay).
- **Cards and motion:**
  - `BubbleCard` / `BubbleIcon` (tint wash, shine, colored shadow) are the card style everywhere.
  - `Bouncy` (squish and wobble), `PopIn`, and `CheckCircle` with a dot burst.
  - Hobby pages wear `PageTheme`s with animated headers (`ThemedHeader`, `CodeBackdrop`).
  - Since build 381, every hobby card on Today is a `ProjectRingCard`.
- **Copy rules:** American English, plain words, no emoji in the core
  task UI (hobby pages use some), and touch targets ≥ 44 px.

## Calm Companion (cc) architecture, briefly

`lib/core` (report, pairing, VDF parser, settings) → `lib/collect` (one
collector per OS, read-only) → `lib/server` (`HttpServer` on the LAN:
`/v1/hello`, `/v1/report`, plus print-helper routes) → `lib/ui/home.dart`
(one screen). `PROTOCOL.md` is the contract, and Calm Tasks keeps a copy:
change both together and bump `protocol`. Details are in that repo's
`CLAUDE.md`.
