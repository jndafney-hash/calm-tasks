# 5. Reusable engines, components, animations and assets

Everything in `lib/core/` is pure Dart, with no Flutter or Android, and is
tested. It can be copied into a new Flutter or Dart project as is (only its
`models.dart` types come along). The UI pieces depend on `material_ui` and
the app's theme helpers.

## 5.1 Engines and utilities (pure Dart, `lib/core/`)

| Engine | File(s) | What it gives you | Tests to bring with it |
|---|---|---|---|
| Task trees and buckets | `task_logic.dart`, `models.dart` | Overdue / Today / Tomorrow / Upcoming / Anytime buckets, ordering, nested list trees, subtask trees, project summaries (progress, next up, overdue), search | `task_logic_test.dart`, `task_store_test.dart`, `subtasks_test.dart` |
| Smart quick add | `smart_add.dart` | Parses dates, times, repeats from free text ("every 1st 9am", "next Tue"), with highlight ranges | `smart_add_test.dart` |
| Repeats | `repeat.dart` | Repeat rules, the next date, text encoding (`w1:1,4`) | `repeat_test.dart` |
| Dates and calendar | `dates.dart`, `calendar.dart` | Day maths with no intl dependency, week start per locale, per-day lookups | `dates_test.dart`, `calendar_test.dart` |
| Tags | `tags.dart` | `#tag` reading from any text | `tags_test.dart` |
| Habits | `habits.dart`, `habit_log.dart`, `goals.dart`, `goal_words.dart` | Due-on rules, streaks, strength score, weekday rates, logged fields and pace, goals with tips | |
| Nutrition | `nutrition.dart` | 28 nutrients, US daily values, recipes per serving | |
| Focus timer | `focus.dart` | Wall-clock-safe countdown model | |
| Themes | `theme_palette.dart`, `palette.dart`, `page_theme.dart`, `vibe_palette.dart` | Whole palette from one hue (`ThemePreset.fromColor`), list colors, hobby page themes chosen by name ("Clay" → clay) | |
| Hobby kits | `hobby_kit.dart` | Pages built from card types with two modes: the general engine behind Plants and 3D printing | |
| Gaming | `gaming.dart`, `library.dart`, `game_media.dart`, `wishlist.dart`, `device_photo.dart`, `battery_history.dart` | Devices, games, grades per device, store libraries (Steam/Xbox parsers), media types, price compare, battery time-left | |
| Clay | `clay.dart`, `clay_catalog.dart`, `clay_shapes.dart`, `clay_stash.dart`, `clay_ai.dart` | Pieces and stages, color catalog, shape drawings, true color from a photo, AI request/response shapes | |
| 3D printing | `print3d.dart` | Prints, spools, printers, Bambu status parser | |
| CI and vibe | `build_progress.dart`, `build_history.dart`, `vibe.dart`, `renders.dart`, `testrun.dart` | GitHub Actions runs → build stages and ETAs, release history, status-note parsing, renders, Test Run cases | |
| Money | `money.dart` | Ledger merge that keeps the user's edits, Plaid category map, merchant rules, health score, recurring detection | |
| Vault format | `vault.dart` (+ `data/vault_store.dart`) | Password-manager data model; Argon2id + AES-256-GCM envelope | |
| Shopping and parcels | `shopping.dart`, `shop_stores.dart`, `shop_options.dart`, `supplies.dart`, `link_import.dart`, `parcels.dart` | Store search links, Walmart cart links, product page parsing, carrier detection from a tracking number | |
| Built-in content | `daily_lines.dart` (jokes/quotes, stable ids), `assets/plants/guide.json` | Offline content | |

Data-layer pieces worth keeping:
- `backup.dart` and `backup_crypto.dart`: a documented, versioned file format.
- `typing_net.dart` and `drafts.dart`: nothing typed is ever lost.
- `api_limits.dart`: tracks how much of a limited API is left.
- The `MemoryTaskRepository` test double.

## 5.2 UI components (`lib/ui/widgets/` and others)

| Component | File | Notes |
|---|---|---|
| `BubbleCard`, `BubbleIcon` | `widgets/bubble_card.dart` | The signature card: tint wash, shine, colored shadow |
| `Bouncy` | `widgets/bouncy.dart` | Squish on press, spring back with a wobble; lets go when scrolling starts |
| `PopIn`, `CheckCircle` + `BurstPainter` | `widgets/` | New-item pop, tick with a dot burst |
| `ProjectRingCard`, `RingItem`, `RingPainter`, `AddRing` | `home/ring_card.dart` | The "vibe-code layout" card (header, pop-out icon, summary, rings, panel), themed by `RingCardLook` |
| Color picker | `widgets/color_picker.dart` | Color families grid + custom HSL |
| Quick add sheet, when/repeat pickers | `widgets/quick_add_sheet.dart`, `when_picker.dart`, `repeat_picker.dart` | |
| Task tile with half-way swipe | `widgets/task_tile.dart` | |
| Scanner | `widgets/scanner.dart` | Camera only while open |
| Shortcut dock, app icons | `widgets/shortcut_dock.dart`, `ui/app_shortcuts.dart` | |
| Tag text field and chips | `tags/tag_text.dart` | Colors tags while typing |
| Voice typing mic | `ui/voice.dart` | |
| Drawing canvas | `ink/drawing_screen.dart`, `ink_painter.dart` | Pressure, stylus-only mode, PDF page backgrounds |
| Markup canvas (bug reports) | `bugs/markup_canvas.dart`, `markup_board.dart` | Draw, zoom, shapes, eraser |
| Water glass, fill level | `habits/water_card.dart`, `core/fill_level.dart` | Volume-correct fill height |
| Battery cell | `projects/battery_cell.dart` | Glass cell, liquid, charging, empty "pair" state |
| Build rings, coming-up chips | `projects/build_rings.dart`, `coming_up.dart` | |
| Weather sky | `weather/weather_effects.dart` | Animated sky backdrop |
| Themed headers and backdrops | `projects/page_theme_ui.dart` | Per-motif painters: code typing, pixels, clay, wheel, printer, terrarium, yarn, leaves |
| Glow icons | `projects/glow_icons.dart` | Neon outline icon set drawn in code |
| Goal board | `habits/goal_board.dart` | Cork, paper, pins, tape, painted once |
| Game shelf and media | `projects/game_shelf.dart`, `game_media.dart`, `game_case_hero.dart` | Cases, carts, discs; the case swings open |
| Clay drawings, shelf, buddies | `projects/clay_drawing.dart`, `clay_shelf.dart`, `clay_buddy.dart` | |
| `PrintIn` | `projects/print_ui.dart` | Reveals layer by layer with a nozzle line |
| Focus dial | `focus/focus_screen.dart` (`_DialPainter`) | |

## 5.3 Animation rules that go with them

- Every motion widget uses `AnimationBehavior.preserve`. Battery saver had hidden animations on the user's phone.
- Motion stops only for the phone's "Remove animations" setting (`MediaQuery.disableAnimationsOf`) and in tests (`FLUTTER_TEST`, so `pumpAndSettle` settles).
- Keep it cheap: a `RepaintBoundary` around painters, one controller per widget, and hidden tabs under `TickerMode(false)`.
- The user's standing rule (build 357): **projects and their cards keep their animations**. Don't remove motion for battery without asking.

## 5.4 Visual assets

- **Fonts** (`assets/fonts/`, each with its OFL license file):
  - Inter 400/500/600 and Manrope 600/700/800.
  - JetBrainsMono Regular/Bold.
  - PressStart2P.
  - ChakraPetch 600/700/700i.
  - Modak, and Fredoka (variable).
- **Built-in data:** `assets/plants/guide.json` (plant care) and `assets/testrun/cases.json` (Test Run cases, rev 5).
- **Icons:** Material icons, plus indexes stored by habits (`habitIcons`, append-only). Glow icons are drawn in code. The app icon is under `android/app/src/main/res/mipmap-*`.
- **Mockups:** 50+ design renders in `.calm/renders/*.webp`, the history of every approved look (e.g. `r-cards-vibe-layout`, `r-clay-redesign`, `r-gaming-device-pics`, `r-print-throughout`). Useful as a design reference for v1.0.
- **Widget artwork:** `android/app/src/main/res/` (`widget_shape_*`, layouts) and `WidgetArt` bitmaps (in `WidgetStyle.kt`).
