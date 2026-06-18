import Foundation

/// One exercise within the live session: its `workoutExercise` row, the catalog
/// `Exercise` (for name + type), the logged sets, and the previous session's
/// completed sets used for placeholders / autofill.
struct ActiveExercise: Identifiable, Equatable {
    var workoutExercise: WorkoutExercise
    let exercise: Exercise
    var sets: [WorkoutSet]
    var previousSets: [WorkoutSet]

    var id: Int64 { workoutExercise.id ?? -1 }
    var name: String { exercise.name }
    var fields: [SetField] { exercise.type.loggedFields }

    /// The previous session's set that lines up with the set at `index`
    /// (matched by ordinal position), if any.
    func previousSet(at index: Int) -> WorkoutSet? {
        guard index >= 0, index < previousSets.count else { return nil }
        return previousSets[index]
    }

    /// Running 1-based number of normal (non-warmup) sets up to and including
    /// `index`, used for the set's displayed ordinal.
    func workingSetNumber(upTo index: Int) -> Int {
        var n = 0
        for i in 0...index where i < sets.count {
            if sets[i].setType != .warmup { n += 1 }
        }
        return n
    }
}

/// Snapshot of a running rest countdown. The coordinator owns the single timer;
/// views render off this value.
struct RestTimerState: Equatable {
    var endsAt: Date
    var total: Int          // original duration in seconds (for the progress ring)
    var exerciseName: String?
}
