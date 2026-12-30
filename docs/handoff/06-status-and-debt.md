# 6. Status: unfinished work, known bugs, limits, technical debt, outstanding tasks

## 6.1 Partly working (works, with limits)

| Feature | Limit | Why |
|---|---|---|
| Package tracking | Live status only with the user's UPS/FedEx keys; Ship24 needs a paid plan; other carriers are set by hand | Carrier APIs need accounts; Ship24's free tier has no API (the user checked) |
| Walmart cart | Only items linked to a Walmart product; it opens a cart link | Walmart has no cart API |
| Money | Bank sync needs the user's own Plaid Cloudflare Worker (`server/plaid-worker/SETUP.md`); credit scores are typed in | Plaid secrets must never be on the phone; no credit-score API for personal apps |
| Food search | USDA falls back to `DEMO_KEY` (low rate limit) without the user's key | |
| Price search | Needs a Serper or SerpApi key; quota tracked | |
| Game libraries, box art | Need Steam / OpenXBL / SteamGridDB keys | |
| ✨ features (hints, Clay plans) | Need the user's Anthropic key; without one, Clay shows built-in basics | |
| Device battery | Needs Calm Companion paired; **this phone's own battery is not read** (no native hook yet) | |
| Bambu live status | Needs the LAN access code; read-only by design | Direct printing was not approved |
| Vibe Code sync | 60 GitHub checks an hour without the optional key | GitHub's unauthenticated limit |
| Calm Companion handheld script | Experimental (busybox shell) | Custom firmware varies |

## 6.2 Unfinished or hidden

| Item | State | Notes |
|---|---|---|
| **Picture search** for devices and clay pieces (planned build 387) | Not started in code | The user picked **C**: a search page inside the app, which needs a new package (`webview_flutter`). Gaming note on render `r-gaming-device-pics`: "I don't want iconography, I want the image of the real device." |
| **Sculpt** (planned build 389): photo → printable model, angles from a video or 3D file, draw missing angles | Not started | Open question to the user: which GPU the PC has. Python/Hunyuan3D on the PC was **not approved**; OpenSCAD on the PC was. |
| Pottery mode | Hidden (`potteryShown = false` in `page_theme_ui.dart`) | The user doesn't do pottery yet. Code and data are kept. |
| Plain (non-hobby) area cards on Today | Still the older project carousel (`_ProjectCarousel` in `home_screen.dart`) | Only hobby areas got the ring layout (builds 381, 385) |
| Sync and other platforms (iOS, desktop, web) | Never started | Needs an online service; was always "decide with the user" |
| Brainstorm list (`CLAUDE.md` › Brainstorm), items 1-6 | Not built, by design | Bug report/feature process revamp; testing process revamp; Vibe Code revamp for the other hobbies (partly done in 381/385); notifications revamp; Brainstorm in the app; the + bubble redesign |

The last approved renders before the stop (2026-12-30):
- `r-modeling-clay`: font A, Modak. Shipped in builds 381 and 383.
- `r-gaming-device-pics`: yes. The battery part shipped in 383; the picture search part is not built.
- `r-print-throughout`: yes ("I love this"). Shipped in 383.
- `r-picture-search`: C. Not built.

## 6.3 Known bugs and incidents

None open in the repository at the checkpoint: all 618 tests pass, analyze is
clean, and builds 381, 383 and 385 passed CI and the emulator start-up
check. **The user's own bug reports and Test Run results live only on the
phone** and couldn't be read here. Check them in the app (Settings ›
Test Run, the Bug report page) before closing this list.

History worth knowing:
- **Builds 263-267 crashed on start.** R8 stripped WorkManager's
  `WorkDatabase_Impl`. Fixed in 271 with keep rules in
  `android/app/proguard-rules.pro`. CI now opens every main build on an
  emulator before publishing.
- **Data loss before build 273.** The user's data was lost ("starting
  fresh"); the cause isn't recorded in the repo. Since then: daily
  automatic backups (keeps 7) and a one-time prompt to choose a backup
  folder. The visible git history also starts 2026-12-21.
- **Two chats shipping to `main` at once** (2026-12-26): another chat
  shipped builds 376 and 380 while this one was working, so this chat's
  builds were renumbered to 381/383. Nothing was lost (merged).
- **DeviceHero stack overflow** (self-referencing color defaults), found by
  tests and fixed before build 383 shipped.

## 6.4 Limitations by design

- Android only. The widgets, alarms, keystore and backups are Kotlin.
- No cloud sync, accounts, analytics or crash reporting. Everything is on the phone.
- **The repo must stay public**: in-app updates download from the public `latest` release without logging in.
- Only one APK is kept (the `latest` release is overwritten), so older builds can't be downloaded. CI artifacts expire after 90 days (GitHub default; run 385's expires 2027-03-26).
- Single-process SQLite shared with the widgets; no SQL foreign keys.

## 6.5 Technical debt

1. **Feature data as JSON blobs in prefs.** Gaming, clay, prints, vibe,
   shopping, money and more are each one JSON string under a
   `settings` key. Each save rewrites the whole blob, there are no
   queries, the schema lives only in `fromJson`, and data is split
   between tables (the old core) and prefs (everything since ~build 100).
2. **Very large files.** `test_run_screen.dart` (3,316 lines),
   `home_screen.dart` (2,934), `print_ui.dart` (2,556), `core/gaming.dart`
   (2,040), `vibe_hobby.dart`, `project_extras_ui.dart`,
   `test_run_home.dart`, `project_screen.dart`, `task_store.dart`
   (1,715). `TaskStore` is a god object holding all state.
3. **Logic duplicated in Dart and Kotlin.** Habit `dueOn`, date maths,
   reminder times and the "finish a task finishes its subtasks" rule are
   repeated in `Habits.kt` / `Dates.kt` / `WidgetDb.kt` because widgets
   read the database directly.
4. **Organization by build, not by feature.** Tests are named
   `test/buildNNN_test.dart` (108 of the 168 test files), comments say
   "Build 3xx: …", and `CLAUDE.md` is a 2,787-line build log rather than a
   structured spec. This is the "isn't organized well" problem behind the
   v1.0 restart.
5. **Hobby features grew one at a time.** Gaming, Clay, 3D printing and
   Vibe Code each have their own models, pages and Today card. The shared
   pieces (`hobby_kit`, `ProjectRingCard`, `PageTheme`) came later, and
   only part of each hobby uses them. Hobby pages are recognized by
   **name** (`themeForName`: "Clay" → clay), which is fragile.
6. **Test-mode branches in widgets.** Infinite animations check
   `FLUTTER_TEST`; some flows have static "swap in tests" hooks rather than
   injected services.
7. **CI numbering.** `main` and the working branch share one run counter,
   so each shipped change uses up two build numbers.
8. **Pinned toolchain.** Flutter 3.50.3 with the split-out `material_ui`
   package; flutter_quill, pdfrx, mobile_scanner, plaid_flutter and
   ML Kit are heavy native dependencies (APK ~43 MB).
9. **Stale task list.** Old in-session task entries (e.g. "Build 127
   batch", "Vault") still show as pending, but the features shipped. Trust
   the code and `CLAUDE.md`, not that list.

## 6.6 Outstanding development tasks at the stop

Not done; they're listed for v1.0 planning. Nothing here should be built
into the prototype.
1. Picture search inside the app (option C), with real device photos, for devices and clay pieces.
2. Sculpt (photo → printable model) after the GPU answer.
3. Plain area cards in the ring layout.
4. Reading this phone's own battery for the Gaming device list.
5. Brainstorm items 1-6.
6. Pottery mode back when the user wants it.
