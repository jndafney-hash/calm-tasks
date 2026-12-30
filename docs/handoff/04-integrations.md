# 4. Integrations, APIs and external services

Rule for every integration:
- Only what the feature needs leaves the phone, and only to that service's own host.
- Keys are the user's own. They are stored encrypted or in prefs, never logged, never committed.
- Every call is made on demand or while the app is open, except the two WorkManager checks.

No secret values appear in this document or in the repository.

## 4.1 Services the app calls itself

| Service | Host(s) | Used for | Key / account | Code |
|---|---|---|---|---|
| GitHub (public API) | `api.github.com`, `raw.githubusercontent.com`, `github.com` | Vibe Code: repo status notes (`.calm/status.json`), CI runs, releases, Test Run cases of other apps; app updates (`version.json` + APK on the `latest` release) | None (60 checks/h); optional read-only key (`key.github`, sealed) for 5,000/h | `data/vibe_sync.dart`, `platform/build_watch.dart`, `platform/app_updater.dart` |
| Anthropic Messages API | `api.anthropic.com` | ✨ Game hint chat, ✨ Clay plans and drawings, idea helpers | User's own key (`ai.key`, sealed) | `core/hint_chat.dart`, `data/hint_store.dart`, `data/clay_ai_store.dart` |
| Open-Meteo | `api.open-meteo.com`, `geocoding-api.open-meteo.com` | Weather, city search | None | `core/weather.dart`, `platform/weather_service.dart` |
| USDA FoodData Central | `api.nal.usda.gov` | Food search | `usda_key`, else DEMO_KEY | `platform/food_lookup.dart` |
| Open Food Facts | `world.openfoodfacts.org` | Food search, barcodes | None (User-Agent `CalmTasks/1.0 (Android)`) | `platform/food_lookup.dart` |
| UPS | `onlinetools.ups.com` | Package status (OAuth client credentials) | `ups_id` / `ups_secret` (free developer app) | `platform/parcel_tracker.dart` |
| FedEx | `apis.fedex.com` | Package status (OAuth) | `fedex_id` / `fedex_secret` | `platform/parcel_tracker.dart` |
| Ship24 | `api.ship24.com` | Package status, other carriers | `ship24_key` (**paid plan only**) | `platform/parcel_tracker.dart` |
| Serper / SerpApi | `google.serper.dev`, `serpapi.com` | Price search for shopping and supplies | `serper_key` / `serp_key`; usage tracked (`price.limit.*`) | `platform/price_search.dart`, `data/api_limits.dart` |
| Photon (Komoot) | `photon.komoot.io` | Address suggestions for appointments (only the typed text is sent) | None | `platform/place_search.dart` |
| Wikipedia / Wikimedia Commons | `en.wikipedia.org`, `commons.wikimedia.org`, `upload.wikimedia.org` | Device photos by name (only the name is sent) | None | `core/device_photo.dart`, `platform/device_photo_fetch.dart` |
| Steam Web API / Store / CDN | `api.steampowered.com`, `store.steampowered.com`, `*.steamstatic.com` | Owned games, game details, art | `key.steam` (sealed) for the library | `core/library.dart`, `data/library_store.dart` |
| OpenXBL | `xbl.io` | Xbox owned games | `key.openxbl` (sealed) | `data/library_store.dart` |
| SteamGridDB | `www.steamgriddb.com` | Box art | `key.steamgriddb` (sealed) | `ui/projects/stores_screen.dart`, `gaming_game_page.dart` |
| CheapShark | `www.cheapshark.com` | Wishlist prices (Steam, GOG, Epic, Humble…) | None | `core/wishlist.dart`, `data/wishlist_store.dart` |
| Pasted links (any https page) | the pasted host only | Product import, recipe ingredients, research links | None (only the link is fetched) | `platform/link_fetch.dart`, `platform/recipe_fetch.dart` |
| Plaid (through the user's server) | the user's Cloudflare Worker URL (`money_server`) | Bank accounts and transactions | `money_key` (app key for the worker); Plaid secrets live **only** in the worker | `data/money_store.dart`, `platform/plaid_connect.dart` (plaid_flutter), `server/plaid-worker/` |

Links the app only **opens in the browser** are listed in Appendix C:
store search pages (Walmart, Target, Amazon…), carrier tracking pages,
claude.ai chats and the store pages for games.

## 4.2 Local network (LAN only)

| Peer | How | Security |
|---|---|---|
| **Calm Companion** (PC, handhelds) | HTTP to the device's LAN address. `/v1/hello`, `/v1/report`, `/v1/apps`, `/v1/print`, `/v1/print/link`, `/v1/print/model` (calm-companion `PROTOCOL.md`). Pairing by QR link; hotspot search across the phone's own private /24 (`findCompanion`). | Bearer pairing token, constant-time compare on cc; token never logged; private addresses only; cc never prints or slices by itself. |
| **Bambu printers** | MQTT over TLS (`mqtt_client`), subscribe + one "pushall" | Read-only: no print, move or heat commands. Private LAN addresses only. The access code is sealed. The printer's certificate SHA-256 is pinned on first connect. |
| **Battery watch** (background) | WorkManager job reads cc reports over the LAN | Token in app-private native prefs, never logged |

## 4.3 Android system integrations

- **Home screen widgets:** 7 providers (see 01).
- **Exact alarms and notifications:** reminders, habits, focus, bake timer, build bells, battery alerts.
- **Biometrics** (`local_auth`): locked notes, Vault, Money lock.
- **Camera** (`mobile_scanner`, ML Kit from Play services): barcodes. It's on only while the scan screen is open.
- **ML Kit subject segmentation**: cuts devices and pieces out of photos.
- **Speech recognizer** (`speech_to_text`): voice typing.
- **Microphone** (`record`): voice notes.
- **Share sheet in:** screenshots go to a bug report or a game hint chat.
- **Save/Open screens:** backups and the backup folder.
- **FileProvider:** sharing files and installing updates.
- **Coarse location:** one fix for weather, rounded to about 1 km.

Manifest permissions:
- `INTERNET`
- `REQUEST_INSTALL_PACKAGES`
- `POST_NOTIFICATIONS`
- `RECEIVE_BOOT_COMPLETED`
- `RECORD_AUDIO`
- `USE_BIOMETRIC`
- `ACCESS_COARSE_LOCATION`
- `CAMERA`
- `USE_EXACT_ALARM`
- `SCHEDULE_EXACT_ALARM`

## 4.4 Background network use (the only two)

- `BuildBell.kt` (WorkManager, every 15 min, only while a build bell is set): reads public GitHub CI runs.
- `BatteryWatch.kt` (WorkManager, about every 15 min, only while a battery alert is on): reads paired cc reports on the LAN.

## 4.5 Development-process integrations (not in the app's runtime)

- **GitHub Actions** builds, tests, signs and publishes. It uses the `ANDROID_SIGNING` secret (`password:base64 PKCS12`, alias `calmtasks`), which is never in the repo.
- **Claude Code chats** write `.calm/status.json`, `.calm/renders/` and `assets/testrun/cases.json`. The app's Vibe Code page reads them from GitHub. Other repos following the same convention: `jndafney-hash/trailersaver`, `jndafney-hash/calm-companion` (and others the user links).
