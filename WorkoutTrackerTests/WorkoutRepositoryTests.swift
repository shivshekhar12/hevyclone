import XCTest
@testable import WorkoutTracker

/// Behavioral tests for the active-workout persistence layer. These run against a
/// fresh in-memory database (`DatabaseManager.inMemory()`), so they exercise the
/// real GRDB writes — the same code path the coordinator uses at runtime.
///
/// (Requires the Xcode/SwiftPM target wiring from architecture doc §10 to run.)
final class WorkoutRepositoryTests: XCTestCase {

    private var manager: DatabaseManager!
    private var repo: WorkoutRepository!

    override func setUpWithError() throws {
        manager = DatabaseManager.inMemory()
        try manager.seeder.seedIfNeeded()
        repo = manager.workouts
    }

    override func tearDown() {
        manager = nil
        repo = nil
    }

    private func firstExerciseId() throws -> Int64 {
        let items = try manager.exercises.allExercises()
        return try XCTUnwrap(items.first?.id)
    }

    // MARK: - Start & restore

    func testStartEmptyWorkoutIsRestorable() throws {
        let workout = try repo.startEmptyWorkout()
        XCTAssertNotNil(workout.id)
        XCTAssertNil(workout.finishedAt)

        let restored = try XCTUnwrap(repo.fetchInProgressWorkout())
        XCTAssertEqual(restored.id, workout.id)
    }

    func testGraphPersistsAcrossReload() throws {
        let workout = try repo.startEmptyWorkout()
        let exerciseId = try firstExerciseId()
        let loaded = try repo.addExercise(workoutId: workout.id!, exerciseId: exerciseId)
        _ = try repo.addSet(workoutExerciseId: loaded.workoutExercise.id!, exerciseId: exerciseId)

        // Simulate an app relaunch: re-open the graph purely from disk.
        let graph = try repo.loadGraph(workoutId: workout.id!)
        XCTAssertEqual(graph.count, 1)
        XCTAssertEqual(graph.first?.sets.count, 1)
        XCTAssertEqual(graph.first?.exercise.id, exerciseId)
    }

    // MARK: - Finish

    func testFinishDropsEmptySetsAndComputesRollups() throws {
        let workout = try repo.startEmptyWorkout()
        let exerciseId = try firstExerciseId()
        let loaded = try repo.addExercise(workoutId: workout.id!, exerciseId: exerciseId)

        // One completed set (100kg × 5) and one empty/uncompleted set.
        var completed = try repo.addSet(workoutExerciseId: loaded.workoutExercise.id!, exerciseId: exerciseId)
        completed.weight = 100
        completed.reps = 5
        completed.isCompleted = true
        completed.completedAt = Date()
        try repo.updateSet(completed)

        _ = try repo.addSet(workoutExerciseId: loaded.workoutExercise.id!, exerciseId: exerciseId)

        let summary = try repo.finishWorkout(id: workout.id!)
        XCTAssertEqual(summary.totalSets, 1)
        XCTAssertEqual(summary.totalVolume, 500, accuracy: 0.001)
        XCTAssertEqual(summary.exerciseCount, 1)

        // The empty set is gone; only the completed one survives.
        let graph = try repo.loadGraph(workoutId: workout.id!)
        XCTAssertEqual(graph.first?.sets.count, 1)
        // No longer in-progress.
        XCTAssertNil(try repo.fetchInProgressWorkout())
    }

    // MARK: - Previous sets

    func testPreviousSetsReturnsLastFinishedSession() throws {
        let exerciseId = try firstExerciseId()

        // Session 1: finished with a completed set.
        let w1 = try repo.startEmptyWorkout()
        let l1 = try repo.addExercise(workoutId: w1.id!, exerciseId: exerciseId)
        var s1 = try repo.addSet(workoutExerciseId: l1.workoutExercise.id!, exerciseId: exerciseId)
        s1.weight = 80; s1.reps = 8; s1.isCompleted = true; s1.completedAt = Date()
        try repo.updateSet(s1)
        _ = try repo.finishWorkout(id: w1.id!)

        // Session 2: in progress — should see session 1's set as "previous".
        let w2 = try repo.startEmptyWorkout()
        let previous = try repo.previousSets(exerciseId: exerciseId, excludingWorkoutId: w2.id)
        XCTAssertEqual(previous.count, 1)
        XCTAssertEqual(previous.first?.weight, 80)
        XCTAssertEqual(previous.first?.reps, 8)
    }

    // MARK: - Discard

    func testDiscardRemovesWorkoutAndChildren() throws {
        let workout = try repo.startEmptyWorkout()
        let exerciseId = try firstExerciseId()
        let loaded = try repo.addExercise(workoutId: workout.id!, exerciseId: exerciseId)
        _ = try repo.addSet(workoutExerciseId: loaded.workoutExercise.id!, exerciseId: exerciseId)

        try repo.discardWorkout(id: workout.id!)
        XCTAssertNil(try repo.fetchInProgressWorkout())
        XCTAssertTrue(try repo.loadGraph(workoutId: workout.id!).isEmpty)
    }
}
