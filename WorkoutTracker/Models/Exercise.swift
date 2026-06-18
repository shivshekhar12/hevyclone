import Foundation
import GRDB

struct Exercise: Codable, Identifiable, Hashable, FetchableRecord, MutablePersistableRecord {
    var id: Int64?
    var name: String
    var type: ExerciseType
    var primaryMuscleGroupId: Int64?
    var equipmentId: Int64?
    var isCustom: Bool
    var imagePath: String?
    var instructions: String?
    var defaultRestSeconds: Int?
    var unitOverride: WeightUnit?
    var createdAt: Date
    var updatedAt: Date

    static let databaseTableName = "exercise"

    enum Columns {
        static let id = Column("id")
        static let name = Column("name")
        static let type = Column("type")
        static let primaryMuscleGroupId = Column("primaryMuscleGroupId")
        static let equipmentId = Column("equipmentId")
        static let isCustom = Column("isCustom")
        static let imagePath = Column("imagePath")
        static let instructions = Column("instructions")
        static let defaultRestSeconds = Column("defaultRestSeconds")
        static let unitOverride = Column("unitOverride")
        static let createdAt = Column("createdAt")
        static let updatedAt = Column("updatedAt")
    }

    // Associations
    static let primaryMuscleGroup = belongsTo(MuscleGroup.self)
    static let equipment = belongsTo(Equipment.self)
    static let secondaryMuscleLinks = hasMany(ExerciseSecondaryMuscle.self)
    static let secondaryMuscleGroups = hasMany(
        MuscleGroup.self,
        through: secondaryMuscleLinks,
        using: ExerciseSecondaryMuscle.muscleGroup
    )
    static let workoutSets = hasMany(WorkoutSet.self)
    static let personalRecords = hasMany(PersonalRecord.self)

    mutating func didInsert(_ inserted: InsertionSuccess) {
        id = inserted.rowID
    }
}

/// Join row for the exercise ↔ secondary-muscle many-to-many.
struct ExerciseSecondaryMuscle: Codable, Hashable, FetchableRecord, PersistableRecord {
    var exerciseId: Int64
    var muscleGroupId: Int64

    static let databaseTableName = "exerciseSecondaryMuscle"

    enum Columns {
        static let exerciseId = Column("exerciseId")
        static let muscleGroupId = Column("muscleGroupId")
    }

    static let exercise = belongsTo(Exercise.self)
    static let muscleGroup = belongsTo(MuscleGroup.self)
}
