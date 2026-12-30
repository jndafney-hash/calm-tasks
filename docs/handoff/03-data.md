# 3. Data: database, preferences, files

All user data stays on the phone. There is **no server-side database and
no sync**. The one copy outside the phone is the backup file the user
saves. Plaid bank data passes through the user's own Cloudflare Worker
(04).

## 3.1 SQLite (`calm_tasks.db`, schema version 11)

Defined and migrated in `lib/data/sqlite_task_repository.dart`
(`_schemaVersion = 11`; `_upgradeTo2`…`_upgradeTo4`, then `if (from < N)`
steps up to 11). **The Android widgets open the same file**
(`WidgetDb.kt`), so the `tasks` and `lists` columns, the date format
(`yyyy-MM-dd`, local) and "finishing a task finishes its subtasks" must
change in Dart and Kotlin together.

| Table | Columns (added in schema) | Relationships |
|---|---|---|
| `lists` | id, name, color, parent_id, sort_order; kind (v2: 0 list, 1 folder, 2 project, 3 section; append-only index); archived (v9) | `parent_id` → `lists.id` (tree; sections are children of a project) |
| `tasks` | id, list_id, parent_id, title, note, due_date (`yyyy-MM-dd`), due_minutes, priority, completed_at, created_at, sort_order; reminder (v2, minutes before); repeat (v8, e.g. `w1:1,4`); more_reminders (v11, `"1440,60"`) | `list_id` → `lists.id` (null = Inbox); `parent_id` → `tasks.id` (subtasks, same list). Indexes `tasks_parent`, `tasks_due`. |
| `notes` | id, list_id, title, body (plain text), pinned, updated_at (v2); folder_id, content (Quill delta JSON), color (v6); locked (v7) | `list_id` → `lists.id` (0 = Notes tab, > 0 = a project's); `folder_id` → `note_folders.id` |
| `note_folders` (v6) | id, name, color, parent_id, sort_order | tree on `parent_id`; deleting a folder moves its notes up |
| `attachments` | id, list_id, name, path, size, added_at (v2); task_id (v9) | `list_id` → `lists.id`; `task_id` → `tasks.id`; the file is under `files/attachments/<listId>/` |
| `task_fields` (v3) | id, task_id, kind (phone/email/web/address/custom index), label, value, sort_order | `task_id` → `tasks.id`; index `task_fields_task` |
| `habits` (v3) | id, name, color, icon (append-only index), kind, target, unit, repeat, weekdays (bitmask, bit0 = Mon), times, reminder_minutes, sort_order, archived, created_at; category_id, measures (JSON), step, glass (v4) | `category_id` → `habit_categories.id` (null = blank slate) |
| `habit_logs` (v3) | habit_id, day, value; PK (habit_id, day) | per-day truth used by streaks and Kotlin reminders |
| `habit_categories` (v4) | id, name, color, icon, amount, unit, measures (JSON fields), sort_order | seeded Hygiene, Fitness, Nutrition, Education, Mind |
| `habit_entries` (v4) | id, habit_id, day, at, amount, data (JSON), note | journal of logs; amount entries add to `habit_logs.value`; index `habit_entries_day` |
| `settings` (v5) | key (PK), value | app settings plus every `pref.<key>` (3.2) |
| `focus_sessions` (v9) | id, task_id, list_id, started_at, minutes | → `tasks` / `lists` (totals) |
| `foods` (v10) | id, name, brand, barcode, source, source_id, serving_label, serving_grams, nutrients (JSON), favorite, recipe_servings, last_used | a recipe is a food with `recipe_items` |
| `food_log` (v10) | id, day, meal, food_id, name, servings, serving_label, nutrients (JSON copy), created_at | `food_id` → `foods.id`; the name and nutrients are **copied**, so later edits don't change past days. Index `food_log_day`. |
| `recipe_items` (v10) | id, recipe_id, food_id, servings, sort_order | `recipe_id`, `food_id` → `foods.id` |

Relationships are enforced by the app (`TaskStore`), not by SQL foreign
keys. Deletes cascade in code:
- Deleting a task deletes its subtasks and fields. Undo restores them with the same ids.
- Deleting a list deletes its sub-lists and their tasks (it asks first).
- Files are deleted only inside the files folder.

Rules:
- **Only append** to stored index enums: `ListKind`, habit kinds and repeats, `habitIcons`, task field kinds.
- **Never drop user data** in a migration.

### In-memory model

`TaskStore` loads every table into memory at start and builds indexes:
- `TaskIndex`: buckets, trees, summaries, `childLists`.
- `HabitIndex`: `dueOn`, streaks, strength.

Writes go straight through to SQLite, then `onChanged` refreshes the
widgets (coalesced over 1.2 s).

## 3.2 Preferences (JSON in the `settings` table)

Most features added after build 100 keep their data as **JSON strings
under `pref.<key>`** rather than new tables. They are read with
`TaskStore.pref(key)` and written with `setPref`. Each feature has a pure
`fromJson`/`toJson` in `core/`, and the backup carries them with the
database.

| Feature | Main keys (see Appendix B for all) |
|---|---|
| Per-hobby data | `gaming.<listId>`, `gaming.library.<listId>`, `clay.<listId>`, `print.<listId>`, `kit.<listId>`, `wishlist.<listId>`, `hints.<listId>.<gameId>` |
| Projects | `blocks.<projectId>`, `logo.<listId>`, `theme.<id>`, `proj.board.<id>`, `proj.status.<id>`, `standards.<listId>`, `area.kind.<id>` |
| Vibe Code | `vibe.folder`, `vibe.links`, `vibe.plan.<id>`, `vibe.history.<id>`, `vibe.renders.<id>`, `vibe.bells`, `vibe.decisions`, `vibe.shipped`… |
| Life tools | `shopping`, `shopping_known`, `shop_stores`, `shop_usuals`, `parcels`, `plants`, `journal`, `habit_goals`, `saved_places`, `money.*` |
| Test Run | `testrun_results`, `testrun_ideas`, `testrun_cases_latest`, `testrun.project` |
| Devices | `battery.hist.<deviceId>`, `battery.alert.<deviceId>` |
| UI state | `today_mode`, `home.<id>`, `home.collapsed.*`, `bar_slot`, `shortcuts`, `notes_view`, `alltasks.*` |
| Safety nets | `typing_net`, `drafts_box`, `draft.<id>`, `trash_bin` |
| Secrets (values never in docs or logs) | sealed `key.*` prefs (3.4), `ups_id`, `ups_secret`, `fedex_id`, `fedex_secret`, `ship24_key`, `usda_key`, `serp_key`, `serper_key`, `money_key`, `backup_key` (derived key, not the password), `vault.v1` (encrypted) |

App settings rows that aren't prefs: `theme`, `theme_color`, `theme_mode`,
`theme_black`, `widget_theme`, `widget_color`, `widget_mode`,
`widget_opacity`, `tag_color.<tag>`, `widget_style` (Dart writes, Kotlin
reads) and `habit_icon_codes`.

## 3.3 Files (app-private storage)

Under the app's files folder (`FileVault`), each in its own sub-folder:
- `attachments/<listId>/`: project and task files.
- `note_photos/`, `note_ink/`, `note_audio/`, `note_pdfs/`: note embeds. Handwriting per PDF page is in `<pdf>.p<N>.ink.json`.
- `logos/`, `clay_photos/`, `plant_photos/`, `package_photos/`, `testrun_files/`, `renders/`, plus device photos and game art caches.

Unused files are tidied at start (`tidyNoteFiles`, `tidyAttachments`).
Only `attachments/` and `note_pdfs/` are shared through the FileProvider.
Paths in the database are treated as untrusted (they may come from a
restored backup).

## 3.4 Outside the database

Native SharedPreferences:
- The per-install launch key.
- Build bell and battery watch lists, mirrored for the WorkManager jobs.
- The battery watch pairing token.
- Widget per-instance state (calendar mode and day).

Sealed keys: the user's pasted keys are encrypted with an Android
Keystore key that never leaves the phone (`platform/ai_key.dart`
`AiKey.seal`, `SecretBox.kt`), and the ciphertext is stored as a pref:
- the Anthropic key (`ai.key`);
- `key.steam`, `key.openxbl`, `key.steamgriddb` and `key.github` (`SealedKey`);
- each Bambu printer's access code (`print.code.<id>`).

The Vault's fingerprint unlock wraps the Vault data key with a separate
Keystore key (`VaultKey.kt`) that needs the user's fingerprint.

## 3.5 Backup format (`data/backup.dart`, `backup_crypto.dart`)

`.calmtasks` is one gzip stream: the `CALMTASKS-BACKUP` magic, then a
database snapshot (`VACUUM INTO`), then every user file folder.

**Password-protected backups** are wrapped as `CALMTASKS-LOCKED`:
- The key comes from the password with PBKDF2-SHA256, 310,000 rounds.
- The data is encrypted with AES-256-GCM in 1 MiB chunks. Each chunk's associated data is its number plus a last-chunk flag.

**Restore** checks before swapping anything in:
- File paths stay inside the files folder.
- Size limits, and exactly one database.
- `SqliteTaskRepository.looksValid`.

The database is staged as `<db>.restore`, swapped in at the next start, and
file paths are rewritten for the new phone.

**This is the path for moving a user's data into v1.0** (see 09).

## 3.6 The repo's `.calm/` folder (not app data)

`.calm/status.json` and `.calm/renders/*.webp` are notes from the chat for
the user's Vibe Code page. They are public, with no personal data.
`assets/testrun/cases.json` (rev 5) holds the Test Run cases shipped with
each build.
