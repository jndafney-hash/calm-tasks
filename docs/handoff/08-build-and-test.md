# 8. Dependencies, configuration, build, install, test

## 8.1 Toolchain

- **Flutter 3.50.3 stable** (the version CI pins), Dart SDK `^3.14.3`.
- **JDK 17** (Temurin in CI) and the Android SDK that Flutter's defaults pick (`compileSdk`/`targetSdk` = Flutter's, `minSdk` 25).
- **Material:** `material_ui` (this Flutter version split it out of the SDK).
- **For cc:** the same Flutter, plus a Windows host for the Windows build and a Linux host for the AppImage (its CI does both).

## 8.2 Dart dependencies (`pubspec.yaml`)

| Package | Version | Used for |
|---|---|---|
| `material_ui` | ^1.1.0 | Material widgets |
| `sqflite` | ^2.4.8 | The database |
| `path` | ^1.9.1 | Paths |
| `crypto` | ^3.0.6 | SHA-256 of updates |
| `cryptography` | ^2.7.0 | AES-GCM, PBKDF2, Argon2id (backups, Vault) |
| `file_picker` | ^13.6.3 | Picking files and images |
| `flutter_quill` | ^11.6.0 | Rich-text notes |
| `record` | ^7.2.0 | Voice notes |
| `speech_to_text` | ^7.5.0 | Voice typing |
| `just_audio` | ^0.10.6 | Playing voice notes |
| `local_auth` | ^3.0.4 | Fingerprint / PIN (locked notes, Vault, Money) |
| `pdfrx` | ^3.8.1 | PDF viewer |
| `mobile_scanner` | ^7.0.0 | Barcodes (unbundled ML Kit, see `android/gradle.properties`) |
| `plaid_flutter` | ^6.0.1 | Plaid Link |
| `google_mlkit_subject_segmentation` | ^0.3.2 | Cutting devices and pieces out of photos |
| `mqtt_client` | ^10.14.0 | Bambu printer status |
| dev: `flutter_test`, `flutter_lints` ^6.0.0, `sqflite_common_ffi` ^2.4.8 | | Tests (SQLite on the desktop VM) |

The exact resolved versions are in `pubspec.lock`.

Android (Gradle): `androidx.core:core-ktx:1.15.0`,
`androidx.appcompat:appcompat:1.7.0`,
`androidx.work:work-runtime-ktx:2.10.0`. Keep rules are in
`android/app/proguard-rules.pro` (don't remove the WorkManager/Room rules).

## 8.3 Configuration (no secrets in the repo)

| Setting | Where it lives | Notes |
|---|---|---|
| Release signing key | GitHub secret `ANDROID_SIGNING` = `password:base64(PKCS12)`, alias `calmtasks` | Never commit a keystore (`*.p12`, `*.jks`, `*.keystore` and `key.properties` are gitignored). Without the secret, CI signs with a throwaway key and the APK **can't update** the installed app. |
| Build number | `--dart-define=APP_BUILD=<run number>` (CI) | Local builds are 0 and never offer updates |
| Update source | `releaseBase` in `platform/app_updater.dart` → this repo's `latest` release | The repo must stay public |
| User API keys | Entered in the app (Settings and each feature) | Stored sealed or in prefs on the phone; see 03 §3.2-3.4 |
| Plaid worker | `server/plaid-worker/SETUP.md` (Cloudflare: Plaid client id/secret, `APP_KEY`, `ENC_KEY`, KV `TOKENS`) | All of these are the user's Cloudflare secrets, never in the repo |
| cc pairing | QR code shown by cc; the token is kept on both sides | Never logged |

## 8.4 Build

```bash
cd calm-tasks
flutter pub get
flutter analyze                 # must say "No issues found!"
flutter test                    # 618 tests, ~6 min; no device or network needed
flutter build apk --release --target-platform android-arm64 \
  --build-number <n> --dart-define=APP_BUILD=<n>
# → build/app/outputs/flutter-apk/app-release.apk
```

Without `ANDROID_SIGNING` (the `CALM_KEYSTORE` and
`CALM_KEYSTORE_PASSWORD` environment variables), a local release build
uses a throwaway key.

**CI** (`.github/workflows/build.yml`) runs on every push except `.calm/**`
and on manual dispatch:
1. Analyze, test, sign, build the arm64 APK, write `version.json`, upload the artifact.
2. **On `main` only:**
   1. Build an x86_64 APK.
   2. Open it on an API 34 emulator and fail the run if it crashes.
   3. Publish `CalmTasks.apk` and `version.json` to the `latest` release.

`.github/workflows/startup-check.yml` is the same emulator check by itself,
for `claude/**` branches.

A commit message with `[skip ci]` doesn't start a build. These handoff docs
use it.

## 8.5 Install

- **On the phone:** use "Check for updates" in the app's Settings, or download
  `CalmTasks.apk` from the repo's Releases › `latest` and open it. Allow
  "install unknown apps" for the browser or files app.
- **With adb:** `adb install -r CalmTasks.apk`. It has to be signed with the
  same key to update in place.
- **First run:** sample data is seeded. Restore a `.calmtasks` backup from
  Settings › Backups to bring real data back.
- **Calm Companion:** download from its repo's `latest` release (Windows
  zip, Linux AppImage/tar.gz, Android APK), run it, and scan its QR from
  Calm Tasks › Gaming › a device › pair.

## 8.6 Test

- **Unit and widget tests:** `flutter test` (all), or one file:
  `flutter test test/build385_test.dart`. SQLite tests use
  `sqflite_common_ffi`.
- **Conventions in tests:**
  - Store writes go inside `tester.runAsync`.
  - Infinite animations check `FLUTTER_TEST`.
  - The test font draws text as blocks.
  - Network calls are swapped through static hooks (`DevicePhotos.getJson`, `HintStore.http`, …).
  - Fixtures are under `test/fixtures/`.
- **Speed checks:** recent build tests (10 of the build 3xx files) time how long new screens take to build.
- **Device check:** CI's emulator start-up check (above). There are no
  on-device integration tests beyond it. Manual testing is done with the
  in-app Test Run cases.
- **Calm Companion:** `flutter test` in its repo (unit tests with Steam `.vdf`/`.acf` fixtures).
