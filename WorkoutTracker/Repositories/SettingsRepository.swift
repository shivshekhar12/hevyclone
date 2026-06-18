import Foundation
import GRDB

/// Read/write of the singleton `AppSettings` row. The active workout reads it for
/// the default rest duration and the display weight unit.
struct SettingsRepository {
    let dbWriter: any DatabaseWriter

    func fetchSettings() throws -> AppSettings {
        try dbWriter.write { db in
            try AppSettings.fetchOrCreate(db)
        }
    }

    func update(_ settings: AppSettings) throws {
        try dbWriter.write { db in
            try settings.update(db)
        }
    }

    /// Reactive settings stream for app-wide stores (theme/units).
    func observeSettings() -> ValueObservation<ValueReducers.Fetch<AppSettings>> {
        ValueObservation.tracking { db in try AppSettings.fetchOrCreate(db) }
    }
}
