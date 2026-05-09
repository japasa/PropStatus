# CLAUDE.md

This file provides guidance to Claude Code (claude.ai/code) when working with code in this repository.

## Project

**PropStatus** (`prop_status`) — a Flutter/Android app that polls a JSON endpoint on a local-network "Mac" server every 2 seconds and displays prop-trading risk status (day R, P&L, trade count, loss count, GO/STOP signal). UI strings are in German.

- Flutter SDK: `3.19.0` (per `build.yml`)
- Dart SDK: `>=3.0.0 <4.0.0`
- Target: Android APK (release)

## Repository layout (non-standard)

This repo does **not** contain a complete Flutter project skeleton. Only three files are tracked:

- `main.dart` — entire app (data model, app, monitor screen, all widgets) in one file at the **repo root**, not under `lib/`.
- `pubspec.yaml` — dependency manifest at the root.
- `build.yml` — a GitHub Actions workflow at the root, **not** under `.github/workflows/`.

Consequences to keep in mind:
- `flutter build apk` cannot run as-is — there is no `lib/main.dart`, no `android/` scaffolding, and no `pubspec.lock`. Building requires either moving `main.dart` into `lib/` and running `flutter create .` to generate platform folders, or treating this repo as a source-only drop that gets assembled elsewhere.
- The CI workflow (`build.yml`) will not be picked up by GitHub Actions until it is moved to `.github/workflows/build.yml`. If asked to "fix CI", that move is the first step.
- When editing app code, edit `main.dart` at the repo root (not `lib/main.dart`) unless the user has explicitly restructured the project.

## Common commands

Once the Flutter scaffolding exists (`main.dart` under `lib/`, `android/` folder generated):

```bash
flutter pub get                  # install dependencies
flutter run                      # run on attached device/emulator
flutter build apk --release      # produce build/app/outputs/flutter-apk/app-release.apk
flutter analyze                  # lint (uses flutter_lints ^3.0.0)
flutter test                     # run tests (none currently exist)
```

The CI workflow runs only `flutter pub get` and `flutter build apk --release` on push to `main` or via `workflow_dispatch`, then uploads `app-release.apk` as the `PropStatus-APK` artifact.

## Architecture

Single-file app, ~675 lines. Three logical sections inside `main.dart`:

1. **`PropStatus` data model** (lines ~21–101) — immutable class with `fromJson` factory mapping snake_case JSON keys (`open_pnl`, `day_r`, `trades_used`, `loss_deals_max`, `go_status`, `soft_stop_hit`, …) to camelCase Dart fields. Two derived getters drive the UI: `statusColor` (red if `stop`, orange if `dayR < 0`, green if `goStatus == 'TRADE OK'`, gray otherwise) and `rLabel` (formatted day-R string with `~` prefix when `softStopHit`).

2. **`PropStatusApp`** (lines ~106–128) — `MaterialApp` with a hardcoded dark theme: background `#0A0A0F`, surface `#1C1C1E`, primary `#34C759`, Space Mono via `google_fonts`. Locked to portrait orientation; wakelock enabled in `main()` so the screen stays on while monitoring.

3. **`MonitorScreen`** (lines ~133–end) — single stateful screen that:
   - Loads server URL from `SharedPreferences` (key `server_url`, default `http://192.168.1.100:8765`).
   - Polls `${serverUrl}/prop_status.json` every 2s with a 3s HTTP timeout.
   - Tracks `_staleCount`: increments on each failure, resets on success. Error UI ("Keine Verbindung") only renders after `_staleCount >= 5` (~10s of failures), so transient network blips don't flicker the dashboard. The connection-status dot turns red at the same threshold.
   - Settings dialog (gear icon) lets the user edit the server URL; trailing `/` is stripped before save and polling restarts immediately.
   - Dashboard composition: `_buildHeroCard` (R value) → `_buildGoCard` (GO/STOP) → `_buildPnLRow` → `_buildTradesRow` → `_buildAccountRow` → `_buildTimestamp`. Color logic for P&L and progress bars is duplicated inline rather than centralized — match the existing pattern when adding cards.

### Color palette (used throughout)

| Purpose | Hex |
|---|---|
| Background | `#0A0A0F` |
| Card surface | `#1C1C1E` / `#2C2C2E` |
| Muted text | `#8E8E93` / `#3A3A3C` |
| Success (green) | `#34C759` / `#30D158` |
| Warning (orange) | `#FF9500` |
| Danger (red) | `#FF3B30` |

### Expected JSON contract

The server must return a JSON object with these keys (all optional — `fromJson` defaults missing numeric fields to `0`, strings to `''`, bools to `false`):

`timestamp, symbol, balance, equity, open_pnl, closed_pnl, day_pnl, day_r, risk_money, day_cap, trades_used, trades_max, trades_left, loss_deals, loss_deals_max, mode, go_status, stop, soft_stop_hit`

`go_status == 'TRADE OK'` is the literal string the UI checks against — preserve that exact value when changing the protocol on either side.

## Conventions

- UI strings are in **German**; keep new user-facing text in German unless the user requests otherwise.
- Lint config is the default `flutter_lints` v3 — no custom `analysis_options.yaml`.
- No state management library; everything is `setState` inside `_MonitorScreenState`.
- Animations use `flutter_animate` extension methods (e.g. `.animate().fadeIn().scale(...)`).

## Git workflow

- Default branch: `main`. CI builds run on push to `main`.
- Active development branch for this session: `claude/add-claude-documentation-ULv2U`. Commit and push there, not to `main`.
