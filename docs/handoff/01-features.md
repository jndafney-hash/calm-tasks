# 1. Feature inventory

Status key:
- ✅ **Working**: built, covered by tests, shipped, and no open complaint in the repo or chat.
- 🟡 **Partly working**: works but needs setup only the user can do, is limited by an outside service, or has a known gap.
- 🔴 **Unfinished**: planned or started but not shipped, or hidden.

"Shipped in" is the build where it first appeared. Later builds often
changed it; the details are in `CLAUDE.md` under each build number.
Android only: there are no iOS, desktop or web builds (see 06).

## Navigation shell

| Feature | Status | Where |
|---|---|---|
| Bottom bar: Home (Today) · Tools · **+** · your shortcut slot · Settings (build 179) | ✅ | `lib/app.dart` (`RootShell`, IndexedStack) |
| **+** "Add anything" menu grouped Plan / Life / Get / Make; hold = add to the current view | ✅ | `ui/widgets/add_anything.dart`, `add_menu.dart` |
| Shortcut slot on the bar (any tool, project or list; hold to change) | ✅ | pref `bar_slot`, `ui/hub/tools_hub.dart` |
| Search on every main screen (tasks, notes, fields, #tags) | ✅ | `ui/search/search_screen.dart` |
| Tools page (every tool, live badges, how each shows on Home: pill / card / off) | ✅ | `ui/hub/` |
| Opening from widgets/notifications with a per-install launch key | ✅ | `MainActivity.kt` (`LaunchKey`), `ui/notify_open.dart` |

## Tasks, lists and projects (the original core)

| Feature | Status | Where |
|---|---|---|
| Lists nested to any depth; kinds list / folder / project / section; archive | ✅ | `core/models.dart`, `core/task_logic.dart`, `ui/lists/` |
| Tasks with subtasks to any depth, notes, priority, due date and time, several reminders | ✅ | `data/task_store.dart`, `ui/task/` |
| Task detail fields: phone, email, website, address, custom (tap to dial, mail, map) | ✅ | `core/task_fields.dart`, `ui/task/task_fields_card.dart` |
| Repeating tasks (rolls to the next date, keeps a done copy, Undo) | ✅ | `core/repeat.dart` |
| Smart quick add ("pay rent every 1st 9am", US m/d dates), highlighted as you type | ✅ | `core/smart_add.dart`, `ui/widgets/quick_add_sheet.dart` |
| #hashtags read from any text (never stored), tag pages, tag colors | ✅ | `core/tags.dart`, `ui/tags/` |
| Today, Tasks mode: Overdue / Today / Tomorrow / Upcoming / Anytime (grouped by project) | ✅ | `ui/home/home_screen.dart` |
| Today, Projects mode: a card per area; hobby areas get themed ring cards (builds 381, 385) | ✅ | `ui/home/ring_card.dart`, `hobby_today.dart`, `gaming_today.dart`, `clay_today.dart`, `print_today.dart` |
| Today, Appointments tab (ordinary tasks in an "Appointments" list; place search, saved places) | ✅ | `ui/appointments/`, `ui/places/`, `platform/place_search.dart` |
| Project page = blocks you pick and order (task lists, shopping lists, notes, files, supplies) | ✅ | `core/blocks.dart`, `ui/projects/project_screen.dart` |
| Project files and photos (also on single tasks), notes, research links | ✅ | `platform/file_vault.dart`, `data/project_extras.dart` |
| Project supplies: Materials / Tools / Furniture / Equipment with price compare | 🟡 prices need the user's Serper or SerpApi key | `core/supplies.dart`, `platform/price_search.dart` |
| Project board view, project logo/icon, page themes per project (animated headers) | ✅ | `project_board.dart`, `project_logo.dart`, `core/page_theme.dart`, `page_theme_ui.dart` |
| Related items (appointment ↔ task ↔ project links) | ✅ | `core/related.dart`, `ui/related/` |
| Drag tasks onto project sections; reorder lists; Copy as text (checklist format) | ✅ | `ui/widgets/task_tile.dart`, `ui/lists/reorder_lists_screen.dart`, `ui/widgets/copy_text.dart` |
| All tasks / All projects screens with filters and sort | ✅ | `ui/hub/all_tasks_screen.dart`, `all_projects_screen.dart` |
| Trash can (grouped by where things came from, restore) | ✅ | `core/trash.dart`, `ui/trash/` |
| Swipe left past halfway = delete (swipe-to-tick removed on request) | ✅ | `task_tile.dart` (`swipeThreshold`) |

## Calendar, reminders, focus

| Feature | Status | Where |
|---|---|---|
| Calendar Day / Week (time grid) / Month; habits and weather on days; journal | ✅ | `ui/calendar/`, `core/calendar.dart`, `core/journal.dart` |
| Reminders: exact alarms, Done / Snooze in the notification, next 60 re-set on every change | ✅ | `Reminders.kt`, `ReminderReceiver.kt`, `Widgets.kt` |
| Focus timer (wall-clock based, ongoing notification, totals per task/project) | ✅ | `core/focus.dart`, `ui/focus/`, `Focus.kt` |
| Daily journal (summary of the day plus mood and words) | ✅ | `core/journal.dart`, `data/journal.dart`, `ui/calendar/journal_ui.dart` |

## Notes

| Feature | Status | Where |
|---|---|---|
| Notes with nested colored folders, pinned, grid/list, search | ✅ | `ui/notes/notes_screen.dart`, `core/notes.dart` |
| Rich text (flutter_quill), checklists, photos | ✅ | `ui/notes/note_editor_screen.dart` |
| Handwriting and drawing (in-house canvas: pen, pencil, highlighter, eraser, stylus-only) | ✅ | `core/ink.dart`, `ui/ink/` |
| Voice notes (record m4a, just_audio player) | ✅ | `ui/notes/voice.dart` |
| PDFs: view, write on pages | ✅ | `ui/notes/pdf_note.dart` (pdfrx) |
| Locked notes (fingerprint/PIN; no screenshots while open) | ✅ | `platform/note_lock.dart`, `platform/secure_window.dart` |
| Jokes & Quotes (saved lines pinned in Notes) | ✅ | `data/saved_lines.dart`, `ui/notes/jokes_quotes.dart` |

## Habits, health and food

| Feature | Status | Where |
|---|---|---|
| Habits: yes/no or amount, repeats (daily, weekdays, N per week/month), reminders, streaks | ✅ | `core/habits.dart`, `ui/habits/`, `Habits.kt` |
| Habit categories with fields (distance, time, pages…), several logs a day, notes, pace | ✅ | `core/habit_log.dart`, `ui/habits/log_sheet.dart` |
| Habit stats: strength, best streak, year heatmap, 12 weeks, best weekdays | ✅ | `ui/habits/habit_stats.dart` |
| Water card (animated glass) and the Hygiene routine card | ✅ | `ui/habits/water_card.dart`, `routine_card.dart` |
| Fitness card (today's summary, activity circles) | ✅ | `ui/habits/fitness_card.dart` |
| Goals board (cork board look), check-ins with photos, quotes and tips | ✅ | `core/goals.dart`, `core/goal_words.dart`, `ui/habits/goal_*.dart` |
| Food journal: 28 nutrients, goals, recipes, favorites, barcode scan | ✅ (USDA uses DEMO_KEY unless the user adds a key) | `core/nutrition.dart`, `ui/food/`, `platform/food_lookup.dart` |
| Plants: care guide, watering, Plant widget | ✅ | `data/plants.dart`, `ui/plants/`, `PlantWidgetProvider.kt`, `assets/plants/guide.json` |

## Life tools

| Feature | Status | Where |
|---|---|---|
| Shopping list: sections, usuals, running low, your stores with search links, recipe → ingredients | ✅ | `core/shopping.dart`, `core/shop_stores.dart`, `ui/tools/shopping_screen.dart`, `platform/recipe_fetch.dart` |
| Send to Walmart cart (cart link; Walmart has no cart API) | 🟡 only items linked to a Walmart product | `core/shopping.dart` |
| Import a product from a pasted link (name, picture, price, pack size) | ✅ | `core/link_import.dart`, `platform/link_fetch.dart`, `ui/tools/link_import_screen.dart` |
| Packages: carrier guessed from the number, live status from UPS / FedEx, story fields, contacts | 🟡 needs the user's free UPS/FedEx developer keys; Ship24 needs a paid plan; other carriers are set by hand | `core/parcels.dart`, `platform/parcel_tracker.dart`, `ui/tools/package*.dart` |
| Money: ledger, categories, merchant rules, health score, recurring, accounts | 🟡 bank sync needs the user's own Plaid server (`server/plaid-worker`); credit scores are typed in | `core/money.dart`, `data/money_store.dart`, `ui/money/`, `server/` |
| Vault: password manager (logins, API keys, cards, loyalty cards, secure notes) | ✅ | `core/vault.dart`, `data/vault_store.dart`, `ui/vault/`, `VaultKey.kt` |
| Weather (Open-Meteo, animated sky, forecast sheet, per-day icons) | ✅ off until turned on | `core/weather.dart`, `ui/weather/` |
| Joke and quote of the day on Today (built in, rate, share, save) | ✅ | `core/daily_lines.dart`, `ui/home/daily_card.dart` |
| App shortcuts dock (launch phone apps from cards) | ✅ | `ui/widgets/shortcut_dock.dart`, `Apps.kt` |
| Voice typing in text boxes (Android's own recognizer) | ✅ | `ui/voice.dart` |
| Typing safety net and Drafts (nothing typed is lost) | ✅ | `data/typing_net.dart`, `data/drafts.dart`, `ui/drafts/` |

## Hobbies (themed project areas)

| Feature | Status | Where |
|---|---|---|
| Hobby starter (Gaming, Clay, 3D printing, Plants, Vibe Coding in one tap) | ✅ | `data/hobby_starter.dart`, `ui/home/hobby_starter_ui.dart` |
| Hobby kits engine (pages built from card types, two modes each) | ✅ | `core/hobby_kit.dart`, `ui/projects/hobby_kit_ui.dart` |
| **Gaming**: devices (photo, specs, battery, storage), games (art, grades per device), Retro/Modern looks | ✅ | `core/gaming.dart`, `ui/projects/gaming_*.dart`, `device_*.dart` |
| Gaming: device battery cell, history, alerts (background check) | ✅ (needs cc paired); this phone's own battery isn't read | `battery_cell.dart`, `battery_page.dart`, `data/battery_store.dart`, `BatteryWatch.kt` |
| Gaming: store libraries (Steam Web API key, Xbox via xbl.io key), box art (Steam CDN, SteamGridDB) | 🟡 needs the user's keys | `core/library.dart`, `data/library_store.dart`, `ui/projects/stores_screen.dart` |
| Gaming: Game shelf as physical media (cases, carts, discs), game case hero | ✅ | `game_shelf.dart`, `game_media.dart`, `game_case_hero.dart` |
| Gaming: wishlist with price checks (CheapShark) and release strip | ✅ | `core/wishlist.dart`, `data/wishlist_store.dart`, `wishlist_*.dart` |
| Gaming: ✨ hint chat with screenshots (user's Anthropic key) | 🟡 needs the user's key | `core/hint_chat.dart`, `data/hint_store.dart`, `hint_chat_screen.dart` |
| Gaming: device photo lookup (Wikipedia/Commons), own photo, paste, editor | ✅ | `core/device_photo.dart`, `platform/device_photo_fetch.dart`, `device_photo_editor.dart` |
| Gaming: Calm Companion pairing (QR), reports over LAN, hotspot search | ✅ | `platform/companion_client.dart`, `data/companion_sync.dart` |
| **Modeling Clay**: pieces with stages, photos, parts, mixes, tools, bake timer, Mat board | ✅ | `core/clay*.dart`, `ui/projects/clay_*.dart`, `Bake.kt` |
| Clay Library (brand › line › color catalog), Clay Stash shelf, packet barcode scan, true color from a photo | ✅ | `core/clay_catalog.dart`, `core/clay_stash.dart`, `clay_library.dart`, `clay_shelf.dart` |
| ✨ Clay plans and shape drawings, new piece from a picture | 🟡 needs the user's key; without one it shows built-in basics | `core/clay_ai.dart`, `data/clay_ai_store.dart`, `clay_plan_ui.dart` |
| Pottery mode | 🔴 hidden since build 383 (`potteryShown = false`); the code and the user's data are kept | `page_theme_ui.dart`, `core/clay.dart` |
| **3D printing**: prints (Idea → Model → Sliced → Printing → Done), spools (Filament Stash), printers | ✅ | `core/print3d.dart`, `ui/projects/print_ui.dart` |
| 3D printing: live Bambu status over LAN (MQTT, read-only) | 🟡 needs the printer's LAN access code | `platform/bambu_lan.dart` |
| 3D printing: send prints through the PC (cc 16), MakerWorld/Printables links | 🟡 needs cc on the PC | `data/companion_sync.dart`, calm-companion |
| Plants and other hobbies (Garden, yarn…) as themed ring cards | ✅ | `hobby_today.dart` |
| **Vibe Code**: your GitHub apps (public data): status lights, questions, builds, releases, Test Run per app | ✅ | `core/vibe.dart`, `data/vibe_sync.dart`, `ui/projects/vibe_*.dart` |
| Vibe Code: build rings, history, revert info, plan editor, build bells (notifications) | ✅ | `build_rings.dart`, `vibe_history.dart`, `plan_editor.dart`, `data/build_bells.dart`, `BuildBell.kt` |
| Vibe Code: ideas flow (Idea → Discussion → Planned → Finished), Problem → ideas, renders review | ✅ | `idea_flow.dart`, `idea_page.dart`, `render_review.dart`, `core/renders.dart` |
| App Standards (checklist every app should meet) | ✅ | `data/app_standards.dart`, `app_standards_ui.dart` |

## Testing and feedback (built into the app)

| Feature | Status | Where |
|---|---|---|
| Test Run: cases shipped with each build, step checklists, results, ideas, player, changelog | ✅ | `core/testrun.dart`, `data/test_run.dart`, `ui/settings/test_run_*.dart`, `assets/testrun/cases.json` |
| Bug report page (build 378/380): screenshot markup, pens with meanings, #shortcuts, section picker, drafts | ✅ shipped by another chat; this session didn't watch it run | `ui/bugs/`, `core/bug_*.dart`, `data/bug_drafts.dart` |
| UI map / labeled screens for reports (bug button names the page) | ✅ | `ui/bugs/bug_button.dart` |

## Settings, safety, upkeep

| Feature | Status | Where |
|---|---|---|
| Themes: color presets, custom color, light/dark/system, true black; widget colors and transparency | ✅ | `core/theme_palette.dart`, `ui/settings/appearance_screen.dart` |
| Backups: one `.calmtasks` file, optional password (AES-256-GCM), daily automatic backups to a folder (keeps 7), restore | ✅ | `data/backup*.dart`, `platform/backups.dart`, `Backups.kt` |
| In-app updates (SHA-256 checked, same signing key) | ✅ | `platform/app_updater.dart`, `core/update_info.dart` |
| API limit tracking (low-usage banner and notification) | ✅ | `data/api_limits.dart`, `ui/widgets/api_low_banner.dart` |

## Home screen widgets (Android)

| Widget | Status | Native file |
|---|---|---|
| Today (task list, + button, tap to tick) | ✅ | `TodayWidgetProvider.kt`, `TodayWidgetService.kt` |
| Calendar (Day / Week / Month, habit rings) | ✅ | `CalendarWidgetProvider.kt`, `CalendarWidgetService.kt` |
| Water (big glass, fill burst) | ✅ | `WaterWidgetProvider.kt` |
| Habits (8 cells: tap = step/tick) | ✅ | `HabitsWidgetProvider.kt` |
| Food (pinned nutrients) | ✅ | `FoodWidgetProvider.kt` |
| Plant (watering) | ✅ | `PlantWidgetProvider.kt` |
| Vibe (your apps' status) | ✅ | `VibeWidgetProvider.kt` |

## Calm Companion (separate repo `jndafney-hash/calm-companion`, cc build 16)

| Feature | Status |
|---|---|
| Runs on Windows (Legion Go 2, PC), SteamOS/Linux (AppImage), Android handhelds; pairing QR; LAN-only token-protected report (`PROTOCOL.md`) | ✅ (not run here; its CI passes) |
| Reports device details, battery, storage and drives, installed Steam games, ROM folders, apps | ✅ |
| Controller and touch UI; updates itself from GitHub; "Trust this network" firewall rule | ✅ |
| Print helper for 3D printing (OpenSCAD, MakerWorld/Printables downloads; never prints by itself) | ✅ cc 16 |
| Busybox shell script for custom-firmware handhelds (muOS / CrossMix) | 🟡 experimental |
