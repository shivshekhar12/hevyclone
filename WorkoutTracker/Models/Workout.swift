import Foundation
import GRDB

struct Workout: Codable, Identifiable, Hashable, FetchableRecord, MutablePersistableRecord {
    var id: Int64?
    var name: String?
    var routineId: Int64?
    var startedAt: Date
    var finishedAt: Date?           // nil => in progress (survives app kill)
    var durationSeconds: Int?
    var totalVolume: Double?        // kg, denormalized on finish
    var totalSets: Int?
    var notes: String?
    var createdAt: Date

    static let databaseTableName = "workout"

    var isInProgress: Bool { finishedAt == nil }

    enum Columns {
        static let id = Column("id")
        static let name = Column("name")
        static let routineId = Column("routineId")
        static let startedAt = Column("startedAt")
        static let finishedAt = Column("finishedAt")
        static let durationSeconds = Column("durationSeconds")
        static let totalVolume = Column("totalVolume")
        static let totalSets = Column("totalSets")
        static let notes = Column("notes")
        static let createdAt = Column("createdAt")
    }

    static let routine = belongsTo(Routine.self)
    static let exercises = hasMany(WorkoutExercise.self)
    static let sets = hasMany(WorkoutSet.self, through: exercises, using: WorkoutExercise.sets)

    mutating func didInsert(_ inserted: InsertionSuccess) {
        id = inserted.rowID
    }
}

struct WorkoutExercise: Codable, Identifiable, Hashable, FetchableRecord, MutablePersistableRecord {
    var id: Int64?
    var workoutId: Int64
    var exerciseId: Int64
    var position: Int
    var supersetGroup: Int?
    var notes: String?
    var restSeconds: Int?
    var unitOverride: WeightUnit?

    static let databaseTableName = "workoutExercise"

    enum Columns {
        static let id = Column("id")
        static let workoutId = Column("workoutId")
        static let exerciseId = Column("exerciseId")
        static let position = Column("position")
        static let supersetGroup = Column("supersetGroup")
        static let notes = Column("notes")
        static let restSeconds = Column("restSeconds")
        static let unitOverride = Column("unitOverride")
    }

    static let workout = belongsTo(Workout.self)
    static let exercise = belongsTo(Exercise.self)
    static let sets = hasMany(WorkoutSet.self)

    mutating func didInsert(_ inserted: InsertionSuccess) {
        id = inserted.rowID
    }
}

struct WorkoutSet: Codable, Identifiable, Hashable, FetchableRecord, MutablePersistableRecord {
    var id: Int64?
    var workoutExerciseId: Int64
    var exerciseId: Int64           // denormalized for fast Previous/history/PR queries
    var position: Int
    var setType: SetType
    var weight: Double?             // kg
    var reps: Int?
    var rpe: Double?                // 1–10, 0.5 steps
    var duration: Int?             // seconds
    var distance: Double?           // meters
    var isCompleted: Bool
    var completedAt: Date?

    static let databaseTableName = "workoutSet"

    /// Single-set volume, used for bestSetVolume PRs and session rollups.
    var volume: Double? {
        guard let weight, let reps else { return nil }
        return weight * Double(reps)
    }

    enum Columns {
        static let id = Column("id")
        static let workoutExerciseId = Column("workoutExerciseId")
        static let exerciseId = Column("exerciseId")
        static let position = Column("position")
        static let setType = Column("setType")
        static let weight = Column("weight")
        static let reps = Column("reps")
        static let rpe = Column("rpe")
        static let duration = Column("duration")
        static let distance = Column("distance")
        static let isCompleted = Column("isCompleted")
        static let completedAt = Column("completedAt")
    }

    static let workoutExercise = belongsTo(WorkoutExercise.self)
    static let exercise = belongsTo(Exercise.self)

    mutating func didInsert(_ inserted: InsertionSuccess) {
        id = inserted.rowID
    }
}
