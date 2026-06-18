import Foundation
import GRDB

/// All database access for workout sessions funnels through here so the views and
/// the `ActiveWorkoutCoordinator` never touch GRDB directly. Methods take/return
/// model structs in canonical units (kg, meters, seconds).
struct WorkoutRepository {
    let dbWriter: any DatabaseWriter

    // MARK: Transport types

    /// One exercise of a loaded workout graph: its `workoutExercise` row, the
    /// catalog `Exercise` it points at (for name/type), and its logged sets.
    struct LoadedWorkoutExercise: Identifiable {
        var workoutExercise: WorkoutExercise
        var exercise: Exercise
        var sets: [WorkoutSet]

        var id: Int64 { workoutExercise.id ?? -1 }
    }

    /// Immutable summary returned by `finishWorkout`, shown on the finished screen.
    struct FinishSummary: Equatable {
        var workoutId: Int64
        var durationSeconds: Int
        var totalVolume: Double      // kg
        var totalSets: Int
        var exerciseCount: Int
    }

    enum RepositoryError: Error { case workoutNotFound }

    // MARK: - Reads

    /// The single in-progress session (finishedAt IS NULL), if any. Used to
    /// restore the active workout after an app kill / cold launch.
    func fetchInProgressWorkout() throws -> Workout? {
        try dbWriter.read { db in
            try Workout
                .filter(Workout.Columns.finishedAt == nil)
                .order(Workout.Columns.startedAt.desc)
                .fetchOne(db)
        }
    }

    /// Full graph for a workout: exercises in position order, each with its sets
    /// in position order and the catalog exercise it references.
    func loadGraph(workoutId: Int64) throws -> [LoadedWorkoutExercise] {
        try dbWriter.read { db in
            try loadGraph(db, workoutId: workoutId)
        }
    }

    private func loadGraph(_ db: Database, workoutId: Int64) throws -> [LoadedWorkoutExercise] {
        let workoutExercises = try WorkoutExercise
            .filter(WorkoutExercise.Columns.workoutId == workoutId)
            .order(WorkoutExercise.Columns.position)
            .fetchAll(db)

        return try workoutExercises.compactMap { we in
            guard let weId = we.id,
                  let exercise = try Exercise.fetchOne(db, key: we.exerciseId)
            else { return nil }
            let sets = try WorkoutSet
                .filter(WorkoutSet.Columns.workoutExerciseId == weId)
                .order(WorkoutSet.Columns.position)
                .fetchAll(db)
            return LoadedWorkoutExercise(workoutExercise: we, exercise: exercise, sets: sets)
        }
    }

    /// Completed sets from the most recent *finished* session that included this
    /// exercise — drives the "Previous" placeholder / autofill. Excludes the
    /// current in-progress workout. Uses `idx_workoutSet_exercise_completed`.
    func previousSets(exerciseId: Int64, excludingWorkoutId currentWorkoutId: Int64?) throws -> [WorkoutSet] {
        try dbWriter.read { db in
            let sql = """
                SELECT s.*
                FROM workoutSet s
                JOIN workoutExercise we ON we.id = s.workoutExerciseId
                WHERE s.exerciseId = :exerciseId
                  AND s.isCompleted = 1
                  AND we.workoutId = (
                      SELECT we2.workoutId
                      FROM workoutExercise we2
                      JOIN workout w2 ON w2.id = we2.workoutId
                      WHERE we2.exerciseId = :exerciseId
                        AND w2.finishedAt IS NOT NULL
                        AND (:currentWorkoutId IS NULL OR w2.id <> :currentWorkoutId)
                      ORDER BY w2.finishedAt DESC
                      LIMIT 1
                  )
                ORDER BY s.position
                """
            return try WorkoutSet.fetchAll(db, sql: sql, arguments: [
                "exerciseId": exerciseId,
                "currentWorkoutId": currentWorkoutId
            ])
        }
    }

    // MARK: - Writes: session lifecycle

    /// Create a fresh empty in-progress workout.
    func startEmptyWorkout(name: String? = nil) throws -> Workout {
        try dbWriter.write { db in
            let now = Date()
            var workout = Workout(
                id: nil,
                name: name,
                routineId: nil,
                startedAt: now,
                finishedAt: nil,
                durationSeconds: nil,
                totalVolume: nil,
                totalSets: nil,
                notes: nil,
                createdAt: now
            )
            try workout.insert(db)
            return workout
        }
    }

    /// Finish the session in one transaction: drop empty/uncompleted sets, stamp
    /// the duration and denormalized rollups, set `finishedAt`. (PR recompute is
    /// the separate `PRService`'s job, per the architecture doc.)
    @discardableResult
    func finishWorkout(id: Int64) throws -> FinishSummary {
        try dbWriter.write { db in
            guard var workout = try Workout.fetchOne(db, key: id) else {
                throw RepositoryError.workoutNotFound
            }
            let now = Date()

            // 1. Drop uncompleted sets (default behavior: don't keep empties).
            try WorkoutSet
                .filter(WorkoutSet.Columns.isCompleted == false)
                .filter(sql: "workoutExerciseId IN (SELECT id FROM workoutExercise WHERE workoutId = ?)",
                        arguments: [id])
                .deleteAll(db)

            // 2/3. Rollups over the surviving (completed) sets.
            let completed = try WorkoutSet
                .filter(sql: "workoutExerciseId IN (SELECT id FROM workoutExercise WHERE workoutId = ?)",
                        arguments: [id])
                .fetchAll(db)
            let totalVolume = completed.reduce(0.0) { $0 + ($1.volume ?? 0) }
            let exerciseCount = try WorkoutExercise
                .filter(WorkoutExercise.Columns.workoutId == id)
                .fetchCount(db)

            // 4. Stamp finish.
            workout.finishedAt = now
            workout.durationSeconds = Int(now.timeIntervalSince(workout.startedAt))
            workout.totalVolume = totalVolume
            workout.totalSets = completed.count
            try workout.update(db)

            return FinishSummary(
                workoutId: id,
                durationSeconds: workout.durationSeconds ?? 0,
                totalVolume: totalVolume,
                totalSets: completed.count,
                exerciseCount: exerciseCount
            )
        }
    }

    /// Throw away an in-progress session entirely (children cascade).
    func discardWorkout(id: Int64) throws {
        _ = try dbWriter.write { db in
            try Workout.deleteOne(db, key: id)
        }
    }

    func updateWorkoutMeta(id: Int64, name: String?, notes: String?) throws {
        try dbWriter.write { db in
            guard var workout = try Workout.fetchOne(db, key: id) else { return }
            workout.name = name
            workout.notes = notes
            try workout.update(db)
        }
    }

    // MARK: - Writes: exercises

    /// Append an exercise to the workout, positioned after the current last one.
    func addExercise(workoutId: Int64, exerciseId: Int64) throws -> LoadedWorkoutExercise {
        try dbWriter.write { db in
            let position = try WorkoutExercise
                .filter(WorkoutExercise.Columns.workoutId == workoutId)
                .fetchCount(db)
            var we = WorkoutExercise(
                id: nil,
                workoutId: workoutId,
                exerciseId: exerciseId,
                position: position,
                supersetGroup: nil,
                notes: nil,
                restSeconds: nil,
                unitOverride: nil
            )
            try we.insert(db)
            guard let exercise = try Exercise.fetchOne(db, key: exerciseId) else {
                throw RepositoryError.workoutNotFound
            }
            return LoadedWorkoutExercise(workoutExercise: we, exercise: exercise, sets: [])
        }
    }

    /// Remove an exercise (its sets cascade) and re-pack remaining positions.
    func removeWorkoutExercise(id: Int64, workoutId: Int64) throws {
        try dbWriter.write { db in
            try WorkoutExercise.deleteOne(db, key: id)
            try repackExercisePositions(db, workoutId: workoutId)
        }
    }

    private func repackExercisePositions(_ db: Database, workoutId: Int64) throws {
        let remaining = try WorkoutExercise
            .filter(WorkoutExercise.Columns.workoutId == workoutId)
            .order(WorkoutExercise.Columns.position)
            .fetchAll(db)
        for (index, var we) in remaining.enumerated() where we.position != index {
            we.position = index
            try we.update(db)
        }
    }

    // MARK: - Writes: sets

    /// Append a new (empty, uncompleted) set to an exercise.
    func addSet(workoutExerciseId: Int64, exerciseId: Int64, setType: SetType = .normal) throws -> WorkoutSet {
        try dbWriter.write { db in
            let position = try WorkoutSet
                .filter(WorkoutSet.Columns.workoutExerciseId == workoutExerciseId)
                .fetchCount(db)
            var set = WorkoutSet(
                id: nil,
                workoutExerciseId: workoutExerciseId,
                exerciseId: exerciseId,
                position: position,
                setType: setType,
                weight: nil,
                reps: nil,
                rpe: nil,
                duration: nil,
                distance: nil,
                isCompleted: false,
                completedAt: nil
            )
            try set.insert(db)
            return set
        }
    }

    /// Persist an edited set (weight/reps/rpe/duration/distance/type/completion).
    /// Called on every field change so the on-disk state always matches the UI.
    func updateSet(_ set: WorkoutSet) throws {
        try dbWriter.write { db in
            try set.update(db)
        }
    }

    /// Remove a set and re-pack the remaining sets' positions.
    func removeSet(id: Int64, workoutExerciseId: Int64) throws {
        try dbWriter.write { db in
            try WorkoutSet.deleteOne(db, key: id)
            let remaining = try WorkoutSet
                .filter(WorkoutSet.Columns.workoutExerciseId == workoutExerciseId)
                .order(WorkoutSet.Columns.position)
                .fetchAll(db)
            for (index, var set) in remaining.enumerated() where set.position != index {
                set.position = index
                try set.update(db)
            }
        }
    }
}
