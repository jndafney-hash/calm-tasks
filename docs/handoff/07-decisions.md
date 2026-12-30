# 7. Important technical decisions and why

| # | Decision | Why | Where it shows |
|---|---|---|---|
| 1 | **Flutter, Android first**, one codebase for later platforms | One codebase; the user's devices are Android (phone, folding phone, handhelds) | whole app |
| 2 | **Everything on the phone, no accounts or sync** | User's request: "no hackers", privacy, and it works offline | 03, 04 |
| 3 | **All state in memory** (`TaskStore`) with write-through SQLite | A to-do set is small; instant UI; simple undo (restore with the same ids) | `data/task_store.dart` |
| 4 | **Widgets read the SQLite file directly** | Widgets work and tick tasks while the app is closed; no sync step | `WidgetDb.kt`; rule: change Dart and Kotlin together |
| 5 | **Stored enums are append-only indexes**; migrations never drop data | Old databases and backups must keep loading | `ListKind`, `habitIcons`, schema steps |
| 6 | **New features keep JSON in prefs** instead of new tables | Fast to ship, carried by backups with no migration; at the cost of the debt in 6.5 | Appendix B |
| 7 | **`core/` is pure Dart and tested**; platform calls are wrapped and swappable | Tests run with no device (618 tests in ~6 min); logic can be reused | `lib/core`, `lib/platform` |
| 8 | **Never throw into the UI**: network and parse errors return null/empty, stale caches are kept | One broken service mustn't break a screen | `web_json.dart`, weather cache, parcels |
| 9 | **User-supplied keys only, each sent only to its own host**, encrypted by the Android Keystore | No shared backend to run or leak; the user controls cost | `ai_key.dart` (`AiKey`, `SealedKey`) |
| 10 | **Plaid through the user's own Cloudflare Worker** | Plaid secrets and access tokens must never be in the app or the repo | `server/plaid-worker/` |
| 11 | **Vault = password-manager standard**: Argon2id (19 MiB, 2 passes) → wraps a random 256-bit key → AES-256-GCM; Keystore for fingerprint; FLAG_SECURE; clipboard clears in 30 s; nothing logged or synced | User: "as secure as secure can be" | `data/vault_store.dart`, `VaultKey.kt` |
| 12 | **Backups: one file, optional password** (PBKDF2 310k + AES-GCM chunks), daily automatic copies | After the data loss (6.3), recovery must not depend on the user remembering | `data/backup*.dart` |
| 13 | **In-app updates from the public `latest` release**, SHA-256 checked, same signing key | No Play Store; fast test cycles; Android refuses a different key anyway | `app_updater.dart`, CI |
| 14 | **CI opens every main build on an emulator before publishing** | Builds 263-267 crashed on start and reached the phone | `build.yml` start-up check |
| 15 | **Read-only by default for hardware** (Bambu MQTT, cc collectors); direct print not approved | Safety: a bug must not start a print or heat a bed | `bambu_lan.dart`, cc |
| 16 | **LAN-only companion** with a pairing token and private-address checks | Devices' details never leave the home network | `companion_client.dart`, cc `PROTOCOL.md` |
| 17 | **Animations everywhere, bubbly, never removed for battery without asking** (`AnimationBehavior.preserve`; only "Remove animations" stills them) | The user's standing rule; battery saver had hidden the water glass | 05 §5.3 |
| 18 | **Hobby pages recognized by name, themed per hobby** (Arcade/Gaming, Modeling Clay, 3D printing build plate, Vibe Code) | Zero setup: name a project "Clay" and it gets the clay page | `core/page_theme.dart` |
| 19 | **One card layout for every hobby on Today** (`ProjectRingCard`, render `r-cards-vibe-layout` approved) | Consistency: "Vibe coding is the one layout and I want all the others to reflect that" | builds 381, 385 |
| 20 | **Test Run cases ship inside the app with each build** (`assets/testrun/cases.json`) | The user tests every build on the phone; the cases are the changelog | `core/testrun.dart` |
| 21 | **Status notes and renders in `.calm/`**, read by the app from GitHub | The user follows all their projects from the app; questions and mockups reach them as notifications | `.calm/status.json`, Vibe Code page |
| 22 | **At most 5 items per build; priority 🔴 > 🟡 > ⚪, then first come, first served** | The user's planning rule | `CLAUDE.md` › Build priority |
| 23 | **Removed at the user's request, don't bring back:** swipe-to-tick, the Remote-instead chip, KeepPlace, Today scroll restore, autofocus, past builds in Current/Today (History only) | Too easy to trigger, or unwanted | `CLAUDE.md` |
| 24 | **Packages need approval.** Approved late in the project: `mqtt_client`. Not approved: webview (until the 2026-12-30 pick "C"), an FTPS package, Python/Hunyuan3D | Keep the attack surface and APK size small | `pubspec.yaml` |
| 25 | **No emoji in the core task UI; American English; touch targets ≥ 44 px** | Look and accessibility rules from the start | `CLAUDE.md` › Rules |
