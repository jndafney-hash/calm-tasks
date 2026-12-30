# Appendix B: Settings and preference keys

Most feature data beyond the SQLite tables lives as JSON strings in the `settings` table, read with `TaskStore.pref(key)` (stored as `pref.<key>`) and written with `setPref`. Keys found by a text search of `lib/` (keys built from variables are not all listed; `<id>` marks a per-item suffix).

**Keys that hold secrets or keys (values never documented):** `ups_id`, `ups_secret`, `fedex_id`, `fedex_secret`, `ship24_key`, `usda_key`, `serp_key`, `serper_key`, `money_key`, `backup_key`, `vault.v1` (encrypted vault). The Anthropic key and GitHub token are not prefs: they are sealed by the Android Keystore (`platform/ai_key.dart`, `SecretBox.kt`).

| Key | Used in |
|---|---|
| `alltasks.show` | ui/hub/all_tasks_screen.dart |
| `alltasks.sort` | ui/hub/all_tasks_screen.dart |
| `api.dismissed.<id>` | data/api_limits.dart |
| `appt_list` | data/shopping_list.dart, data/task_store.dart, ui/appointments/appointments.dart, ui/widgets/pickers.dart |
| `area.kind.<id>` | ui/home/home_screen.dart |
| `backup.asked` | ui/settings/backup_ask.dart |
| `backup_error` | platform/backups.dart |
| `backup_folder_name` | platform/backups.dart |
| `backup_key` | platform/backups.dart |
| `backup_last` | platform/backups.dart |
| `backup_last_manual` | platform/backups.dart |
| `backup_tree` | platform/backups.dart |
| `bar_slot` | app.dart, ui/hub/tools_hub.dart |
| `blocks.<id>` | ui/projects/clay_library.dart, ui/projects/project_screen.dart |
| `bug.button` | ui/bugs/bug_button.dart |
| `bug.pos` | ui/bugs/bug_button.dart |
| `builds.newest_first` | ui/projects/vibe_panel.dart |
| `clay.<id>` | ui/projects/clay_ui.dart |
| `clay.mode.<id>` | ui/projects/clay_ui.dart, ui/projects/page_theme_ui.dart |
| `clay.renamed383` | ui/projects/clay_ui.dart |
| `daily.pick.<id>` | data/daily_picks.dart |
| `daily.rate` | data/daily_picks.dart |
| `daily.recent.<id>` | data/daily_picks.dart |
| `draft.<id>` | ui/projects/render_review.dart, ui/widgets/keep_place.dart |
| `draft.bug.page` | ui/bugs/bug_page.dart |
| `drafts_box` | data/drafts.dart |
| `fedex_id` | platform/parcel_tracker.dart |
| `fedex_secret` | platform/parcel_tracker.dart |
| `fitness.offer` | ui/habits/habit_widgets.dart |
| `focus_plan` | ui/focus/focus_controller.dart |
| `focus_run` | ui/focus/focus_controller.dart |
| `gaming.<id>` | data/library_store.dart, ui/projects/gaming_widgets.dart |
| `gaming.library.at.<id>` | data/library_store.dart |
| `gaming.mode.<id>` | ui/projects/gaming_widgets.dart, ui/projects/page_theme_ui.dart |
| `gaming.steamid` | data/library_store.dart, data/wishlist_store.dart, ui/projects/stores_screen.dart, ui/projects/wishlist_page.dart, ui/projects/wishlist_ui.dart |
| `goal.<id>` | data/goals.dart, data/task_store.dart, ui/home/home_screen.dart, ui/widgets/pickers.dart |
| `goals_moved` | data/goals.dart |
| `habit.reminders.<id>` | ui/habits/edit_habit_screen.dart |
| `habit_goals` | data/goals.dart |
| `habits.tab` | ui/habits/habits_screen.dart |
| `hints.spoilers` | ui/projects/hint_chat_screen.dart |
| `hobby.starter.hide` | ui/home/hobby_starter_ui.dart |
| `home.<id>` | ui/hub/home_tools.dart |
| `home.collapsed.habits` | ui/habits/habit_widgets.dart |
| `home.collapsed.productivity` | ui/home/home_screen.dart |
| `icon.<id>` | ui/projects/project_logo.dart |
| `ink_pen_only` | ui/ink/drawing_screen.dart |
| `journal` | data/journal.dart |
| `kit.<id>` | ui/projects/hobby_kit_ui.dart |
| `kit.mode.<id>` | ui/projects/hobby_kit_ui.dart |
| `lines.saved` | data/saved_lines.dart |
| `logo.<id>` | data/vibe_sync.dart, ui/projects/project_logo.dart |
| `logo.seed.<id>` | ui/settings/run_theme.dart |
| `money.accounts` | data/money_store.dart |
| `money.cursors` | data/money_store.dart |
| `money.items` | data/money_store.dart |
| `money.ledger` | data/money_store.dart |
| `money.lock` | data/money_store.dart |
| `money.rules` | data/money_store.dart |
| `money.scores` | data/money_store.dart |
| `money.synced` | data/money_store.dart |
| `money_key` | data/money_store.dart, ui/money/money_setup.dart |
| `money_server` | data/money_store.dart |
| `notes_view` | ui/notes/notes_screen.dart |
| `nutri_card` | data/nutrition_store.dart |
| `nutri_goals` | data/nutrition_store.dart |
| `nutri_today` | data/nutrition_store.dart |
| `overdue.open` | ui/home/home_screen.dart |
| `parcels` | data/task_store.dart, platform/parcel_tracker.dart |
| `parcels.sort` | ui/tools/packages_screen.dart |
| `place.<id>` | ui/widgets/keep_place.dart |
| `places_loc_asked` | platform/weather_service.dart |
| `plants` | data/plants.dart, data/task_store.dart |
| `plants_watered` | data/plants.dart |
| `price.cache` | platform/price_search.dart |
| `price.limit.serpApi` | data/api_limits.dart |
| `price.limit.serper` | data/api_limits.dart |
| `price.out.<id>` | platform/price_search.dart |
| `price.out.serpApi.<id>` | data/api_limits.dart |
| `price.quota.serpApi` | data/api_limits.dart |
| `price.used.<id>` | platform/price_search.dart |
| `print.<id>` | ui/projects/print_ui.dart |
| `print.mode.<id>` | ui/projects/print_ui.dart |
| `print.pin.<id>` | ui/projects/print_ui.dart |
| `proj.board.<id>` | ui/projects/project_board.dart |
| `proj.budgetcap.<id>` | data/project_extras.dart |
| `proj.statuslog.<id>` | data/project_extras.dart |
| `proj.summary.<id>` | data/project_extras.dart, data/vibe_sync.dart |
| `projects.kind` | ui/home/home_screen.dart |
| `ready.lines.<id>` | ui/projects/project_extras_ui.dart |
| `related` | data/task_store.dart |
| `saved_places` | ui/places/saved_places.dart |
| `serp_key` | data/api_limits.dart |
| `serper_key` | data/api_limits.dart |
| `ship24_key` | platform/parcel_tracker.dart |
| `shop.checked` | data/shopping_list.dart |
| `shop_brands` | data/shopping_list.dart |
| `shop_options` | data/shopping_list.dart |
| `shop_store` | ui/tools/shopping_screen.dart |
| `shop_stores` | data/shopping_list.dart |
| `shop_usuals` | data/shopping_list.dart |
| `shopping` | data/shopping_list.dart, data/task_store.dart |
| `shopping_folded` | data/shopping_list.dart |
| `shopping_known` | data/shopping_list.dart |
| `shopping_sections` | data/shopping_list.dart |
| `shopping_style` | data/shopping_list.dart |
| `shopping_tagged` | data/shopping_list.dart |
| `shortcuts` | ui/hub/tools_hub.dart |
| `standards.<id>` | data/app_standards.dart |
| `standards.list` | data/app_standards.dart |
| `tags.list.<id>` | data/task_store.dart |
| `task.flags` | data/project_extras.dart |
| `testrun.player` | data/test_run.dart |
| `testrun.project` | data/test_run.dart |
| `testrun_cases_latest` | data/vibe_sync.dart |
| `testrun_mini_pos` | ui/settings/test_run_player.dart |
| `theme.<id>` | ui/projects/page_theme_ui.dart |
| `today_cards` | ui/habits/fitness_card.dart, ui/habits/routine_card.dart |
| `today_mode` | ui/home/home_screen.dart, ui/widgets/add_menu.dart |
| `tools_order` | ui/tools/tools_bar.dart |
| `trash_bin` | data/task_store.dart |
| `typing_net` | data/typing_net.dart |
| `ups_id` | platform/parcel_tracker.dart |
| `ups_secret` | platform/parcel_tracker.dart |
| `usda_key` | data/nutrition_store.dart |
| `vault.autolock` | data/vault_store.dart |
| `vault.fails` | data/vault_store.dart |
| `vault.v1` | data/vault_store.dart |
| `vault.wait` | data/vault_store.dart |
| `vibe.answered.<id>` | data/vibe_sync.dart |
| `vibe.at` | data/vibe_sync.dart |
| `vibe.branches.<id>` | data/vibe_sync.dart |
| `vibe.changelog.<id>` | data/app_standards.dart, data/test_run.dart |
| `vibe.decisions` | data/vibe_sync.dart |
| `vibe.dismissed.<id>` | data/vibe_sync.dart |
| `vibe.folder` | data/hobby_starter.dart, data/vibe_sync.dart |
| `vibe.ignored` | data/vibe_sync.dart |
| `vibe.links` | data/vibe_sync.dart |
| `vibe.logo_tried.<id>` | data/vibe_sync.dart |
| `vibe.notify.<id>` | data/build_bells.dart |
| `vibe.off` | data/vibe_sync.dart |
| `vibe.own.linked` | data/vibe_sync.dart |
| `vibe.plan.max` | ui/projects/plan_editor.dart |
| `vibe.renders.<id>` | data/vibe_sync.dart |
| `vibe.sends.<id>` | data/vibe_sync.dart |
| `vibe.sentids.<id>` | data/vibe_sync.dart |
| `vibe.session.<id>` | data/vibe_sync.dart, ui/projects/vibe_panel.dart |
| `vibe.shipped` | data/vibe_sync.dart |
| `vibe.snap.<id>` | data/test_run.dart, data/vibe_sync.dart |
| `vibe.style.<id>` | ui/projects/page_theme_ui.dart, ui/projects/vibe_hobby.dart, ui/projects/vibe_look.dart |
| `vibe.tab.<id>` | ui/projects/vibe_tabs.dart |
| `vibe.tested.<id>` | data/vibe_sync.dart |
| `vibe.testrun.<id>` | data/app_standards.dart, data/test_run.dart, data/vibe_sync.dart |
| `vibe.user` | data/vibe_sync.dart |
| `vibe_widget` | data/vibe_sync.dart |
| `voice.local` | ui/voice.dart |
| `voice.on` | ui/voice.dart |
| `water_quick` | ui/habits/water_card.dart |
| `weather_auto` | platform/weather_service.dart |
| `weather_cache` | platform/weather_service.dart |
| `weather_on` | platform/weather_service.dart |
| `weather_place` | platform/weather_service.dart |
| `weather_units` | platform/weather_service.dart |
| `wishlist.steamAt.<id>` | data/wishlist_store.dart, ui/projects/wishlist_page.dart |
