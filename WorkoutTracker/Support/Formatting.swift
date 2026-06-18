import Foundation

// MARK: - Unit conversion
//
// The database stores canonical units (kg, meters, seconds). Conversion to a
// user's display unit happens ONLY here / in the view layer, per the storage
// conventions in Models/Enums.swift. Per-exercise `unitOverride` wins over the
// global `AppSettings.weightUnit` — callers resolve that before asking us.

enum UnitConvert {
    static let kgPerLb = 0.45359237
    static let metersPerMile = 1609.344
    static let metersPerKm = 1000.0

    // Weight ---------------------------------------------------------------

    /// Canonical kilograms → the given display unit.
    static func weight(fromKg kg: Double, to unit: WeightUnit) -> Double {
        switch unit {
        case .kg:  return kg
        case .lbs: return kg / kgPerLb
        }
    }

    /// A value entered in `unit` → canonical kilograms for storage.
    static func weightToKg(_ value: Double, from unit: WeightUnit) -> Double {
        switch unit {
        case .kg:  return value
        case .lbs: return value * kgPerLb
        }
    }

    // Distance -------------------------------------------------------------

    /// Canonical meters → the given display unit.
    static func distance(fromMeters meters: Double, to unit: DistanceUnit) -> Double {
        switch unit {
        case .km: return meters / metersPerKm
        case .mi: return meters / metersPerMile
        }
    }

    /// A value entered in `unit` → canonical meters for storage.
    static func distanceToMeters(_ value: Double, from unit: DistanceUnit) -> Double {
        switch unit {
        case .km: return value * metersPerKm
        case .mi: return value * metersPerMile
        }
    }
}

// MARK: - Display formatting

enum Format {
    /// Compact number: drops a trailing ".0" but keeps real decimals ("60", "62.5").
    static func number(_ value: Double, maxFractionDigits: Int = 2) -> String {
        let f = NumberFormatter()
        f.numberStyle = .decimal
        // Fixed locale so the "." separator round-trips with `Double(_:)` parsing
        // in the set-row text fields, independent of the device locale.
        f.locale = Locale(identifier: "en_US_POSIX")
        f.usesGroupingSeparator = false
        f.minimumFractionDigits = 0
        f.maximumFractionDigits = maxFractionDigits
        return f.string(from: value as NSNumber) ?? String(value)
    }

    /// Elapsed workout duration. Shows H:MM:SS once it crosses an hour, else M:SS.
    static func clock(_ seconds: Int) -> String {
        let s = max(0, seconds)
        let h = s / 3600
        let m = (s % 3600) / 60
        let sec = s % 60
        if h > 0 {
            return String(format: "%d:%02d:%02d", h, m, sec)
        }
        return String(format: "%d:%02d", m, sec)
    }

    /// Short label for a logged unit, e.g. the column header.
    static func weightUnitLabel(_ unit: WeightUnit) -> String {
        switch unit {
        case .kg:  return "kg"
        case .lbs: return "lbs"
        }
    }

    static func distanceUnitLabel(_ unit: DistanceUnit) -> String {
        switch unit {
        case .km: return "km"
        case .mi: return "mi"
        }
    }
}

// MARK: - Set-field configuration

/// Which logged columns a set row shows, derived from the exercise type.
/// Keeps the UI honest: a plank logs duration, a run logs distance + time, a
/// barbell lift logs weight + reps.
enum SetField: Hashable {
    case weight
    case reps
    case duration
    case distance
}

extension ExerciseType {
    /// Ordered list of editable fields for a set of this exercise type.
    var loggedFields: [SetField] {
        switch self {
        case .weightReps, .weightedBodyweight, .assistedBodyweight:
            return [.weight, .reps]
        case .bodyweightReps, .repsOnly:
            return [.reps]
        case .duration:
            return [.duration]
        case .distanceDuration:
            return [.distance, .duration]
        }
    }

    /// Human label shown next to bodyweight-style weight fields.
    var weightColumnTitle: String {
        switch self {
        case .weightedBodyweight: return "+Weight"
        case .assistedBodyweight: return "-Weight"
        default:                  return "Weight"
        }
    }
}

extension SetType {
    /// One-letter badge shown on the set row; tapping cycles the type.
    var badge: String {
        switch self {
        case .warmup:  return "W"
        case .normal:  return ""      // normal sets show their running number instead
        case .failure: return "F"
        case .drop:    return "D"
        }
    }

    /// Next type in the tap cycle.
    var next: SetType {
        switch self {
        case .normal:  return .warmup
        case .warmup:  return .failure
        case .failure: return .drop
        case .drop:    return .normal
        }
    }
}
