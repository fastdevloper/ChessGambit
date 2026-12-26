# ChessGambit

A customized Flutter chess mobile app (`chessgambit`), built on top of the open-source [lichess-org/mobile](https://github.com/lichess-org/mobile) codebase under the **GNU General Public License v3.0 (GPL-3.0)**.

## Highlights

- **Branding & Theme**: Custom `chessgambit` name, launcher icon, splash screen, and `#0F766E` Teal default theme (plus Emerald and Slate board palettes).
- **Offline Tactical Drills (v3)**: 24 verified built-in drills across 7 motifs (pin, fork, skewer, mate in 1, back-rank mate, discovered attack, deflection) for both White and Black, with auto-flip orientation, multi-move auto-replies, 60-second Rush mode, Unsolved filter, Shuffle, hint/move reveal, persisted streak/accuracy stats, and custom FEN/PGN loading.
- **Streamlined UI**: Debug banner removed, sign-in/sign-up UI and Lichess website redirects stripped out, and live matchmaking pointed to `lichess.org` in CI builds.
- **Android Build Config**: `applicationId` set to `io.github.fastdevloper.chessgambit`, with Firebase Gradle plugins conditionally skipped when `google-services.json` is absent.

## Setup

```bash
flutter pub get
dart run build_runner build   # or `watch`
flutter run
```

## Building APKs with GitHub Actions

- **Debug APK** (`.github/workflows/debug-apk.yml`): Runs automatically on pushes to `main` and via manual `workflow_dispatch` to upload `chessgambit-debug-apk`.
- **Release APK** (`.github/workflows/release-apk.yml`): Run manually via `workflow_dispatch` to upload `chessgambit-release-apk` (falls back to debug signing when keystore secrets are not configured).
- **Tests** (`.github/workflows/test.yml`): Runs formatting, analysis, and unit test shards on pushes to `main` and via manual `workflow_dispatch`.

## License & Attribution

This project is licensed under the **GNU General Public License v3.0** — see [LICENSE](./LICENSE) for details.

Original upstream project: [lichess-org/mobile](https://github.com/lichess-org/mobile).
