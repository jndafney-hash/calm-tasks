# Appendix A: File map

Generated from the source at the checkpoint commit: every Dart and Kotlin file, its size and the first line of its own doc comment (blank where the file has none).

## `lib/` (2 files, 611 lines)

| File | Lines | What it says it is |
|---|---:|---|
| `app.dart` | 564 |  |
| `main.dart` | 47 |  |

## `lib/core/` (61 files, 21,169 lines)

| File | Lines | What it says it is |
|---|---:|---|
| `battery_history.dart` | 115 | Build 340: a device's recent battery readings (from Calm Companion reports, in the app and from the background alert check) and the time left / time to full worked out from them. Pure Dart. |
| `blocks.dart` | 177 | A project's page is a stack of blocks the user picks and orders: task lists, shopping lists, notes, files. Saved per project in pref `blocks.<projectId>`. Task and shopping blocks are backed by a proj… |
| `bug_marks.dart` | 153 | Build 378: the pure parts of the new Bug report page: touch points, the nested section list, and what an eraser hits. |
| `bug_shortcuts.dart` | 151 | Build 320: the bug report page's shorthand. Each pen color can mean something ("red = I hate this font"), and #shortcuts stand for things you say often. Send spells both out, so any project's chat kno… |
| `build_history.dart` | 156 | Build 342: a CI run's steps (for the build rings) and every finished build of an app (for History and revert). Pure Dart. |
| `build_progress.dart` | 362 | Where the next build is on CI (GitHub Actions), from the public runs list. Pure Dart. |
| `calendar.dart` | 96 | Calendar maths and per-day task lookups. Pure Dart, unit-tested. |
| `clay.dart` | 1,372 | The Clay page (build 251): what a clay hobby keeps track of, in two modes. Molding (polymer clay): pieces, a bake timer, the clay stash, color recipes, molds and cutters. Pottery (wheel): pieces, whee… |
| `clay_ai.dart` | 448 | Build 359: ✨ Clay with your own Anthropic key (render r-clay-shape-pictures). "Plan it" sends only the piece's name, kind, size, who it's based on, your stash's color names and the pictures you |
| `clay_catalog.dart` | 180 | The Clay Library's built-in color catalog (build 326): brand › line › colors, with names and close colors for the clay-ball swatches. No brand offers a color list to look up, so this ships with the ap… |
| `clay_shapes.dart` | 150 | Build 359: clay drawn as simple shapes (balls, teardrops, snakes…) in a unit square, so ✨ plans can show what to roll and how a piece looks after each step. Pure data; `ClayDrawing` (clay_drawing.dart… |
| `clay_stash.dart` | 223 | The Clay Stash shelf (build 361): colors grouped like a paint rack, packet barcodes you've scanned, and reading a block's true color from a photo on white paper. Pure Dart. |
| `daily_lines.dart` | 936 | Dad jokes and quotes for the Today card: built in, no network. Ids are stable (ratings point at them): add new lines at the end. |
| `dates.dart` | 85 | Small date helpers (no intl dependency). Pure Dart. |
| `device_photo.dart` | 238 | Finding a free-licensed photo of a device by its name (build 280). Looks the name up on Wikipedia and takes the article's picture only if it lives on Wikimedia Commons (free licenses). Pictures kept o… |
| `fill_level.dart` | 39 | How high to draw a fill so the *amount* shown matches a fraction of a goal. A glass that widens upward, or a round orb, holds more or less per unit of height, so "half the goal" isn't half the height. |
| `focus.dart` | 218 | The focus timer. Pure Dart: the time on screen is always worked out from wall-clock end times, so it stays right while the app is closed. |
| `game_media.dart` | 109 | Build 296: the Game shelf shows games as physical media. Store games are cases (with the store's band); ROMs are the media of their system: a cartridge, a small handheld cartridge or a disc. ROMs coun… |
| `gaming.dart` | 2,040 | The Gaming page (build 259): devices shared by two modes, Emulation and Modern, games with their own pages, and a grade for how well each game runs on each device. Stored as one JSON pref `gaming.<lis… |
| `goal_words.dart` | 326 | Quotes and tips that fit a goal, picked by what its name is about ("Clear skin", "Lose 20 lb", "Run a 5K"). Built in, no network. Pure Dart. |
| `goals.dart` | 373 | Habit goals: a measurable target ("Weigh 180 lb") reached through habit categories (Nutrition, Exercise) and single habits. Pure Dart. |
| `habit_log.dart` | 469 | Habit categories, the fields a habit logs (distance, time, pages…), and log entries (one per glass, run, reading session…, each with a note). Pure Dart. |
| `habits.dart` | 517 | Habits: models and rules (what's due on a day, done, streaks, day progress). Pure Dart. The Android reminder code (Reminders.kt / WidgetDb.kt) repeats [HabitIndex.dueOn]: change both together. |
| `hint_chat.dart` | 218 | ✨ Hint chat (build 265): the request sent to Claude's Messages API with the user's own key, and what comes back. Pure Dart, no network here. |
| `hobby_kit.dart` | 362 | Hobby kits (build 261): pages built from a few kinds of cards, so the 3D printing and Plants pages (and later ones) share one engine. Each kit has two modes; each mode is a list of cards. Stored as on… |
| `ink.dart` | 200 | Handwriting and drawings: plain data, no Flutter. A drawing is a list of strokes on a page of a fixed logical width ([InkPage.pageWidth]), so it looks the same on any screen; the canvas scales it to f… |
| `journal.dart` | 150 | Daily summaries that make a journal: what you got done each day, plus your mood and a few words. Pure Dart. |
| `library.dart` | 232 | Your store libraries (build 267): what you own on each store, gathered from Steam (Web API key), Xbox (OpenXBL key) and Calm Companion reports (GOG Galaxy, Epic, Heroic, plus stores linked in Galaxy).… |
| `link_import.dart` | 458 | Reads product pages you paste a link to: name, picture, each store's price and the pack size. Uses what shops put in the page for search engines (schema.org Product JSON-LD, Open Graph tags), with a f… |
| `models.dart` | 458 | Plain data classes. Pure Dart: no Flutter imports. |
| `money.dart` | 511 | Money: a ledger of transactions (from your banks through your own Plaid server, or typed in), categories (automatic, yours win), and the numbers behind the Financial Health page. Pure Dart. |
| `notes.dart` | 323 | A Notes folder. Folders nest (`parentId`), like lists do. |
| `nutrition.dart` | 761 | Whether a goal is something to reach (protein) or stay under (sodium). |
| `page_theme.dart` | 256 | Hobby page themes (build 237): a project or hobby page can wear a themed, gently animated header picked from its name ("Vibe Coding" → code, "Clay" → clay, "Crocheting" → yarn). Projects in a hobby we… |
| `palette.dart` | 133 | List colors: calm blues and teals, plus a few soft accents. ARGB ints so this stays pure Dart. |
| `parcels.dart` | 613 |  |
| `places.dart` | 62 | One address suggestion from the place search. |
| `plants.dart` | 264 | One entry of the built-in care guide (`assets/plants/guide.json`). |
| `print3d.dart` | 690 | 3D printing (build 363): prints as pieces (Idea → Model → Sliced → Printing → Done) with photos and Fails & fixes, the Filament Stash, and your printers with their live status read over your Wi-Fi. |
| `related.dart` | 64 | Links between entries: an appointment and the task you made from it, a project and an appointment… Each link is two refs (`task:12`, `list:4`) and works both ways. |
| `renders.dart` | 365 | Build 318: a picture Claude made for you to look at (a mockup, a choice of colors…), listed in the repo's `.calm/status.json`: "renders": [{"id": "r-release-sheet", "title": "Release day sheet", |
| `repeat.dart` | 192 | How often a repeating task comes back. |
| `saved_places.dart` | 88 | A saved address for the appointment Where pills ("Home", "Work", "Mom's"). Stored as JSON in pref `saved_places`. |
| `shop_options.dart` | 474 | The two stores the shopping list compares. |
| `shop_stores.dart` | 343 | A store you shop at: its name, colors and how to search it. Built-in ones know their site's search link; your own use a web search limited to the store's site (or a search link you give, with {q}). |
| `shopping.dart` | 207 | One thing on the shopping list. [walmartId] links it to a Walmart product so "Send to Walmart cart" can add it. |
| `smart_add.dart` | 315 | Quick add that understands dates, times and repeats typed into the title: "pay rent every 1st 9am", "dentist tue 3:30pm", "call mom tomorrow", "standup every weekday at 9". Pure Dart. |
| `supplies.dart` | 313 | A project's shopping fields: Materials, Tools, Furniture, Equipment. Each holds things to buy (shopping list items with ref `proj:<listId>:<role>`), shows in Shopping under the project's section |
| `tags.dart` | 140 | #hashtags: typed anywhere (task titles and notes, habit names, log notes, project notes), a word after # becomes a tag. Nothing is stored apart from the text itself; tags are read from it. Case doesn'… |
| `task_fields.dart` | 140 | Extra details on a task: phone numbers, emails, websites, addresses and custom label/value pairs. Pure Dart. |
| `task_logic.dart` | 397 | Grouping, ordering and tree helpers over an in-memory task set. Pure Dart, fully unit-tested. |
| `testrun.dart` | 1,006 | Test run: the user's case log. Cases ship with each build (`assets/testrun/cases.json`); suggestions are anything tagged #testrun, or typed on the Test run screen. |
| `theme_palette.dart` | 431 | The app's colors as ARGB ints, worked out from a theme: the blue "Ocean" set is the design; other themes turn its hues and saturation (lightness stays, so every theme keeps the same calm contrast). |
| `trash.dart` | 121 | Where a trashed thing came from (the Trash can groups and colors by it). |
| `update_info.dart` | 60 | What `version.json` on the `latest` release says. Pure Dart. |
| `vault.dart` | 229 | Build 332: what the Vault keeps. All of it lives only inside the encrypted blob (data/vault_store.dart); nothing here is ever logged, drafted or put in Recently typed. |
| `vibe.dart` | 431 | Vibe code projects: what GitHub says about each repo (public data only, no login), turned into one thing to show on the project. Pure Dart; fetching lives in data/vibe_sync.dart. |
| `vibe_palette.dart` | 288 | Build 344: a Vibe Code theme (colors only). The look (Terminal, Neon IDE, Classic) keeps its fonts, words and motion; a palette repaints it on the Today card, the Vibe Code page and every app page. |
| `water.dart` | 28 | Quick amounts for the water card and widget (pref `water_quick`): extra buttons beside "+ step", e.g. a 16.9 oz bottle. Shown only when the water habit counts a real unit (oz, ml…), not glasses. |
| `weather.dart` | 310 | Weather from Open-Meteo (free, no account, no key). Pure Dart: the models, the request URLs and parsing. Fetching lives in platform/weather_service.dart. |
| `wishlist.dart` | 603 | Wishlist price comparison (build 265). Prices come from CheapShark, which follows Steam, GOG, Epic, Humble, Fanatical, Green Man Gaming, GamesPlanet, WinGameStore and other official key stores. Pure D… |

## `lib/data/` (31 files, 11,611 lines)

| File | Lines | What it says it is |
|---|---:|---|
| `api_limits.dart` | 138 | How much of a limited API is left. |
| `app_standards.dart` | 263 | Something every app you build should have ("Updates in app"). |
| `backup.dart` | 279 | Calm Tasks backup file (`.calmtasks`): everything in one gzip stream: "CALMTASKS-BACKUP\n" magic u32 big-endian manifest length manifest JSON {format, created, build, filesRoot, counts, |
| `backup_crypto.dart` | 204 | Password-protected backups: the normal backup file, encrypted. "CALMTASKS-LOCKED\n" magic u8 version (1) u32 big-endian PBKDF2-HMAC-SHA256 iterations |
| `battery_store.dart` | 87 | Build 340: battery readings and alert choices per device (prefs), and the background check (BatteryWatch.kt) kept in step with them. |
| `bug_drafts.dart` | 118 | Build 378: a bug report you haven't sent yet, with everything on it. Saved by itself when you leave the page, or with Save for later. |
| `build_bells.dart` | 276 | Build bells (build 263): ring the 🔔 on a build and your phone gets a notification when it finishes. The app checks while it syncs; Android also checks in the background (BuildBell.kt) about every 15 m… |
| `clay_ai_store.dart` | 133 | Sends ✨ Clay questions to Claude with your own key (only to api.anthropic.com). Uses [HintStore.http], so tests swap the same hook. |
| `companion_sync.dart` | 81 | Applies one companion report (build 267): device details, owned games into your library, and transfers marked done once the game shows up installed there. |
| `daily_picks.dart` | 109 | The Today card's joke and quote: today's picks, your ratings and what came up lately (prefs `daily.rate`, `daily.recent.<j\|q>`, `daily.pick.<j\|q>` = "day\|id\|shuffles"). |
| `drafts.dart` | 123 | Unsent text you chose not to pick up (× on "Pick up where you left off?"), kept so nothing typed is lost. Pref `drafts_box`, newest first, at most [limit]. |
| `goals.dart` | 192 | Habit goals, kept in pref `habit_goals` (JSON list). The old goals (folders marked `goal.<id>` in Projects) become Habits goals of the same name once; the folder stays, with its projects and tasks, as… |
| `hint_store.dart` | 130 | Each game's ✨ hint chat (pref `hints.<listId>.<gameId>`, newest 30 turns), and sending a question to Claude with your own key. |
| `hobby_starter.dart` | 61 | One-tap hobbies (build 273): each one is an area whose name gives it its own page (Gaming, Clay, 3D printing, Plants), plus Vibe Coding with your apps linked to their public GitHub repos. |
| `journal.dart` | 84 | The day journal (pref `journal`: date → entry). Each day's summary is made from what happened; your mood and note are kept when it's remade. |
| `library_store.dart` | 179 | Your store libraries for one Gaming project (pref `gaming.library.<id>` holds what each source last sent; `gaming.library.at.<id>.<source>` when). Keys are your own, sealed on the phone, and only sent… |
| `money_store.dart` | 396 | Talks to the server: POST [path] with a JSON body, JSON back, or an [HttpException] with the error code. |
| `notify_links.dart` | 43 | Build 334: where tapping a notification takes you. Each notification carries one of these short links; the app opens that exact place instead of Home. Repos stay as the key (they're the same for the a… |
| `nutrition_store.dart` | 360 | The food journal: foods, recipes, what was eaten. One per store ([NutritionStore.of]); loads the first time it's needed. Prefs: `nutri_goals` (JSON key → daily goal), `nutri_card` (nutrient |
| `plants.dart` | 146 | The user's plants (pref `plants`) and the built-in care guide. Waterings from the home screen widget arrive in pref `plants_watered` and are folded in on load. One per store. |
| `project_extras.dart` | 668 | A link or finding saved while researching (a how-to, a part, a review). [url] is optional. |
| `saved_lines.dart` | 197 | Build 332: a joke or quote you saved (from Today) or added yourself. |
| `shopping_list.dart` | 891 | The shopping list, kept in prefs `shopping` (items) and `shopping_known` (Walmart links remembered by name). One per store. |
| `sqlite_task_repository.dart` | 751 | The database file. The Android widget opens the same file (WidgetDb.kt): keep the name and the columns in step. |
| `task_repository.dart` | 385 | Persistence for lists and tasks. A draft with id 0 gets a new id; any other id is kept (used to restore after undo). |
| `task_store.dart` | 1,715 | App state: every list and task, held in memory (a to-do set is small) and written through to the repository. Widgets listen to it. |
| `test_run.dart` | 1,651 | The case log (Settings › Test run). Prefs: `testrun_results` (case id → result), `testrun_ideas` (typed suggestions), `testrun_sent` (suggestion key → when sent). Source for other projects' ideas: the… |
| `typing_net.dart` | 94 | Build 330: a safety net under every text box. Anything you type that gets to [minChars] is kept here (pref `typing_net`) for [keepDays] days, newest first, at most [limit], one entry per typing sessio… |
| `vault_store.dart` | 299 | Build 332: the Vault, encrypted the way password managers do it. - Your master password → Argon2id (19 MiB, 2 passes, OWASP's minimum) with a random salt → a key that only wraps the Vault's own random |
| `vibe_sync.dart` | 1,258 | A GET: (status code, body bytes). Status 0 = couldn't reach it. |
| `wishlist_store.dart` | 300 | Your wishlist for one Gaming project (pref `wishlist.<listId>`), price checks through CheapShark (no account needed), and importing your public Steam wishlist. Prices are checked when you open Modern … |

## `lib/platform/` (24 files, 3,385 lines)

| File | Lines | What it says it is |
|---|---:|---|
| `ai_key.dart` | 99 | Your own Anthropic API key for ✨ hints. It is encrypted by the Android Keystore (a key that never leaves the phone's secure hardware) and only the encrypted text is saved (pref `ai.key`). Never logged… |
| `app_updater.dart` | 150 |  |
| `apps.dart` | 50 | An app on the phone. |
| `backups.dart` | 250 | Backups: make one and save it where the user picks, restore one, and the automatic weekly backup into a chosen folder (when the app opens; nothing runs in the background). Native side: Backups.kt. |
| `bambu_lan.dart` | 205 | Reads a Bambu printer's live status over your own Wi-Fi (build 363). Read only: it subscribes to the printer's report and asks for one full report ("pushall"); it never sends a print, move, heat or an… |
| `build_watch.dart` | 30 | Reads the app's public CI runs list (no login, nothing personal sent). |
| `companion_client.dart` | 147 | Reads a paired Calm Companion's report over the home Wi-Fi (calm-companion's PROTOCOL.md). null if it can't be reached. The token is never logged. |
| `device_photo_fetch.dart` | 247 | Device photos (build 280): look one up by name on Wikipedia / Wikimedia Commons, or pick your own; then cut the device out of its background on the phone (ML Kit, nothing uploaded) and save it in the … |
| `file_vault.dart` | 348 | A file copied into the app's storage. |
| `food_lookup.dart` | 81 |  |
| `home_widget_bridge.dart` | 65 | Talks to the native home screen widget (Android: TodayWidgetProvider). On platforms without a widget every call quietly does nothing. |
| `link_fetch.dart` | 68 | Fetches the pages of pasted links (only the link is sent: no keys, no personal data) and reads their products. |
| `links.dart` | 67 | Opens tel:, smsto:, mailto:, https: and geo: links in the phone's apps. Native side: MainActivity, channel `calm_tasks/links`. |
| `note_lock.dart` | 88 | Unlocks locked notes with the phone's own lock: fingerprint, face, or its PIN / pattern / password. Once unlocked, notes stay open until the app goes to the background or [_grace] passes. |
| `notifications.dart` | 152 | Whether reminders can show: on, off (only phone Settings can change it), or ask (Android will show its prompt). |
| `parcel_tracker.dart` | 499 | One HTTP call: JSON (or nothing) back; `HttpException('<status>')` on an error status. |
| `place_search.dart` | 55 | Address suggestions while typing an appointment's Where. Only the typed text is sent (to photon.komoot.io), only while typing there, plus [near] (rough, ~10 km) so places close to you come first. |
| `plaid_connect.dart` | 30 | Opens Plaid Link (Plaid's own sign-in screens) with a link token from your server. Completes with (public token, bank name), or null if you closed it. Your bank password goes to Plaid, never to Calm T… |
| `price_search.dart` | 310 | The services prices can come from, in the order they're tried. |
| `recipe_fetch.dart` | 32 | Reads a recipe page you pasted and pulls out its ingredients. Only the link you gave is fetched; nothing about you is sent. |
| `secure_window.dart` | 33 | Keeps the screen private (no screenshots, blank in Recents) while anything holds it: locked notes. |
| `vault_key.dart` | 76 | Build 332: the phone side of the Vault (VaultKey.kt). The Vault's key wrapped by a Keystore key that only works for 20 s after you unlock with your fingerprint or screen lock; copying secrets marked s… |
| `weather_service.dart` | 254 | Where the weather comes from and the latest forecast. One per store ([WeatherService.of]). Fetched when the app opens or comes back, at most once an hour; nothing runs in the background. |
| `web_json.dart` | 49 | One HTTP call that answers with the status and the JSON body (a map, a list, or null). Never throws: no connection is status 0. |

## `lib/ui/` (7 files, 804 lines)

| File | Lines | What it says it is |
|---|---:|---|
| `app_nav.dart` | 17 | The app's navigator and messenger, for things drawn over every page (the Test Run mini checklist) that sit outside them. |
| `app_shortcuts.dart` | 255 | An app's own icon (from the phone), rounded; a plain apps icon until it loads or if the app is gone. |
| `notify_open.dart` | 60 | Build 334: opens what a tapped notification was about. Returns false if [action] isn't a notification link (or its app is gone). |
| `store_scope.dart` | 17 | Makes the [TaskStore] available below it and rebuilds dependents when it changes. |
| `theme.dart` | 176 | Fixed colors (the design's blues; themes change the ColorScheme, so screens should prefer `Theme.of(context).colorScheme`). |
| `update_scope.dart` | 19 | Makes the [AppUpdater] available below it. |
| `voice.dart` | 260 | Build 306: voice typing. Tap a mic, talk, and the words land in the text box as you speak. Android's own speech recognizer does the work (on the phone when it can); nothing is recorded or kept by us. |

## `lib/ui/appointments/` (1 files, 720 lines)

| File | Lines | What it says it is |
|---|---:|---|
| `appointments.dart` | 720 | Today's third tab: appointments. They are ordinary tasks in an "Appointments" list (so reminders, the calendar, widgets and backups all work), with the place kept as an Address detail. Their own color… |

## `lib/ui/bugs/` (9 files, 5,398 lines)

| File | Lines | What it says it is |
|---|---:|---|
| `bug_button.dart` | 564 | Build 306: names the page on top ("Gaming device page"), for the bug report's screen chip. Root pages report their tab ([rootTab]). |
| `bug_page.dart` | 1,130 |  |
| `bug_report.dart` | 471 | Build 306: a bug report is a screenshot with scribbles and a note. Share a screenshot to Calm Tasks, or tap the floating bug, and this sheet opens with the note box ready (type, or tap the mic and tal… |
| `markup.dart` | 697 | Build 306: drawing on a bug report's screenshot. Build 378 added shapes and [touch]; [eraser] and [zoom] are tools that leave no mark. Saved in drafts by name. |
| `markup_board.dart` | 878 | Build 323: the markup board from the bug report page (pens, colors with meanings, numbered marks), shared with the render page, which wears the Vibe look through [MarkupPalette]. |
| `markup_canvas.dart` | 672 | Build 378: the picture you draw on. One finger draws, two fingers zoom; with the Zoom tool one finger scrolls the picture. |
| `pen_key.dart` | 281 | Build 378: every pen and what it means, on one page. Tap Edit, then a shortcut or your own words; it's saved as you go. |
| `section_picker.dart` | 443 | Build 378: where in the app something is, picked like folders: Projects › Clay › Clay Stash. It opens on the page you came from. |
| `touch_sheet.dart` | 262 |  |

## `lib/ui/calendar/` (3 files, 1,701 lines)

| File | Lines | What it says it is |
|---|---:|---|
| `calendar_screen.dart` | 759 | Calendar with a Day / Week / Month switch. [selected] is shared with the shell so its + button adds tasks on the day being looked at. |
| `journal_ui.dart` | 517 | Which part of the calendar a task belongs to. |
| `week_grid.dart` | 425 | Week view: day headers with each day's habit dots, an "all day" row of untimed tasks, then a time grid with timed tasks as colored blocks (one hour tall; side by side when they overlap). Tap a day to … |

## `lib/ui/drafts/` (2 files, 743 lines)

| File | Lines | What it says it is |
|---|---:|---|
| `drafts.dart` | 635 | Draft ids that open filled in, without asking (Continue in the Drafts box). Each is used once. |
| `typing_watch.dart` | 108 | Build 330: follows whichever text box has focus and copies what's typed into [TypingNet] (1 s after typing stops, and when the box loses focus or the app goes to the background). Skips passwords, numb… |

## `lib/ui/focus/` (3 files, 923 lines)

| File | Lines | What it says it is |
|---|---:|---|
| `focus_bar.dart` | 129 | On Today: the focus timer while it runs (tap to open), else a small "Focus" button. |
| `focus_controller.dart` | 241 | Runs the focus timer: one for the whole app. The run is saved in prefs (`focus_run`), so closing the app doesn't lose it; on the way back, time that passed is caught up (a finished focus is still coun… |
| `focus_screen.dart` | 553 | The app's one focus timer (made in RootShell). |

## `lib/ui/food/` (7 files, 2,114 lines)

| File | Lines | What it says it is |
|---|---:|---|
| `add_food_screen.dart` | 714 | Find something to log (or, with [pick], an ingredient for a recipe): search your foods and online, scan a barcode, or pick from Recent, Favorites and Recipes. |
| `food_editor_screen.dart` | 196 | Make or change one of your own foods (from a label). Editing a food from a search saves your own copy. Pops the saved food. |
| `food_journal_screen.dart` | 484 | The food journal: one day's meals, calories and every nutrient against its goal. |
| `food_style.dart` | 182 | The food journal's own color: a warm peach. |
| `food_today_card.dart` | 85 | On Today (once the journal is used): calories left and the pinned nutrients. Tap opens the journal, + adds to the current meal. |
| `goals_screen.dart` | 185 | Daily goals for every nutrient, which ones show on the Today card and the home screen widget, and the USDA key. |
| `recipes_screen.dart` | 268 | Your recipes. |

## `lib/ui/habits/` (17 files, 10,878 lines)

| File | Lines | What it says it is |
|---|---:|---|
| `amount_dialog.dart` | 46 | Enter how much of an amount habit was done on [day]. |
| `categories_screen.dart` | 290 | Every habit category: tap to edit, + to add. |
| `edit_habit_screen.dart` | 696 | Create or edit a habit: category, name, icon, color, done-or-amount (tap size, glass look), fields to log, schedule, reminder. |
| `fitness_card.dart` | 1,330 |  |
| `goal_board.dart` | 372 | The Goals board look: cork, paper notes, pins and tape. Everything is painted once (no running animations), so it stays light on battery. |
| `goal_checkins.dart` | 858 | Tests swap this to skip the system file picker. |
| `goals_ui.dart` | 1,646 | Goals' accent: the board's warm brown (build 213; was forest green). |
| `habit_detail_screen.dart` | 377 | One habit: streak, this month at a glance (tap a day to fix it), edit, delete; progress charts and the log for habits with fields or amounts. |
| `habit_pickers.dart` | 514 | Pieces shared by the habit and category editors. |
| `habit_progress.dart` | 544 | Progress for a habit with fields: pick a field (or pace), see it over the last logs, with best / average / total. Amount habits get daily totals against the goal for the last two weeks. |
| `habit_stats.dart` | 447 | A habit's stats: strength score and best streak, the year as a heatmap, the last 12 weeks, and which weekdays go best. |
| `habit_style.dart` | 324 | Icons by [Habit.icon] / [HabitCategory.icon] index (stored: only append). |
| `habit_widgets.dart` | 716 | A ring that fills with [value] (0..1). |
| `habits_screen.dart` | 549 | The Habits tab: today's progress, then a card per habit with its last seven days. Tap a day to tick it; tap the card for its page. |
| `log_sheet.dart` | 337 | Log [habit] on [day] (or edit [entry]): its fields, an amount for amount habits, and a note. Pace shows as you type for distance + time. |
| `routine_card.dart` | 957 | Habit categories shown on Today as their own card (pref `today_cards`). |
| `water_card.dart` | 875 | Today's big card for a "glass" habit (water): a glass that fills as you tap + Glass, with a ripple each time and a cheer at the goal. Long-press for a note or a typed total. |

## `lib/ui/home/` (9 files, 7,196 lines)

| File | Lines | What it says it is |
|---|---:|---|
| `all_screens.dart` | 368 | Lists that belong to Projects or Appointments, not to Tasks. |
| `clay_today.dart` | 576 | The Clay hobby's Today card in the Craft mat look (build 328): a green cutting mat with a ruler and a light that sweeps across, a paper card taped on, clay buddies taking turns on top, the Clay Stash … |
| `daily_card.dart` | 631 |  |
| `gaming_today.dart` | 667 | Build 290: Gaming's Today card. Half warm plum (Retro), half cool indigo (Modern), split by a glowing line a little 🎮 keeps hopping across. Now Playing (Retro games first, then Modern) and Devices scr… |
| `hobby_starter_ui.dart` | 209 | "Your hobbies, ready to go" (build 273): pick the starter hobbies you want (all picked) and add them in one tap. Each opens its own page. Hidden once they're all there, or with ✕ (pref `hobby.starter.… |
| `hobby_today.dart` | 885 |  |
| `home_screen.dart` | 2,934 | "Today": greeting, list filter chips, and tasks grouped into Overdue / Today / Tomorrow / Upcoming / Anytime (grouped by project / list). |
| `print_today.dart` | 361 | Build 381 (render r-cards-vibe-layout): 3D printing's Today card in the vibe-code layout, on the build plate. One ring per print (filled with its stages), then your printers; tap one for its panel. A … |
| `ring_card.dart` | 565 | Build 381 (render r-cards-vibe-layout, approved): every hobby card on Today uses the vibe-code card's layout. The icon pops out of the top edge, then the title in the project's own font, a "//" summar… |

## `lib/ui/hub/` (4 files, 1,384 lines)

| File | Lines | What it says it is |
|---|---:|---|
| `all_projects_screen.dart` | 143 | Tools › Projects: every project, searchable, with progress and status. |
| `all_tasks_screen.dart` | 277 |  |
| `home_tools.dart` | 311 | How a tool shows on Home: a pill in the row, a card, or not at all. |
| `tools_hub.dart` | 653 | One tool on the Tools page. |

## `lib/ui/ink/` (2 files, 780 lines)

| File | Lines | What it says it is |
|---|---:|---|
| `drawing_screen.dart` | 556 | Ink colors: the usual pen colors plus a few brights. |
| `ink_painter.dart` | 224 | Drawings sit on paper that is always light, in dark mode too, so the ink keeps its colors (black ink stays readable). |

## `lib/ui/lists/` (5 files, 1,228 lines)

| File | Lines | What it says it is |
|---|---:|---|
| `archive.dart` | 111 | Archives [list] (with Undo) or brings it back. |
| `edit_list_sheet.dart` | 307 | An area's projects take [to]'s shade matching the one they had of [from] (build 255). |
| `list_detail_screen.dart` | 246 | One list: its own tasks, then each sub-list's tasks under a header. `listId` null = Inbox. |
| `lists_screen.dart` | 453 | Every list, nested under its parent, with open-task counts. |
| `reorder_lists_screen.dart` | 111 | Drag lists into order, one level at a time: [parentId] null is the top level; a list with lists inside opens the same page for those. |

## `lib/ui/money/` (2 files, 1,443 lines)

| File | Lines | What it says it is |
|---|---:|---|
| `money_screen.dart` | 1,097 |  |
| `money_setup.dart` | 346 | Banks and the private server: the step-by-step setup, your server's address + app key, linked banks, and the lock. |

## `lib/ui/notes/` (7 files, 3,679 lines)

| File | Lines | What it says it is |
|---|---:|---|
| `folder_widgets.dart` | 315 | A picked folder; [folderId] null = no folder. |
| `jokes_quotes.dart` | 475 |  |
| `note_editor_screen.dart` | 1,208 | Quill still themes itself from Flutter's built-in material library. |
| `note_style.dart` | 89 | Note card colors (soft; mixed into the surface so they suit dark mode). |
| `notes_screen.dart` | 909 | Which notes the Notes tab shows: all, one folder (and its subfolders), or the projects' notes. Shared so the + button adds to the open folder. |
| `pdf_note.dart` | 296 | Lets the user pick a PDF, keeps a copy and counts its pages. Null if canceled. |
| `voice.dart` | 387 | Records a voice note into the notes' audio folder. Returns it as an attachment, or null if canceled or the microphone isn't allowed. |

## `lib/ui/places/` (1 files, 599 lines)

| File | Lines | What it says it is |
|---|---:|---|
| `saved_places.dart` | 599 | Icons a saved place can have (keys are stored). |

## `lib/ui/plants/` (1 files, 973 lines)

| File | Lines | What it says it is |
|---|---:|---|
| `plants_screen.dart` | 973 |  |

## `lib/ui/projects/` (60 files, 45,600 lines)

| File | Lines | What it says it is |
|---|---:|---|
| `app_picker.dart` | 145 | Swappable in tests. |
| `app_standards_ui.dart` | 830 |  |
| `battery_cell.dart` | 731 | Build 338 (render r-device-battery, option A): a device's battery from Calm Companion's health report, shown as a glass cell beside it on its page and as a ring + % pill on its Today tile. |
| `battery_page.dart` | 648 | Build 340 (render r-battery-page): tap the battery beside a device and this pops up: the big battery (pixel art in Retro, the liquid cell in Modern), time left / time to full, the last 6 hours, its st… |
| `build_rings.dart` | 1,099 | Build 342 (render r-build-rings): a ring per build on CI plus the newest finished one. Tap a ring: its steps and its own changelog below (not always the newest build's). Build 357 (render r-vibe-whats… |
| `clay_board.dart` | 1,648 | The Clay page's Craft mat look (build 353, render r-clay-redesign, pick 2B "Mat board"): the page sits on a green cutting mat, cards are paper, and pieces are paper cutouts in stage columns that slide… |
| `clay_buddy.dart` | 375 | The Clay card's buddies (build 328): a clay frog, a pink blob and a snail, in random turns, one per 6 s loop. Drawn like stop-motion clay: moves in 1/8 s steps and the shape "boils" (shifts a hair eac… |
| `clay_drawing.dart` | 143 | Build 359: a ✨ drawing (see [ClayShape]) painted as soft, shaded clay. It pops in with a little bounce the first time it shows. |
| `clay_library.dart` | 1,493 | The Clay Library (build 326): your clay by brand › line › color, with every catalog color as a clay ball. A brand dropdown (★ primary first), line chips, filters, and a sheet per color (how many, runn… |
| `clay_piece_parts.dart` | 1,005 | Build 355 (render r-clay-full-flow): what a piece page knows beyond its stage. Photos of each step (the newest is the piece's picture, else an inspo picture), piece types with starter steps, parts wit… |
| `clay_plan_ui.dart` | 415 | Build 359: ✨ "How to make this" on a piece's parts tab. Without a key it shows the built-in basics for the kind of piece; "✨ Plan it with Claude" fills in the parts (with shape drawings in your stash … |
| `clay_shelf.dart` | 855 | The Clay Stash shelf (build 361): clay packets hanging on hooks over wooden shelves, drawn with their true finish (speckles, pearl sheen, metallic shine, glitter, see-through translucent), plus scanni… |
| `clay_ui.dart` | 1,062 | Whether [listId]'s page gets the Clay panel: it wears the clay or pottery-wheel theme (its own, its name's or its hobby's). |
| `coming_up.dart` | 981 | Chip label, chip background, text color for a build's stage. |
| `device_here.dart` | 825 | Build 312: the device page's storage and "On this device" shelf, all from Calm Companion, and the Calm Companion logo in place of "cc". |
| `device_hero.dart` | 824 | The top of a device's page (build 280): its real photo (looked up by name, or your own) floating in a wobbly color blob, or the drawing until there is one. Chips and stats pop in with a springy oversh… |
| `device_photo_editor.dart` | 268 | Build 294: edit a device's picture in place: move and zoom to crop, turn, flip, and make it bigger or smaller on the page. Saves a new PNG (and the size) through [save]. |
| `device_sections.dart` | 1,292 | Build 286: the device page's sections, in the order you choose. |
| `device_tile.dart` | 282 | Build 308: how many games are on [d]: what cc found installed (or the titles it reported) plus games you marked as on it. |
| `game_case_hero.dart` | 266 | Build 296: the top of a game page. The case that flew in from the shelf swings open, the disc (with the cover printed on it) slides out and spins; a cart just lifts out. Over the blurred cover art. |
| `game_media.dart` | 450 | Build 296: games as physical media. Every piece shows the game's cover art and, where the store has one, its logo instead of plain text. |
| `game_shelf.dart` | 753 | Build 296: the Game shelf. Every game on the device as physical media on lit shelves: store games are cases, ROMs are carts, small carts or discs. Tap one to open it (the case flies into the game page… |
| `gaming_device_page.dart` | 810 | One device's page (build 259): picture, vibe, what it's for, specs (filled from the catalog or Calm Companion), storage, software with update badges, games on it, accessories and notes. |
| `gaming_game_page.dart` | 960 | One game's page (build 259): art header, stat tiles, Stuck?, Best way to play (a grade per device with settings), links, button setups, where it's installed, where you left off, and Play / Finished / … |
| `gaming_look.dart` | 974 | The Gaming page's two looks (build 282): Emulation is retro (pixel font, 16-bit colors, chunky borders with hard shadows, CRT scanlines, pixels rising in steps); Modern is a gamer HUD (cut corners, es… |
| `gaming_today.dart` | 62 | A gaming project with something in Playing now. Only on the gaming page's own card (build 261: a Gaming hobby shows a hobby card instead). |
| `gaming_ui.dart` | 1,373 |  |
| `gaming_widgets.dart` | 555 | Gaming pages: any page wearing the Arcade theme (a project or hobby named "Gaming", "Games"…, or picked by hand). |
| `glow_icons.dart` | 625 | Build 290: Gaming's "Glow line" icons. Rounded outlines with a soft neon glow, drawn in the app (no emoji). Cyan on Modern, orange on Retro. |
| `hint_chat_screen.dart` | 842 |  |
| `hobby_kit_ui.dart` | 545 |  |
| `hold_refresh.dart` | 74 | Press and hold a project's logo to check GitHub for everything now: status note, builds, release, Test Run cases, logo (build 227). The logo spins gently while it checks. |
| `idea_flow.dart` | 1,667 | Build 347 (renders r-idea-steps, r-ideas-fields-4): ideas go Idea → Discussion → Planned → Finished inside each app's page. This file has the Add an idea sheet (also in the + bubble), the 4-dot |
| `idea_page.dart` | 266 | One project idea, with questions that help it grow: why, what it solves, what done looks like, what it takes, a first step… plus how excited you are, how big it is, and where it stands. A Spark button |
| `logo_crop.dart` | 228 | The logo slot's corner rounding (as a part of its size). |
| `page_sections.dart` | 221 | Build 332: a hobby page's own sections (Gaming's Backlog, Wishlist…) can be reordered and removed like any field, per mode. Pref `sections.<listId>.<mode>` = {"o": order, "h": hidden}. |
| `page_theme_ui.dart` | 1,020 | The theme [listId]'s page wears: its own choice, else its name, else its hobby's (so a hobby's projects all match). null = plain. |
| `panel_home.dart` | 37 | Themes that come with a page of their own (Gaming, Clay, 3D printing, Plants). |
| `plan_editor.dart` | 537 | Edit what's planned for each build (build 263): drag to reorder or move between builds, add, remove; 5 things a build at most. Claude's plan is in the app's repo (read-only here), so your version is k… |
| `print_ui.dart` | 2,556 |  |
| `project_board.dart` | 308 | Whether a project shows as a board (pref `proj.board.<id>`). |
| `project_card_test_run.dart` | 231 | Build 253: Test Run shortcuts in a Vibe code project's Today card header (Idea, Bug, Ideas, next build), all for that project. |
| `project_extras_ui.dart` | 1,845 | Asks for a research link / finding. Returns (title, url, note). |
| `project_logo.dart` | 302 | A project's own picture (e.g. the app's icon), pref `logo.<listId>`: a file under the app's `logos` folder, chosen from the phone. |
| `project_screen.dart` | 1,753 | A project: a stack of blocks you choose and order (task lists, shopping lists, notes, files), under its area. |
| `project_test_run.dart` | 208 | A Vibe code project's Test Run on its page: the newest build and how it went, with shortcuts into that project's Test Run (new idea, bug, suggestions, testing, changelog). |
| `question_box.dart` | 233 | Claude is waiting on an answer (build 219), with a hand. Build 318: questions are orange and renders to review are blue. |
| `render_review.dart` | 1,316 | Build 318: renders (mockups) Claude posts for you to look at, pick from and answer, listed in the repo's `.calm/status.json`. Blue hand = a render waits; orange hand = a question. |
| `self_update.dart` | 122 | Calm Tasks' own Download button (build 241): downloads the new build right here and opens Android's installer, like App Shortcuts, instead of sending you to Settings. Fills with progress while it down… |
| `shelf_page.dart` | 273 | Opens a shelf game: its page if you have it, else it's added first (as it sits on the shelf: case = Modern, cart/disc = Retro). |
| `stores_screen.dart` | 422 | Opens the Stores screen. |
| `supplies_ui.dart` | 1,102 |  |
| `vibe_history.dart` | 489 | Build 342 (render r-build-history, option C): every build of the app, newest first, with what changed in it, and a way back to one. |
| `vibe_hobby.dart` | 1,888 | Vibe Coding as a hobby (build 263): one card on Today with the apps in a row (tap = its info in the card, tap again = its page), and a page with Building / Testing over an animated code background. |
| `vibe_look.dart` | 667 | Build 310: Vibe Coding's looks. Terminal (the default): monospace, green phosphor, paths and comments. Neon IDE: code-colored status lines on deep purple. Classic: the look from before. Every feature … |
| `vibe_panel.dart` | 1,002 |  |
| `vibe_tabs.dart` | 1,064 | Build 336: an app's page in Vibe Coding has tabs (render r-vibe-merge-v4). Build 347 (render r-idea-steps): Current (Decide now, then the builds), Ideas (every idea and bug with its 4-step |
| `vibe_themes.dart` | 433 | Build 344: asks Claude (the user's own key, ✨ settings) for 3 themes from the typed words. Only the words (and, for "More like this", the picked theme's colors) are sent, only to api.anthropic.com; on… |
| `wishlist_page.dart` | 1,204 | The Gaming page's list (where the wishlist lives), or null. |
| `wishlist_ui.dart` | 996 | 💸 Wishlist on the Modern side (build 265): each game's cheapest price across official stores, the lowest ever, your price to wait for, and a notification when it drops. Checks itself every 6 hours whe… |

## `lib/ui/related/` (1 files, 558 lines)

| File | Lines | What it says it is |
|---|---:|---|
| `related_card.dart` | 558 | What an entry is, for the Related card. |

## `lib/ui/search/` (1 files, 353 lines)

| File | Lines | What it says it is |
|---|---:|---|
| `search_screen.dart` | 353 | Search tasks (titles, notes, details, subtasks) and Notes. Empty: your #tags; "#gym": tags starting that way. "#changelog" (or "#change", "#changes") first: only the Test Run |

## `lib/ui/settings/` (13 files, 10,254 lines)

| File | Lines | What it says it is |
|---|---:|---|
| `appearance_screen.dart` | 609 | Settings → Appearance: color theme, light / dark, true black, and the home screen widgets' colors and see-through level. |
| `backup_ask.dart` | 46 | Build 273 (after builds 263-267 crashed and an uninstall lost everything): asks once where daily backups go. A folder outside the app (Documents, Downloads…) survives an uninstall. Pref `backup.asked`… |
| `backup_card.dart` | 318 | Settings → Backup: back up now, restore, automatic daily backup. |
| `build_changelog.dart` | 549 |  |
| `build_verdict.dart` | 783 |  |
| `report_route.dart` | 241 | Where a test result goes: with the project's next build (the cart), to its Claude chat now, or Test Run › Suggestions for later. |
| `run_theme.dart` | 86 | The color a project's pages take: picked from its icon (cached in pref `logo.seed.<id>` as `<logo path>\|<argb>`), else the list color. |
| `settings_screen.dart` | 446 | Version, updates, appearance, reminders. |
| `test_run_bits.dart` | 1,322 | The route that shows where an idea came from (`task:12`, `note:4`, `habit:3`, `log:9`, `plant:<id>`…), or null (typed in Test Run, or gone since). |
| `test_run_home.dart` | 1,823 |  |
| `test_run_link.dart` | 44 | "Idea or bug? Add it to Test Run" at the bottom of a page: genius can strike anywhere. Opens a quick sheet; the entry is filed under [page]. |
| `test_run_player.dart` | 671 |  |
| `test_run_screen.dart` | 3,316 |  |

## `lib/ui/tags/` (3 files, 995 lines)

| File | Lines | What it says it is |
|---|---:|---|
| `tag_text.dart` | 280 | A text field controller that colors #tags as you type. |
| `tags_screen.dart` | 311 | Every #tag in use, with how many things have it. |
| `tags_section.dart` | 404 | The Tags section of an entry (task, appointment, note, habit…): one line of pills (this entry's tags first, then the most used), and a "⋯ +n" pill that opens the rest, with search. Tapping a pill adds… |

## `lib/ui/task/` (3 files, 1,615 lines)

| File | Lines | What it says it is |
|---|---:|---|
| `subtask_list.dart` | 463 | Asks for a date / time and saves it. A new time gets an on-time reminder; no date, none. |
| `task_detail_screen.dart` | 801 | One task: title, when / list / priority, subtasks (renamed in place, dragged to reorder, each opens its own page, to any depth) and a note. Edits save as you type. |
| `task_fields_card.dart` | 351 |  |

## `lib/ui/tools/` (8 files, 5,325 lines)

| File | Lines | What it says it is |
|---|---:|---|
| `heb_check.dart` | 164 | H-E-B's red. |
| `link_import_screen.dart` | 441 |  |
| `package_page.dart` | 792 | The package's journey: a track with four stops (label, on the way, out for delivery, home) and the package riding along it. It slides to its place once when shown or when the status changes (with a li… |
| `packages_screen.dart` | 823 |  |
| `shop_extras.dart` | 1,033 | A store's round badge: its color with its first letter. |
| `shop_tabs.dart` | 106 | Shopping: the list and packages as two tabs. The Today shortcut for packages still opens straight on Packages. |
| `shopping_screen.dart` | 1,649 |  |
| `tools_bar.dart` | 317 | The pills this row always had (their own live labels). |

## `lib/ui/trash/` (1 files, 754 lines)

| File | Lines | What it says it is |
|---|---:|---|
| `trash_screen.dart` | 754 | Each section's color and icon in the Trash can. |

## `lib/ui/vault/` (1 files, 1,205 lines)

| File | Lines | What it says it is |
|---|---:|---|
| `vault_screen.dart` | 1,205 |  |

## `lib/ui/weather/` (3 files, 1,725 lines)

| File | Lines | What it says it is |
|---|---:|---|
| `screen_weather.dart` | 316 | Weather over the whole Today page (build 215): raindrops landing on the "glass" and sliding down, snowflakes drifting with a little drift building at the bottom, or gusts and tumbling leaves on a wind… |
| `weather_effects.dart` | 763 |  |
| `weather_widgets.dart` | 646 |  |

## `lib/ui/widgets/` (24 files, 6,001 lines)

| File | Lines | What it says it is |
|---|---:|---|
| `add_anything.dart` | 503 | Build 257: what the + sheet keeps. |
| `add_menu.dart` | 492 | One choice in an add menu. |
| `api_low_banner.dart` | 128 | Today: an amber card while one of your API keys is running low (one bounce when it appears; × hides it until the next month). |
| `big_add_button.dart` | 151 | Today's three views each have their own color (tab and New button). |
| `bouncy.dart` | 168 | Light, bubbly touch: the child squishes a little while pressed and springs back with a small wobble when let go. Doesn't take the touch: taps, long-presses and swipes still reach the child. A finger t… |
| `bubble_card.dart` | 170 | The bubbly card look of the water and hygiene cards, for everything: a soft wash of [tint] fading through lavender, a glossy shine in the corner, a pearly edge and a colored shadow. A drop-in for [Car… |
| `check_circle.dart` | 164 | The round (task) or rounded-square (subtask) tick box. Ticking it pops the box and sends out a little burst of dots, with a light buzz. 44 px touch target. |
| `color_picker.dart` | 230 | A grid of colors (families across, light to deep down) plus any custom color. Used for lists, habits and categories. |
| `copy_text.dart` | 39 | Puts [text] on the clipboard and says so. |
| `drag_bar.dart` | 74 | The one drag handle used everywhere things can be put in order (build 217). Only the handle moves a row, and only after holding it a moment, so scrolling or tapping never moves anything by accident. |
| `file_tile.dart` | 184 | One attached file: thumbnail or type icon, name, size; tap opens it in the phone's viewer, the bin removes it (after asking). [onTask] names the task it's on, in a project's Files. |
| `keep_place.dart` | 299 | A screen that shows one of many things (a project, a list) names its place, so each one remembers its own scroll position. |
| `pickers.dart` | 836 | The answer of [pickList]: `listId` null = Inbox; [appointment] = make it an appointment (the caller moves it to the Appointments list). |
| `quick_add_sheet.dart` | 336 | Opens the quick-add sheet. New tasks default to [day] (else Today, or no date with [someday]) and to [listId]. |
| `reminder_permission.dart` | 24 | After a reminder is set: asks Android for permission if it still can, and if notifications are off, says so with a way to turn them on. |
| `repeat_picker.dart` | 254 | Picked repeat rule; [repeat] null = doesn't repeat. |
| `scanner.dart` | 106 | Opens the camera and returns the first barcode / QR code it reads (null if closed). The camera runs only while this screen is open. |
| `scroll_slosh.dart` | 123 | Scrolling anywhere in the app nudges fluid-ish widgets (the water glass, the routine orb, and any later ones): they read [ScrollSlosh.of] and drive a [Slosh] spring with it. Nothing ticks unless somet… |
| `search_button.dart` | 23 | The magnifier at the top of each main screen. |
| `shortcut_dock.dart` | 587 | One dock shortcut: an app on the phone or a website. |
| `task_tile.dart` | 579 | A task card: tick box, title, and a quiet line of details (list, subtasks, note, date/time, priority). Swipe left past halfway = delete (with undo); there is no swipe to tick. |
| `update_card.dart` | 113 | A quiet card on the Today screen when a newer build is out: Update → download with progress → Android's installer. |
| `update_controls.dart` | 79 | "Calm Tasks · Build N" and Check for updates / Update, with the download bar. In Settings and on Test Run's Home (build 213). |
| `when_picker.dart` | 339 | Morning / Afternoon / Night: what each means is set in Settings (prefs `time_morning`, `time_afternoon`, `time_night`, in minutes). |

## `android/app/src/main/kotlin/com/calmtasks/calm_tasks/` (28 files, 5,522 lines)

| File | Lines | What it says it is |
|---|---:|---|
| `Apps.kt` | 48 |  |
| `Backups.kt` | 179 |  |
| `Bake.kt` | 140 |  |
| `BatteryWatch.kt` | 150 |  |
| `BuildBell.kt` | 135 |  |
| `CalendarIds.kt` | 198 |  |
| `CalendarWidgetProvider.kt` | 357 |  |
| `CalendarWidgetService.kt` | 121 |  |
| `Dates.kt` | 56 |  |
| `Focus.kt` | 158 |  |
| `FoodWidgetProvider.kt` | 241 |  |
| `Habits.kt` | 260 |  |
| `HabitsWidgetProvider.kt` | 324 |  |
| `MainActivity.kt` | 704 |  |
| `PlantWidgetProvider.kt` | 398 |  |
| `ReminderReceiver.kt` | 218 |  |
| `Reminders.kt` | 183 |  |
| `SecretBox.kt` | 56 |  |
| `SystemReceiver.kt` | 32 |  |
| `TodayWidgetProvider.kt` | 110 |  |
| `TodayWidgetService.kt` | 88 |  |
| `VaultKey.kt` | 120 |  |
| `VibeWidgetProvider.kt` | 95 |  |
| `WaterWidgetProvider.kt` | 398 |  |
| `WeatherLocation.kt` | 116 |  |
| `WidgetDb.kt` | 279 |  |
| `WidgetStyle.kt` | 268 |  |
| `Widgets.kt` | 90 |  |

