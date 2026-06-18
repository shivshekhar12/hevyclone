import Foundation
import GRDB

/// Owns the SQLite connection (a `DatabaseQueue`/`DatabasePool`) and the schema
/// migrator. The database is a single file on disk — copy/AirDrop/iCloud-Drive it
/// for backup, which is the whole point of the local-only design.
struct AppDatabase {
    let dbWriter: any DatabaseWriter

    init(_ dbWriter: any DatabaseWriter) throws {
        self.dbWriter = dbWriter
        try migrator.migrate(dbWriter)
    }

    var migrator: DatabaseMigrator {
        var migrator = DatabaseMigrator()

        #if DEBUG
        // Wipe-and-rebuild on schema change during development only.
        migrator.eraseDatabaseOnSchemaChange = true
        #endif

        migrator.registerMigration("v1_initialSchema") { db in
            try createTaxonomy(db)
            try createExercises(db)
            try createRoutines(db)
            try createWorkouts(db)
            try createPersonalRecords(db)
            try createSettings(db)
        }

        // Future schema changes append new, immutable migrations here, e.g.:
        //   migrator.registerMigration("v2_addProgramScheduler") { db in ... }

        return migrator
    }
}

// MARK: - Taxonomy (muscle groups, equipment)

private func createTaxonomy(_ db: Database) throws {
    try db.create(table: "muscleGroup") { t in
        t.autoIncrementedPrimaryKey("id")
        t.column("name", .text).notNull().unique(onConflict: .abort)
        // Optional grouping for charts (e.g. "Back" contains lats/traps/rhomboids).
        t.column("bodyRegion", .text)
    }

    try db.create(table: "equipment") { t in
        t.autoIncrementedPrimaryKey("id")
        t.column("name", .text).notNull().unique(onConflict: .abort)
    }
}

// MARK: - Exercises (bundled + custom)

private func createExercises(_ db: Database) throws {
    try db.create(table: "exercise") { t in
        t.autoIncrementedPrimaryKey("id")
        t.column("name", .text).notNull()
        t.column("type", .text).notNull()                 // ExerciseType raw value

        // Taxonomy. Primary muscle/equipment restricted so we never orphan an
        // exercise by deleting a still-referenced taxonomy row.
        t.belongsTo("primaryMuscleGroup", inTable: "muscleGroup")
            .references("muscleGroup", onDelete: .restrict)
        t.belongsTo("equipment", inTable: "equipment")
            .references("equipment", onDelete: .setNull)   // nullable: e.g. bodyweight

        t.column("isCustom", .boolean).notNull().defaults(to: false)
        t.column("imagePath", .text)                       // optional, on-device asset
        t.column("instructions", .text)

        // Logging defaults / overrides.
        t.column("defaultRestSeconds", .integer)           // nil -> use global default
        t.column("unitOverride", .text)                    // WeightUnit raw, nil -> global

        t.column("createdAt", .datetime).notNull()
        t.column("updatedAt", .datetime).notNull()
    }
    try db.create(index: "idx_exercise_name", on: "exercise", columns: ["name"])
    try db.create(index: "idx_exercise_primaryMuscleGroupId",
                  on: "exercise", columns: ["primaryMuscleGroupId"])
    try db.create(index: "idx_exercise_equipmentId",
                  on: "exercise", columns: ["equipmentId"])
    try db.create(index: "idx_exercise_isCustom",
                  on: "exercise", columns: ["isCustom"])

    // Many-to-many: an exercise has 0+ secondary muscle groups.
    try db.create(table: "exerciseSecondaryMuscle") { t in
        t.column("exerciseId", .integer).notNull()
            .references("exercise", onDelete: .cascade)
        t.column("muscleGroupId", .integer).notNull()
            .references("muscleGroup", onDelete: .cascade)
        t.primaryKey(["exerciseId", "muscleGroupId"])
    }
    try db.create(index: "idx_exSecMuscle_muscleGroupId",
                  on: "exerciseSecondaryMuscle", columns: ["muscleGroupId"])
}

// MARK: - Routines (templates)

private func createRoutines(_ db: Database) throws {
    try db.create(table: "routineFolder") { t in
        t.autoIncrementedPrimaryKey("id")
        t.column("name", .text).notNull()
        t.column("position", .integer).notNull().defaults(to: 0)
    }

    try db.create(table: "routine") { t in
        t.autoIncrementedPrimaryKey("id")
        t.column("name", .text).notNull()
        t.belongsTo("routineFolder", inTable: "routineFolder")
            .references("routineFolder", onDelete: .setNull)  // delete folder -> loose routine
        t.column("notes", .text)
        t.column("position", .integer).notNull().defaults(to: 0)
        t.column("createdAt", .datetime).notNull()
        t.column("updatedAt", .datetime).notNull()
    }
    try db.create(index: "idx_routine_folderId",
                  on: "routine", columns: ["routineFolderId"])

    try db.create(table: "routineExercise") { t in
        t.autoIncrementedPrimaryKey("id")
        t.column("routineId", .integer).notNull()
            .references("routine", onDelete: .cascade)
        t.column("exerciseId", .integer).notNull()
            .references("exercise", onDelete: .restrict)
        t.column("position", .integer).notNull()
        // Exercises sharing a supersetGroup value (within one routine) are grouped.
        t.column("supersetGroup", .integer)
        t.column("notes", .text)
        t.column("restSeconds", .integer)
        t.column("unitOverride", .text)
    }
    try db.create(index: "idx_routineExercise_routineId",
                  on: "routineExercise", columns: ["routineId"])

    try db.create(table: "routineSet") { t in
        t.autoIncrementedPrimaryKey("id")
        t.column("routineExerciseId", .integer).notNull()
            .references("routineExercise", onDelete: .cascade)
        t.column("position", .integer).notNull()
        t.column("setType", .text).notNull().defaults(to: SetType.normal.rawValue)
        // Prescribed targets (canonical units). All nullable — depends on type.
        t.column("targetWeight", .double)        // kg
        t.column("targetReps", .integer)
        t.column("targetRpe", .double)
        t.column("targetDuration", .integer)     // seconds
        t.column("targetDistance", .double)      // meters
    }
    try db.create(index: "idx_routineSet_routineExerciseId",
                  on: "routineSet", columns: ["routineExerciseId"])
}

// MARK: - Workouts (logged sessions; an in-progress session is a row with finishedAt = NULL)

private func createWorkouts(_ db: Database) throws {
    try db.create(table: "workout") { t in
        t.autoIncrementedPrimaryKey("id")
        t.column("name", .text)
        t.belongsTo("routine", inTable: "routine")
            .references("routine", onDelete: .setNull)   // keep history if routine deleted
        t.column("startedAt", .datetime).notNull()
        t.column("finishedAt", .datetime)                // NULL => still in progress
        t.column("durationSeconds", .integer)            // captured on finish
        // Denormalized rollups, written on finish for cheap history-list rendering.
        t.column("totalVolume", .double)                 // sum(weight*reps), kg
        t.column("totalSets", .integer)
        t.column("notes", .text)
        t.column("createdAt", .datetime).notNull()
    }
    try db.create(index: "idx_workout_startedAt",
                  on: "workout", columns: ["startedAt"])
    // Fast lookup of the single in-progress session to restore after app kill.
    try db.create(index: "idx_workout_finishedAt",
                  on: "workout", columns: ["finishedAt"])
    try db.create(index: "idx_workout_routineId",
                  on: "workout", columns: ["routineId"])

    try db.create(table: "workoutExercise") { t in
        t.autoIncrementedPrimaryKey("id")
        t.column("workoutId", .integer).notNull()
            .references("workout", onDelete: .cascade)
        t.column("exerciseId", .integer).notNull()
            .references("exercise", onDelete: .restrict)
        t.column("position", .integer).notNull()
        t.column("supersetGroup", .integer)
        t.column("notes", .text)
        t.column("restSeconds", .integer)
        t.column("unitOverride", .text)
    }
    try db.create(index: "idx_workoutExercise_workoutId",
                  on: "workoutExercise", columns: ["workoutId"])
    try db.create(index: "idx_workoutExercise_exerciseId",
                  on: "workoutExercise", columns: ["exerciseId"])

    try db.create(table: "workoutSet") { t in
        t.autoIncrementedPrimaryKey("id")
        t.column("workoutExerciseId", .integer).notNull()
            .references("workoutExercise", onDelete: .cascade)
        // Denormalized FK: lets "Previous" auto-fill, per-exercise history, and PR
        // computation hit one indexed table without joining up through workoutExercise.
        t.column("exerciseId", .integer).notNull()
            .references("exercise", onDelete: .restrict)
        t.column("position", .integer).notNull()
        t.column("setType", .text).notNull().defaults(to: SetType.normal.rawValue)

        // Logged values (canonical units), all nullable by exercise type.
        t.column("weight", .double)              // kg
        t.column("reps", .integer)
        t.column("rpe", .double)                 // RPE 1–10, 0.5 steps
        t.column("duration", .integer)           // seconds
        t.column("distance", .double)            // meters

        t.column("isCompleted", .boolean).notNull().defaults(to: false)
        t.column("completedAt", .datetime)
    }
    try db.create(index: "idx_workoutSet_workoutExerciseId",
                  on: "workoutSet", columns: ["workoutExerciseId"])
    // Drives "Previous" + per-exercise history: latest completed sets for an exercise.
    try db.create(index: "idx_workoutSet_exercise_completed",
                  on: "workoutSet", columns: ["exerciseId", "completedAt"])
}

// MARK: - Personal records

private func createPersonalRecords(_ db: Database) throws {
    // One row per (exercise, recordType[, referenceWeight]) holding the current best.
    try db.create(table: "personalRecord") { t in
        t.autoIncrementedPrimaryKey("id")
        t.column("exerciseId", .integer).notNull()
            .references("exercise", onDelete: .cascade)
        t.column("recordType", .text).notNull()          // PRType raw value
        t.column("value", .double).notNull()             // the comparable best (kg / 1RM / reps / sec / m)
        // Context for display ("100kg × 5") and for mostReps, which is keyed per weight.
        t.column("weight", .double)
        t.column("reps", .integer)
        t.column("referenceWeight", .double)             // mostReps: the weight bucket
        t.column("workoutSetId", .integer)
            .references("workoutSet", onDelete: .setNull) // the set that achieved it
        t.column("achievedAt", .datetime).notNull()
    }
    // mostReps tracks a best per weight bucket; others are unique per (exercise,type).
    try db.create(
        index: "idx_pr_unique",
        on: "personalRecord",
        columns: ["exerciseId", "recordType", "referenceWeight"],
        unique: true
    )
    try db.create(index: "idx_pr_achievedAt",
                  on: "personalRecord", columns: ["achievedAt"])
}

// MARK: - App settings (single row, id == 1)

private func createSettings(_ db: Database) throws {
    try db.create(table: "appSettings") { t in
        t.primaryKey("id", .integer).check { $0 == 1 }   // singleton row
        t.column("weightUnit", .text).notNull().defaults(to: WeightUnit.kg.rawValue)
        t.column("distanceUnit", .text).notNull().defaults(to: DistanceUnit.km.rawValue)
        t.column("theme", .text).notNull().defaults(to: AppTheme.system.rawValue)
        t.column("defaultRestSeconds", .integer).notNull().defaults(to: 120)
        t.column("oneRepMaxFormula", .text).notNull().defaults(to: OneRepMaxFormula.epley.rawValue)
        t.column("firstDayOfWeek", .integer).notNull().defaults(to: 2)   // 1=Sun…7=Sat
        t.column("showRpe", .boolean).notNull().defaults(to: true)
        t.column("plateCalculatorEnabled", .boolean).notNull().defaults(to: false)
        t.column("barWeight", .double).notNull().defaults(to: 20.0)      // kg
    }
}
