import Foundation
import GRDB

struct PersonalRecord: Codable, Identifiable, Hashable, FetchableRecord, MutablePersistableRecord {
    var id: Int64?
    var exerciseId: Int64
    var recordType: PRType
    var value: Double               // comparable best: kg / est-1RM / reps / sec / m
    var weight: Double?             // context for display
    var reps: Int?
    var referenceWeight: Double?    // mostReps: the weight bucket (nil for other types)
    var workoutSetId: Int64?
    var achievedAt: Date

    static let databaseTableName = "personalRecord"

    enum Columns {
        static let id = Column("id")
        static let exerciseId = Column("exerciseId")
        static let recordType = Column("recordType")
        static let value = Column("value")
        static let weight = Column("weight")
        static let reps = Column("reps")
        static let referenceWeight = Column("referenceWeight")
        static let workoutSetId = Column("workoutSetId")
        static let achievedAt = Column("achievedAt")
    }

    static let exercise = belongsTo(Exercise.self)
    static let workoutSet = belongsTo(WorkoutSet.self)

    mutating func didInsert(_ inserted: InsertionSuccess) {
        id = inserted.rowID
    }
}
