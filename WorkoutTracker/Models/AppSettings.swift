import Foundation
import GRDB

/// Singleton settings row. Always stored/fetched with id == 1.
struct AppSettings: Codable, Identifiable, Hashable, FetchableRecord, PersistableRecord {
    var id: Int64 = 1
    var weightUnit: WeightUnit = .kg
    var distanceUnit: DistanceUnit = .km
    var theme: AppTheme = .system
    var defaultRestSeconds: Int = 120
    var oneRepMaxFormula: OneRepMaxFormula = .epley
    var firstDayOfWeek: Int = 2          // 1=Sun … 7=Sat
    var showRpe: Bool = true
    var plateCalculatorEnabled: Bool = false
    var barWeight: Double = 20.0         // kg

    static let databaseTableName = "appSettings"

    enum Columns {
        static let id = Column("id")
        static let weightUnit = Column("weightUnit")
        static let distanceUnit = Column("distanceUnit")
        static let theme = Column("theme")
        static let defaultRestSeconds = Column("defaultRestSeconds")
        static let oneRepMaxFormula = Column("oneRepMaxFormula")
        static let firstDayOfWeek = Column("firstDayOfWeek")
        static let showRpe = Column("showRpe")
        static let plateCalculatorEnabled = Column("plateCalculatorEnabled")
        static let barWeight = Column("barWeight")
    }

    /// Fetches the singleton, creating it with defaults on first launch.
    static func fetchOrCreate(_ db: Database) throws -> AppSettings {
        if let existing = try AppSettings.fetchOne(db, key: 1) {
            return existing
        }
        let defaults = AppSettings()
        try defaults.insert(db)
        return defaults
    }
}
