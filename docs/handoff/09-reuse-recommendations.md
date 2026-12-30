# 9. Recommendations for reusing the prototype in v1.0

These are recommendations only. Nothing was changed in the prototype.

## 9.1 Bring over as is (copy, keep the tests)

These are self-contained, tested, and carry the decisions the user already made:
1. **Pure-Dart engines** in `lib/core/`:
   - Tasks: `task_logic`, `smart_add`, `repeat`, `dates`, `calendar`, `tags`.
   - Habits and health: `habits`, `habit_log`, `goals`, `nutrition`, `focus`, `fill_level`.
   - Look: `theme_palette`, `page_theme`.
   - Hobbies: `gaming`, `clay*`, `print3d`, `hobby_kit`.
   - Outside services and builds: `build_progress`, `vibe`, `weather`, `parcels`, `link_import`.
   - Money and security: `money`, `vault`.

   Move them with their test files (05 §5.1). They need only `models.dart`.
2. **Security pieces:**
   - The Vault envelope (`data/vault_store.dart` + `VaultKey.kt`).
   - Sealed keys (`platform/ai_key.dart` + `SecretBox.kt`).
   - The backup format and its encryption (`data/backup*.dart`).
   - The update check with SHA-256 (`platform/app_updater.dart`, `core/update_info.dart`).
   - The launch key on intents (`MainActivity.kt` `LaunchKey`).
3. **Design system:**
   - `BubbleCard`, `Bouncy`, `PopIn`, `CheckCircle`, the color picker.
   - `ProjectRingCard`, the themed headers, and the fonts with their licenses.
   - The animation rules (05 §5.3).

   The user loves this look ("I like the card redesign", "I love this"). Keep it the visual base.
4. **Calm Companion protocol** (`PROTOCOL.md`) and cc itself. It's a
   separate, small, clean app. v1.0 can talk to it unchanged if it keeps
   the protocol version.
5. **Process assets:**
   - The Test Run case format (`assets/testrun/cases.json`) and the in-app runner.
   - The `.calm/status.json` + renders convention.
   - The priority rule (🔴 > 🟡 > ⚪) and the 5-items-per-build limit.
   - The emulator start-up check in CI.

## 9.2 Rebuild, using the prototype as the spec

1. **Data layer:** design one schema for everything. Give hobby items, prints, spools, games, devices, shopping and money real tables (or a document store with typed collections) instead of JSON prefs blobs (6.5 #1). Keep the append-only-enum and never-drop-data rules. Write an **importer from a `.calmtasks` backup** (03 §3.5): it already holds the database and every pref, so users keep their data.
2. **State:** split `TaskStore` into feature stores behind interfaces, and inject services instead of static test hooks.
3. **Hobbies as one framework:** a hobby is a type (data model + page + Today card + theme). Gaming, Modeling Clay, 3D printing, Plants, Vibe Code and Garden become instances. Pick the type explicitly, not by the project's name.
4. **Organize by feature, not by build:** folders, tests and docs per feature. Keep a changelog separately (the Test Run cases already are one).
5. **Widgets:** decide early whether widgets keep reading the database directly. If they do, put the shared rules (due-on, dates) in one spec with tests on both sides. If not, have Dart push a small snapshot to the widgets.
6. **Navigation:** the bar, the + "add anything" menu and the Today modes evolved over many builds. Redesign them from the user's current habits. Brainstorm item 6 says the user doesn't like the + bubble.

## 9.3 Leave behind (or decide again)

- Removed features the user rejected (07 #23). Don't bring them back.
- Pottery mode, unless the user asks.
- Build-number-named tests and the long build-log `CLAUDE.md`. Summarize them into a v1.0 spec instead (this package is a start).
- Ship24 (paid only) and Walmart cart links. Keep them only if still wanted.

## 9.4 Carry forward: open user decisions

- **Picture search:** the user picked option **C** (a search page inside the app; needs a webview package) and wants **real device photos, not icons**.
- **Sculpt:** waiting on which GPU the PC has. OpenSCAD on the PC is approved; Python/Hunyuan3D is not.
- **Brainstorm** items 1-6 (06 §6.2).
- **Hardware stays read-only** (no direct printing) unless the user approves otherwise.

## 9.5 Suggested order for the v1.0 project (for planning; not started)

1. Spec from this package, plus a walkthrough of the current app on the phone.
2. New repo, CI with the emulator start-up check, signing, in-app updates.
3. Data layer, plus the `.calmtasks` importer.
4. Core tasks, lists and Today, reusing the engines.
5. Then features in the user's priority order.
