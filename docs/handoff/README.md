# Prototype Handoff Package

**Prototype:** Calm Tasks (Android app, Flutter), plus its PC/handheld helper
Calm Companion ("cc"). This is the prototype the v1.0 project ("Brain Buddy")
replaces. **Status:** prototype development ended on 2026-12-30. No code was
changed, removed or refactored for this handoff. Only these documents were
added.

## Recoverable checkpoint

| What | Where | Notes |
|---|---|---|
| Code, Calm Tasks | branch `claude/prototype-checkpoint-b385` → commit `12cdbba5cee6ba9c5a122ee3ab189fd51fb34bf8` | The exact commit CI built and published as **build 385**, the last shipped build. |
| Code, Calm Companion | branch `claude/prototype-checkpoint-cc16` in `jndafney-hash/calm-companion` → commit `4d6ba09` | Includes cc build 16 (`e470aff`), the last shipped cc build. |
| Calm Tasks APK | `CalmTasks.apk` on the `latest` release; also kept by CI as artifact `CalmTasks-apk` of run 385 (**expires 2027-03-26**) | SHA-256 `46e6f648f5ff461f8c857a000a0dd54b34153456d897e9a6190f5fba1c13e40c`, 43,033,987 bytes, verified on download. The `latest` release is overwritten whenever main builds again. Save a copy (see "To make the checkpoint permanent" below). |
| These docs | `docs/handoff/` on `main` | Committed with `[skip ci]`, so they don't start a build or use up a build number. |

**To restore:** `git checkout claude/prototype-checkpoint-b385`, then build
(see [08-build-and-test.md](08-build-and-test.md)). Install an APK signed
with the same `ANDROID_SIGNING` key over the app, or it won't update the
install. Back up the phone's data first (Settings › Backups) and restore it
afterwards.

**To make the checkpoint permanent** (this session couldn't: GitHub refused
tag pushes and release creation from here):
1. On GitHub, go to Releases › Draft a new release.
2. Create the tag `prototype-final-b385` on the branch above and attach the
   downloaded `CalmTasks.apk`.
3. Optionally, protect the two checkpoint branches.

## Contents

1. [Feature inventory](01-features.md): everything the app does, with its status (working / partly working / unfinished).
2. [Architecture and stack](02-architecture.md)
3. [Data: database, preferences, files](03-data.md)
4. [Integrations, APIs, external services](04-integrations.md)
5. [Reusable engines, components, animations, assets](05-reusable.md)
6. [Status: partial and unfinished work, known bugs, limits, technical debt, outstanding tasks](06-status-and-debt.md)
7. [Technical decisions and why](07-decisions.md)
8. [Dependencies, configuration, build, install, test](08-build-and-test.md)
9. [Recommendations for reuse in v1.0](09-reuse-recommendations.md)
- Appendix [A: file map](A-file-map.md), every source file with its own description (generated)
- Appendix [B: preference keys](B-pref-keys.md) (generated)
- Appendix [C: web hosts in the code](C-web-hosts.md) (generated)

The long, build-by-build developer notes are in the repo's own
[`CLAUDE.md`](../../CLAUDE.md) (2,787 lines). These docs summarize them and
link back to them. When the two disagree, the code is the truth.

## Size at the checkpoint

- 316 Dart files and 151,724 lines under `lib/` (UI 115k, core 21k, data 11.6k, platform 3.4k).
- 28 Kotlin files and 5,522 lines (widgets, alarms, backups, keystore, background checks).
- 168 test files (+ `test/fixtures/`) with **618 tests, all passing** at build 385 (run 2026-12-26, plus CI on every build). `flutter analyze` is clean.
- 485 commits on `main`. The visible history starts 2026-12-21; see "data loss" in 06.

## What could not be verified (see each doc for details)

- **The name "Brain Buddy" appears nowhere in either repository.** I took
  "the Brain Buddy prototype" to mean Calm Tasks + Calm Companion. If it
  means something else, tell me which repo.
- **On-device behavior.** This environment has no Android device or
  emulator. Features are reported as working when their tests pass and CI's
  emulator start-up check passed. I couldn't watch them run on the phone.
- **The user's bug reports and Test Run results.** They live only on the
  phone (in the app's database and prefs), not in the repo. Known bugs here
  are the ones recorded in the repo and in chat.
- **Third-party services** (UPS, FedEx, Ship24, USDA, Plaid server, Bambu
  printer, Steam/Xbox keys, Anthropic key): never called from here. Their
  code is tested against recorded or fake responses only.
- **Calm Companion on real hardware** (Windows, SteamOS, Android, the
  handheld shell script): not run here. Only its unit tests have run, in its
  own CI.
- **A permanent tag/release:** not possible from this session (see above).
