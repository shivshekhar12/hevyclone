# CLAUDE.md

This file is read automatically by Claude Code at the start of every session.

## 1. PROJECT OVERVIEW

- **App name:** _TBD (placeholder — to be decided)_
- **What it is:** A 100% local-only iOS workout tracking app. Free, no backend,
  no accounts, no network connection of any kind.
- **Built with:** SwiftUI + GRDB (SQLite), Swift Charts, UNUserNotificationCenter
- **Minimum deployment target:** iOS 16
- **Hard constraint:** No URLSession, no analytics SDK, no external API calls of
  any kind. The app must function fully with the device in airplane mode forever.

## 2. ARCHITECTURE RULES

- All data access goes through a single `DatabaseManager` singleton.
- Every screen gets its own ViewModel.
- No business logic in Views.
- Schema changes must be done through versioned GRDB migrations only — never by
  dropping and recreating tables.
- Every database write must happen off the main thread.

## 3. FILE STRUCTURE

| Path          | Contents                                              |
| ------------- | ----------------------------------------------------- |
| `/Models`     | GRDB model structs                                    |
| `/Database`   | `DatabaseManager`, migrations, repositories           |
| `/ViewModels` | One file per screen                                    |
| `/Views`      | One file per screen                                    |
| `/Resources`  | Bundled exercise seed data                            |
| `/Utilities`  | Helpers (1RM formula, plate calculator, CSV parser)   |

> Source currently lives under `WorkoutTracker/` (e.g. `WorkoutTracker/Models`,
> `WorkoutTracker/Database`). The paths above are relative to that root.

## 4. CODING STANDARDS

- Swift concurrency (`async`/`await`) for all database calls.
- No force unwraps.
- Every model must conform to `FetchableRecord`, `PersistableRecord`, `Codable`.
- Use Swift Charts for all analytics — no third-party chart library.
- All user-facing strings in a single `Constants` file for easy editing.

## 5. CURRENT BUILD STATE

_This section is updated after each session._

- **Schema:** Defined (v1 migration + all model structs); documented in
  `SCHEMA.md`.
- **Build wiring:** `Package.swift` now exists, pinning GRDB
  (`upToNextMajor(from: "6.29.0")`) and building the code as an iOS library +
  test target. **Still not build-verified in this environment** (Command Line
  Tools only — no iOS SDK), so a first compile in Xcode is expected to surface a
  few small fixups (see the handoff notes from this session).
- **Architecture:** `DatabaseManager` singleton implemented (on-disk
  `DatabasePool` + `inMemory()` factory + `.environment(\.db,)` injection).
  Repositories added for the active-workout slice: `WorkoutRepository`,
  `ExerciseRepository`, `SettingsRepository`, `SeedService`. Remaining
  repositories/services (routines, stats, PRs, taxonomy, backup) not yet built.
- **Screens completed:**
  - **Active Workout** (the live logging screen) — full SwiftUI:
    `ActiveWorkoutScreen`, `SetRow`, `RestTimerBar`, `ExercisePickerSheet`,
    `WorkoutFinishedScreen`, driven by `ActiveWorkoutCoordinator`. Editable
    weight/reps rows, previous-session placeholders + autofill on completion,
    per-set checkmark that starts the rest timer, add/remove set & exercise,
    running duration timer, finish/discard. **Every change is persisted to
    SQLite immediately**, and an in-progress session is restored on relaunch.
  - Minimal app host (`WorkoutTrackerApp`, `WorkoutHomeScreen`, resume bar) to
    make the feature reachable; the five-tab shell is not built.
  - Unit tests: `WorkoutTrackerTests/WorkoutRepositoryTests.swift` (start/restore,
    finish rollups + empty-set drop, previousSets, discard).
- **Deviations from §1–§4 to reconcile:** (a) the active workout uses an
  `ActiveWorkoutCoordinator` rather than a per-screen ViewModel, per the
  separate architecture doc's "MV + repositories" decision; (b) the coordinator
  currently calls repositories synchronously on the main thread rather than via
  `async`/`await` off-main (§2/§4); (c) the UI uses iOS 17 APIs, so the package
  targets iOS 17, not the iOS 16 minimum in §1. These are intentional for this
  slice and flagged for a follow-up pass.

## 6. KNOWN DECISIONS

- **GRDB over SwiftData** — chosen for complex analytics queries, explicit
  migrations, and wider device support.
- **No iCloud sync, by design** — privacy is a feature.
- **Exercise seed data** sourced from Free Exercise DB. _Verify GPL license
  compatibility before shipping._
- **CSV export format must match Hevy's column schema** for import
  compatibility.

## 7. BEFORE WRITING ANY CODE IN A NEW SESSION

1. Read this file.
2. Read the current schema in `SCHEMA.md` if it exists.
3. Ask me to confirm which screen or system we are building today.
4. Do not start a new screen if the previous one has unresolved compile errors.
</content>
</invoke>
