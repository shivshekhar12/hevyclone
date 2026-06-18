import Foundation
import GRDB
import SwiftUI

/// Owns the one database connection for the whole app and vends the repositories
/// that share it. Injected into the SwiftUI environment at the app root; tests
/// build a throwaway in-memory instance with `.inMemory()`.
///
/// Only the repositories needed by the active-workout feature are wired here
/// (workouts, exercises, settings, seeding). The remaining repositories/services
/// from the architecture doc (routines, stats, PRs, taxonomy, backup) attach the
/// same way as the rest of the app is built out.
final class DatabaseManager {
    let appDatabase: AppDatabase
    var dbWriter: any DatabaseWriter { appDatabase.dbWriter }
    var reader: any DatabaseReader { appDatabase.dbWriter }

    let workouts: WorkoutRepository
    let exercises: ExerciseRepository
    let settings: SettingsRepository
    let seeder: SeedService

    /// Shared on-disk instance: `Application Support/WorkoutTracker/db.sqlite`.
    static let shared: DatabaseManager = {
        do {
            return try DatabaseManager(url: DatabaseManager.onDiskURL())
        } catch {
            fatalError("Failed to open database: \(error)")
        }
    }()

    /// Open (or create) the database at `url` using a concurrent pool so reads
    /// (history/stats) never block the active workout's writes.
    init(url: URL) throws {
        var config = Configuration()
        config.busyMode = .timeout(5)          // wait, don't fail, on contention
        // Foreign keys are ON by GRDB default — the schema's .restrict/.cascade
        // rules depend on it.
        let pool = try DatabasePool(path: url.path, configuration: config)
        self.appDatabase = try AppDatabase(pool)

        self.workouts = WorkoutRepository(dbWriter: pool)
        self.exercises = ExerciseRepository(dbWriter: pool)
        self.settings = SettingsRepository(dbWriter: pool)
        self.seeder = SeedService(dbWriter: pool)
    }

    /// Test/preview factory: an in-RAM database, fully migrated and empty.
    private init(writer: any DatabaseWriter) throws {
        self.appDatabase = try AppDatabase(writer)
        self.workouts = WorkoutRepository(dbWriter: writer)
        self.exercises = ExerciseRepository(dbWriter: writer)
        self.settings = SettingsRepository(dbWriter: writer)
        self.seeder = SeedService(dbWriter: writer)
    }

    static func inMemory() -> DatabaseManager {
        do {
            return try DatabaseManager(writer: DatabaseQueue())
        } catch {
            fatalError("Failed to open in-memory database: \(error)")
        }
    }

    /// Run first-launch seeding of the bundled catalog.
    func bootstrap() {
        do {
            try seeder.seedIfNeeded()
        } catch {
            assertionFailure("Seeding failed: \(error)")
        }
    }

    private static func onDiskURL() throws -> URL {
        let fm = FileManager.default
        let dir = try fm
            .url(for: .applicationSupportDirectory, in: .userDomainMask,
                 appropriateFor: nil, create: true)
            .appendingPathComponent("WorkoutTracker", isDirectory: true)
        try fm.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir.appendingPathComponent("db.sqlite")
    }
}

// MARK: - SwiftUI environment injection

private struct DatabaseManagerKey: EnvironmentKey {
    static let defaultValue: DatabaseManager = .inMemory()
}

extension EnvironmentValues {
    var db: DatabaseManager {
        get { self[DatabaseManagerKey.self] }
        set { self[DatabaseManagerKey.self] = newValue }
    }
}
