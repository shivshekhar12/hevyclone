import Foundation
import GRDB

struct MuscleGroup: Codable, Identifiable, Hashable, FetchableRecord, MutablePersistableRecord {
    var id: Int64?
    var name: String
    var bodyRegion: String?

    static let databaseTableName = "muscleGroup"

    enum Columns {
        static let id = Column("id")
        static let name = Column("name")
        static let bodyRegion = Column("bodyRegion")
    }

    mutating func didInsert(_ inserted: InsertionSuccess) {
        id = inserted.rowID
    }
}

struct Equipment: Codable, Identifiable, Hashable, FetchableRecord, MutablePersistableRecord {
    var id: Int64?
    var name: String

    static let databaseTableName = "equipment"

    enum Columns {
        static let id = Column("id")
        static let name = Column("name")
    }

    mutating func didInsert(_ inserted: InsertionSuccess) {
        id = inserted.rowID
    }
}
