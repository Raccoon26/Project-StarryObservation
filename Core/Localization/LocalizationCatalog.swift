import Foundation

public enum CardinalCategory: String, Sendable, CaseIterable { case zero, one, two, few, many, other }

/// Integer cardinal rules used by the current count message and audited preview locales.
public enum CardinalRule: String, Sendable {
    case other, one, arabic, russian

    public var categories: Set<CardinalCategory> {
        switch self {
        case .other: [.other]
        case .one: [.one, .other]
        case .arabic: Set(CardinalCategory.allCases)
        case .russian: [.one, .few, .many, .other]
        }
    }

    public func category(for count: Int) -> CardinalCategory {
        let magnitude = count.magnitude
        let last = magnitude % 10
        let lastTwo = magnitude % 100
        switch self {
        case .other: return .other
        case .one: return magnitude == 1 ? .one : .other
        case .arabic:
            if magnitude == 0 { return .zero }
            if magnitude == 1 { return .one }
            if magnitude == 2 { return .two }
            if (3...10).contains(lastTwo) { return .few }
            if (11...99).contains(lastTwo) { return .many }
            return .other
        case .russian:
            if last == 1 && lastTwo != 11 { return .one }
            if (2...4).contains(last) && !(12...14).contains(lastTwo) { return .few }
            return .many
        }
    }
}

public struct LocalizedText: Sendable, Equatable {
    public enum Source: Sendable { case exact, parent, japanese, emergency }
    public let value: String
    public let source: Source
}

public struct LocalizationTable: Sendable {
    fileprivate let entries: [String: String]

    public init(entries: [String: String]) { self.entries = entries }

    /// Parse the compiled Apple plist only at table load. Corrupt or wrongly typed files fail closed.
    public init(data: Data) throws {
        guard let entries = try PropertyListSerialization.propertyList(from: data, options: [], format: nil) as? [String: String] else {
            throw CocoaError(.propertyListReadCorrupt)
        }
        self.entries = entries
    }
}

public struct LocalizationCatalog: Sendable {
    public let registry: LocaleRegistry
    private let tables: [String: LocalizationTable]
    private let previews: Set<String>

    public init(registry: LocaleRegistry = .standard, tables: [String: LocalizationTable], previews: Set<String> = []) {
        self.registry = registry
        self.tables = tables
        self.previews = previews
    }

    public func text(_ key: MessageKey, in requested: String) -> LocalizedText {
        resolve(requested) { entry, table in
            let value = table.entries[key.rawValue]
            guard let value, !value.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return nil }
            return value
        }
    }

    public func count(_ key: CountMessage, _ count: Int, in requested: String) -> LocalizedText {
        resolve(requested) { entry, table in
            guard let rule = entry.cardinal,
                  let template = table.entries[key.rawValue + "." + rule.category(for: count).rawValue] else { return nil }
            let number = count.formatted(.number.locale(Locale(identifier: entry.id)))
            return MessageTemplate.render(template, arguments: [number])
        }
    }

    private func resolve(_ requested: String,
                         lookup: (LocaleEntry, LocalizationTable) -> String?) -> LocalizedText {
        let id = registry[requested]?.id ?? registry.canonicalID(requested)
        let admitted = id.flatMap { id in
            registry[id]?.isSelectable == true || previews.contains(id) ? id : nil
        }
        for candidate in registry.fallbackIDs(for: admitted ?? registry.defaultID) {
            guard let entry = registry[candidate], entry.isSelectable || previews.contains(candidate),
                  let table = tables[candidate], let value = lookup(entry, table) else { continue }
            let source: LocalizedText.Source = candidate == admitted ? .exact :
                candidate == registry.defaultID ? .japanese : .parent
            return LocalizedText(value: value, source: source)
        }
        return LocalizedText(value: "表示できません", source: .emergency)
    }
}

/// Only positional text substitutions and escaped percent signs are admitted. There is no C variadic call.
public enum MessageTemplate {
    public static func render(_ template: String, arguments: [String]) -> String? {
        var result = ""
        var used: Set<Int> = []
        var cursor = template.startIndex
        while cursor != template.endIndex {
            let character = template[cursor]
            template.formIndex(after: &cursor)
            guard character == "%" else { result.append(character); continue }
            if cursor != template.endIndex, template[cursor] == "%" {
                result.append("%")
                template.formIndex(after: &cursor)
                continue
            }
            let numberStart = cursor
            while cursor != template.endIndex, template[cursor].isASCII, template[cursor].isNumber {
                template.formIndex(after: &cursor)
            }
            guard cursor != template.endIndex, template[cursor...].hasPrefix("$@"),
                  numberStart != cursor, template[numberStart] != "0",
                  let position = Int(template[numberStart..<cursor]), position > 0, position <= arguments.count else { return nil }
            cursor = template.index(cursor, offsetBy: 2)
            used.insert(position)
            result += arguments[position - 1]
        }
        return used.count == arguments.count ? result : nil
    }
}
