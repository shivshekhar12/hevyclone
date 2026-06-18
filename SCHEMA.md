# SCHEMA.md

Canonical reference for the database schema. Source of truth is the GRDB
migrator in `WorkoutTracker/Database/AppDatabase.swift`; the matching model
structs live in `WorkoutTracker/Models/`. Keep this file in sync whenever a new
migration is added.

## Conventions

- **Canonical storage units** (display conversion happens only in the view
  layer):
  - weight → **kilograms** (`Double`)
  - distance → **meters** (`Double`)
  - duration → **seconds** (`Int`)
- Enums are stored as their `String` raw value (`DatabaseValueConvertible`).
- All primary keys are auto-incremented `INTEGER` rowids unless noted.
- Timestamps are stored as `.datetime`.
- An **in-progress workout** is a `workout` row with `finishedAt = NULL`.
- **Migrations are versioned and immutable.** Current version: `v1_initialSchema`.
  Never drop/recreate tables to change schema — append a new migration.

## Enums (`Models/Enums.swift`)

| Enum               | Cases                                                                                          |
| ------------------ | ---------------------------------------------------------------------------------------------- |
| `ExerciseType`     | weightReps, bodyweightReps, weightedBodyweight, assistedBodyweight, repsOnly, duration, distanceDuration |
| `SetType`          | warmup, normal, failure, drop                                                                  |
| `WeightUnit`       | kg, lbs                                                                                         |
| `DistanceUnit`     | km, mi                                                                                          |
| `AppTheme`         | system, light, dark                                                                            |
| `OneRepMaxFormula` | epley, brzycki                                                                                  |
| `PRType`           | heaviestWeight, oneRepMax, bestSetVolume, mostReps, bestDuration, bestDistance                 |

## Tables

### Taxonomy

#### `muscleGroup` → `MuscleGroup`
| Column     | Type | Constraints           |
| ---------- | ---- | --------------------- |
| id         | INT  | PK                    |
| name       | TEXT | NOT NULL, UNIQUE      |
| bodyRegion | TEXT | nullable (chart group)|

#### `equipment` → `Equipment`
| Column | Type | Constraints      |
| ------ | ---- | ---------------- |
| id     | INT  | PK               |
| name   | TEXT | NOT NULL, UNIQUE |

### Exercises (bundled + custom)

#### `exercise` → `Exercise`
| Column               | Type     | Constraints                                  |
| -------------------- | -------- | -------------------------------------------- |
| id                   | INT      | PK                                           |
| name                 | TEXT     | NOT NULL                                     |
| type                 | TEXT     | NOT NULL (`ExerciseType`)                    |
| primaryMuscleGroupId | INT      | FK → muscleGroup, ON DELETE RESTRICT, nullable |
| equipmentId          | INT      | FK → equipment, ON DELETE SET NULL, nullable |
| isCustom             | BOOL     | NOT NULL, default false                      |
| imagePath            | TEXT     | nullable (on-device asset)                   |
| instructions         | TEXT     | nullable                                     |
| defaultRestSeconds   | INT      | nullable (nil → global default)              |
| unitOverride         | TEXT     | nullable (`WeightUnit`, nil → global)        |
| createdAt            | DATETIME | NOT NULL                                     |
| updatedAt            | DATETIME | NOT NULL                                     |

Indexes: `name`, `primaryMuscleGroupId`, `equipmentId`, `isCustom`.

#### `exerciseSecondaryMuscle` → `ExerciseSecondaryMuscle`
Many-to-many: exercise ↔ secondary muscle groups.
| Column        | Type | Constraints                              |
| ------------- | ---- | ---------------------------------------- |
| exerciseId    | INT  | NOT NULL, FK → exercise, ON DELETE CASCADE |
| muscleGroupId | INT  | NOT NULL, FK → muscleGroup, ON DELETE CASCADE |

PK: composite (`exerciseId`, `muscleGroupId`). Index: `muscleGroupId`.

### Routines (templates)

#### `routineFolder` → `RoutineFolder`
| Column   | Type | Constraints          |
| -------- | ---- | -------------------- |
| id       | INT  | PK                   |
| name     | TEXT | NOT NULL             |
| position | INT  | NOT NULL, default 0  |

#### `routine` → `Routine`
| Column          | Type     | Constraints                                      |
| --------------- | -------- | ------------------------------------------------ |
| id              | INT      | PK                                               |
| name            | TEXT     | NOT NULL                                         |
| routineFolderId | INT      | FK → routineFolder, ON DELETE SET NULL, nullable |
| notes           | TEXT     | nullable                                         |
| position        | INT      | NOT NULL, default 0                              |
| createdAt       | DATETIME | NOT NULL                                         |
| updatedAt       | DATETIME | NOT NULL                                         |

Index: `routineFolderId`.

#### `routineExercise` → `RoutineExercise`
| Column        | Type | Constraints                                    |
| ------------- | ---- | ---------------------------------------------- |
| id            | INT  | PK                                             |
| routineId     | INT  | NOT NULL, FK → routine, ON DELETE CASCADE      |
| exerciseId    | INT  | NOT NULL, FK → exercise, ON DELETE RESTRICT    |
| position      | INT  | NOT NULL                                       |
| supersetGroup | INT  | nullable (shared value = grouped within routine) |
| notes         | TEXT | nullable                                       |
| restSeconds   | INT  | nullable                                       |
| unitOverride  | TEXT | nullable (`WeightUnit`)                        |

Index: `routineId`.

#### `routineSet` → `RoutineSet`
Prescribed targets (canonical units, all nullable by type).
| Column            | Type | Constraints                                       |
| ----------------- | ---- | ------------------------------------------------- |
| id                | INT  | PK                                                |
| routineExerciseId | INT  | NOT NULL, FK → routineExercise, ON DELETE CASCADE |
| position          | INT  | NOT NULL                                          |
| setType           | TEXT | NOT NULL, default `normal`                        |
| targetWeight      | REAL | nullable (kg)                                     |
| targetReps        | INT  | nullable                                          |
| targetRpe         | REAL | nullable                                          |
| targetDuration    | INT  | nullable (seconds)                                |
| targetDistance    | REAL | nullable (meters)                                 |

Index: `routineExerciseId`.

### Workouts (logged sessions)

#### `workout` → `Workout`
| Column          | Type     | Constraints                                 |
| --------------- | -------- | ------------------------------------------- |
| id              | INT      | PK                                          |
| name            | TEXT     | nullable                                    |
| routineId       | INT      | FK → routine, ON DELETE SET NULL, nullable  |
| startedAt       | DATETIME | NOT NULL                                    |
| finishedAt      | DATETIME | nullable (**NULL ⇒ in progress**)           |
| durationSeconds | INT      | nullable (captured on finish)               |
| totalVolume     | REAL     | nullable (denormalized rollup, kg)          |
| totalSets       | INT      | nullable (denormalized rollup)              |
| notes           | TEXT     | nullable                                    |
| createdAt       | DATETIME | NOT NULL                                    |

Indexes: `startedAt`, `finishedAt` (restore in-progress session), `routineId`.

#### `workoutExercise` → `WorkoutExercise`
| Column        | Type | Constraints                                 |
| ------------- | ---- | ------------------------------------------- |
| id            | INT  | PK                                          |
| workoutId     | INT  | NOT NULL, FK → workout, ON DELETE CASCADE   |
| exerciseId    | INT  | NOT NULL, FK → exercise, ON DELETE RESTRICT |
| position      | INT  | NOT NULL                                    |
| supersetGroup | INT  | nullable                                    |
| notes         | TEXT | nullable                                    |
| restSeconds   | INT  | nullable                                    |
| unitOverride  | TEXT | nullable (`WeightUnit`)                     |

Indexes: `workoutId`, `exerciseId`.

#### `workoutSet` → `WorkoutSet`
| Column            | Type     | Constraints                                       |
| ----------------- | -------- | ------------------------------------------------- |
| id                | INT      | PK                                                |
| workoutExerciseId | INT      | NOT NULL, FK → workoutExercise, ON DELETE CASCADE |
| exerciseId        | INT      | NOT NULL, FK → exercise, ON DELETE RESTRICT (denormalized for Previous/history/PR queries) |
| position          | INT      | NOT NULL                                          |
| setType           | TEXT     | NOT NULL, default `normal`                        |
| weight            | REAL     | nullable (kg)                                     |
| reps              | INT      | nullable                                          |
| rpe               | REAL     | nullable (1–10, 0.5 steps)                        |
| duration          | INT      | nullable (seconds)                                |
| distance          | REAL     | nullable (meters)                                 |
| isCompleted       | BOOL     | NOT NULL, default false                           |
| completedAt       | DATETIME | nullable                                          |

Indexes: `workoutExerciseId`, composite (`exerciseId`, `completedAt`) for
"Previous" auto-fill and per-exercise history.

### Personal records

#### `personalRecord` → `PersonalRecord`
One row per `(exercise, recordType[, referenceWeight])` holding the current best.
| Column          | Type     | Constraints                                  |
| --------------- | -------- | -------------------------------------------- |
| id              | INT      | PK                                           |
| exerciseId      | INT      | NOT NULL, FK → exercise, ON DELETE CASCADE   |
| recordType      | TEXT     | NOT NULL (`PRType`)                          |
| value           | REAL     | NOT NULL (comparable best: kg / 1RM / reps / sec / m) |
| weight          | REAL     | nullable (display context)                   |
| reps            | INT      | nullable (display context)                   |
| referenceWeight | REAL     | nullable (mostReps: the weight bucket)       |
| workoutSetId    | INT      | FK → workoutSet, ON DELETE SET NULL, nullable |
| achievedAt      | DATETIME | NOT NULL                                     |

Indexes: **UNIQUE** (`exerciseId`, `recordType`, `referenceWeight`); `achievedAt`.

### App settings

#### `appSettings` → `AppSettings`
Singleton row, always `id == 1` (CHECK enforced).
| Column                  | Type | Constraints                          |
| ----------------------- | ---- | ------------------------------------ |
| id                      | INT  | PK, CHECK (id == 1)                  |
| weightUnit              | TEXT | NOT NULL, default `kg`               |
| distanceUnit            | TEXT | NOT NULL, default `km`               |
| theme                   | TEXT | NOT NULL, default `system`           |
| defaultRestSeconds      | INT  | NOT NULL, default 120                |
| oneRepMaxFormula        | TEXT | NOT NULL, default `epley`            |
| firstDayOfWeek          | INT  | NOT NULL, default 2 (1=Sun … 7=Sat)  |
| showRpe                 | BOOL | NOT NULL, default true               |
| plateCalculatorEnabled  | BOOL | NOT NULL, default false              |
| barWeight               | REAL | NOT NULL, default 20.0 (kg)          |

Access via `AppSettings.fetchOrCreate(_:)`.

## Foreign-key delete policy summary

- **CASCADE** (owned children): exerciseSecondaryMuscle, routineExercise,
  routineSet, workoutExercise, workoutSet, personalRecord.
- **RESTRICT** (protect referenced exercises so history is never orphaned):
  exercise.primaryMuscleGroupId, all `exerciseId` FKs on logging/template tables.
- **SET NULL** (preserve history / loosen association): exercise.equipmentId,
  routine.routineFolderId, workout.routineId, personalRecord.workoutSetId.
</content>
