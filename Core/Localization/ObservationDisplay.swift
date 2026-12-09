import Foundation

/// Display-only context. Stored instants, observer location and scientific values remain with their owners.
public struct ObservationDisplay: Sendable {
    public enum HourCycle: Sendable { case regional, twelve, twentyFour }

    public enum Unit: String, Sendable {
        case bytes = "B", megabytes = "MB", gigabytes = "GB"
        case seconds = "s", minutes = "min", hours = "h", degrees = "°"
        case kilometers = "km", lightYears = "ly", astronomicalUnits = "au"
        case celsius = "°C", fahrenheit = "°F", millimeters = "mm"
    }

    public let locale: Locale
    public let timeZone: TimeZone
    public let hourCycle: HourCycle

    public init(locale: Locale, timeZone: TimeZone, hourCycle: HourCycle = .regional) {
        self.locale = locale
        self.timeZone = timeZone
        self.hourCycle = hourCycle
    }

    public func date(_ instant: Date) -> String {
        let formatter = calendarFormatter()
        formatter.setLocalizedDateFormatFromTemplate("yMMMd")
        return formatter.string(from: instant)
    }

    public func time(_ instant: Date) -> String {
        let formatter = calendarFormatter()
        let template = switch hourCycle {
        case .regional: "jmm"
        case .twelve: "hmm"
        case .twentyFour: "Hmm"
        }
        formatter.setLocalizedDateFormatFromTemplate(template)
        return formatter.string(from: instant)
    }

    /// Stable UTC representation suitable for an explicit UTC display and scientific interchange.
    public static func utc(_ instant: Date) -> String { instant.ISO8601Format() }

    public func number(_ value: Double, fractionDigits: Int = 2) -> String? {
        guard value.isFinite, (0...12).contains(fractionDigits) else { return nil }
        return value.formatted(.number.precision(.fractionLength(0...fractionDigits)).locale(locale))
    }

    public func quantity(_ value: Double, unit: Unit, fractionDigits: Int = 2) -> String? {
        number(value, fractionDigits: fractionDigits).map { amount in
            Self.isolate(amount + (unit == .degrees ? "" : "\u{202F}") + unit.rawValue)
        }
    }

    public func rightAscension(degrees: Double) -> String? {
        guard degrees.isFinite else { return nil }
        let wrapped = degrees.truncatingRemainder(dividingBy: 360)
        let seconds = Int(((wrapped < 0 ? wrapped + 360 : wrapped) * 240).rounded()) % 86_400
        return Self.isolate("\(part(seconds / 3600, width: 2))h \(part(seconds / 60 % 60, width: 2))m \(part(seconds % 60, width: 2))s")
    }

    public func declination(degrees: Double) -> String? {
        guard degrees.isFinite, (-90...90).contains(degrees) else { return nil }
        let seconds = Int((abs(degrees) * 3600).rounded())
        let sign = degrees.sign == .minus ? "−" : "+"
        return Self.isolate("\(sign)\(part(seconds / 3600, width: 2))° \(part(seconds / 60 % 60, width: 2))′ \(part(seconds % 60, width: 2))″")
    }

    public static func catalogLabel(_ id: NavigationID) -> String { isolate(id.value) }

    private static func isolate(_ value: String) -> String { "\u{2066}" + value + "\u{2069}" }

    private func part(_ number: Int, width: Int) -> String {
        number.formatted(.number.grouping(.never).precision(.integerLength(width...)).locale(locale))
    }

    private func calendarFormatter() -> DateFormatter {
        let formatter = DateFormatter()
        formatter.locale = locale
        formatter.calendar = Calendar(identifier: .gregorian)
        formatter.timeZone = timeZone
        return formatter
    }
}

/// An alias can match more than one object. Only validated catalog crosswalks assign identity.
public struct CatalogAlias: Hashable, Sendable {
    public let objectID: NavigationID
    public let language: String
    public let spelling: String

    public init(objectID: NavigationID, language: String, spelling: String) {
        self.objectID = objectID
        self.language = language
        self.spelling = spelling
    }

    public var searchText: String { LocaleSearch.normalized(spelling, language: language) }
}
