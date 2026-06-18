import Foundation
import GRDB

struct RoutineFolder: Codable, Identifiable, Hashable, FetchableRecord, MutablePersistableRecord {
    var id: Int64?
    var name: String
    var position: Int

    static let databaseTableName = "routineFolder"

    enum Columns {
        static let id = Column("id")
        static let name = Column("name")
        static let position = Column("position")
    }

    static let routines = hasMany(Routine.self)

    mutating func didInsert(_ inserted: InsertionSuccess) {
        id = inserted.rowID
    }
}

struct Routine: Codable, Identifiable, Hashable, FetchableRecord, MutablePersistableRecord {
    var id: Int64?
    var name: String
    var routineFolderId: Int64?
    var notes: String?
    var position: Int
    var createdAt: Date
    var updatedAt: Date

    static let databaseTableName = "routine"

    enum Columns {
        static let id = Column("id")
        static let name = Column("name")
        static let routineFolderId = Column("routineFolderId")
        static let notes = Column("notes")
        static let position = Column("position")
        static let createdAt = Column("createdAt")
        static let updatedAt = Column("updatedAt")
    }

    static let folder = belongsTo(RoutineFolder.self)
    static let exercises = hasMany(RoutineExercise.self)

    mutating func didInsert(_ inserted: InsertionSuccess) {
        id = inserted.rowID
    }
}

struct RoutineExercise: Codable, Identifiable, Hashable, FetchableRecord, MutablePersistableRecord {
    var id: Int64?
    var routineId: Int64
    var exerciseId: Int64
    var position: Int
    var supersetGroup: Int?
    var notes: String?
    var restSeconds: Int?
    var unitOverride: WeightUnit?

    static let databaseTableName = "routineExercise"

    enum Columns {
        static let id = Column("id")
        static let routineId = Column("routineId")
        static let exerciseId = Column("exerciseId")
        static let position = Column("position")
        static let supersetGroup = Column("supersetGroup")
        static let notes = Column("notes")
        static let restSeconds = Column("restSeconds")
        static let unitOverride = Column("unitOverride")
    }

    static let routine = belongsTo(Routine.self)
    static let exercise = belongsTo(Exercise.self)
    static let sets = hasMany(RoutineSet.self)

    mutating func didInsert(_ inserted: InsertionSuccess) {
        id = inserted.rowID
    }
}

struct RoutineSet: Codable, Identifiable, Hashable, FetchableRecord, MutablePersistableRecord {
    var id: Int64?
    var routineExerciseId: Int64
    var position: Int
    var setType: SetType
    var targetWeight: Double?     // kg
    var targetReps: Int?
    var targetRpe: Double?
    var targetDuration: Int?      // seconds
    var targetDistance: Double?   // meters

    static let databaseTableName = "routineSet"

    enum Columns {
        static let id = Column("id")
        static let routineExerciseId = Column("routineExerciseId")
        static let position = Column("position")
        static let setType = Column("setType")
        static let targetWeight = Column("targetWeight")
        static let targetReps = Column("targetReps")
        static let targetRpe = Column("targetRpe")
        static let targetDuration = Column("targetDuration")
        static let targetDistance = Column("targetDistance")
    }

    static let routineExercise = belongsTo(RoutineExercise.self)

    mutating func didInsert(_ inserted: InsertionSuccess) {
        id = inserted.rowID
    }
}
