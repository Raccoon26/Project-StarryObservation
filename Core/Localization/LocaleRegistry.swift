import Foundation

public enum LocaleDirection: String, Sendable { case ltr, rtl }
public enum TranslationReview: String, Sendable {
    case missing = "MISSING"
    case draft = "DRAFT"
    case automatedValidated = "AUTOMATED_VALIDATED"
    case reviewPending = "REVIEW_PENDING"
    case reviewed = "REVIEWED"
}
public enum LocaleSelection: String, Sendable { case existingShell, candidate, approved }
public enum LocaleResource: String, Sendable { case installed, debugDraft, none }

public struct LocaleEntry: Sendable, Identifiable {
    public let id: String
    public let autonym: String
    public let script: String
    public let direction: LocaleDirection
    public let regions: [String]
    public let selection: LocaleSelection
    public let resource: LocaleResource
    public let review: TranslationReview
    public let aliases: [String]
    public let cardinal: CardinalRule?
    public let fallback: [String]
    public let science: TranslationReview
    public let releaseReady: Bool

    public init(id: String, autonym: String, script: String, direction: LocaleDirection, regions: [String],
                selection: LocaleSelection, resource: LocaleResource, review: TranslationReview, aliases: [String],
                cardinal: CardinalRule?, fallback: [String], science: TranslationReview, releaseReady: Bool) {
        self.id = id
        self.autonym = autonym
        self.script = script
        self.direction = direction
        self.regions = regions
        self.selection = selection
        self.resource = resource
        self.review = review
        self.aliases = aliases
        self.cardinal = cardinal
        self.fallback = fallback
        self.science = science
        self.releaseReady = releaseReady
    }

    public var isSelectable: Bool {
        resource == .installed && ((selection == .existingShell && LocaleRegistry.existingShell.contains(id)) ||
                                  (selection == .approved && review == .reviewed))
    }

    public func name(in language: String) -> String {
        Locale(identifier: language).localizedString(forIdentifier: id) ?? autonym
    }

    public func matches(_ query: String, in language: String) -> Bool {
        let query = LocaleSearch.normalized(query, language: language)
        return query.isEmpty || ([autonym, name(in: language), id] + aliases).contains {
            LocaleSearch.normalized($0, language: language).contains(query)
        }
    }
}

public enum LocaleSearch {
    /// Candidate matching only. The original spelling and stable object identifier remain intact.
    public static func normalized(_ text: String, language: String) -> String {
        let locale = Locale(identifier: language)
        let folded = text.precomposedStringWithCanonicalMapping
            .folding(options: [.caseInsensitive, .widthInsensitive], locale: locale)
        let latin = folded.unicodeScalars.allSatisfy {
            $0.isASCII || (0x00C0...0x024F).contains($0.value) || (0x0300...0x036F).contains($0.value)
        }
        return (latin ? folded.folding(options: .diacriticInsensitive, locale: locale) : folded)
            .split(whereSeparator: \.isWhitespace).joined(separator: " ")
    }
}

public struct LocaleRegistry: Sendable {
    public enum ValidationError: Error, Equatable { case invalidDefault, duplicate, unknownFallback, cycle, invalidAlias }
    public static let existingShell: Set<String> = ["ja", "ko", "en", "zh-Hans", "zh-Hant"]
    public static let standard = try! Self(entries: GeneratedLocales.entries, aliases: GeneratedLocales.aliases)

    public let entries: [LocaleEntry]
    public let defaultID: String
    private let byID: [String: LocaleEntry]
    private let aliases: [String: String]
    private let fallbackByID: [String: [String]]

    public init(entries: [LocaleEntry], aliases: [String: String] = [:], defaultID: String = "ja") throws {
        var byID: [String: LocaleEntry] = [:]
        for entry in entries {
            guard byID.updateValue(entry, forKey: entry.id) == nil else { throw ValidationError.duplicate }
        }
        guard let root = byID[defaultID], root.isSelectable, root.fallback.isEmpty else {
            throw ValidationError.invalidDefault
        }
        guard aliases.allSatisfy({ byID[$0.key] == nil && byID[$0.value] != nil }) else {
            throw ValidationError.invalidAlias
        }
        var done: Set<String> = []
        func visit(_ id: String, path: Set<String>) throws {
            guard let entry = byID[id] else { throw ValidationError.unknownFallback }
            if path.contains(id) { throw ValidationError.cycle }
            guard !done.contains(id) else { return }
            for parent in entry.fallback { try visit(parent, path: path.union([id])) }
            done.insert(id)
        }
        for entry in entries { try visit(entry.id, path: []) }
        self.entries = entries
        self.defaultID = defaultID
        self.byID = byID
        self.aliases = aliases
        self.fallbackByID = Dictionary(uniqueKeysWithValues: entries.map { entry in
            var seen: Set<String> = []
            var ordered: [String] = []
            func append(_ id: String) {
                guard let match = byID[id], seen.insert(id).inserted else { return }
                ordered.append(id)
                match.fallback.forEach(append)
            }
            append(entry.id)
            append(defaultID)
            return (entry.id, ordered)
        })
    }

    public subscript(id: String) -> LocaleEntry? { byID[id] }
    public var selectable: [LocaleEntry] { entries.filter(\.isSelectable) }

    /// Accept the project's BCP 47 subset: language, optional script, optional region.
    public func canonicalID(_ raw: String) -> String? {
        guard !raw.isEmpty, raw.utf8.count <= 32,
              raw.utf8.allSatisfy({ (48...57).contains($0) || (65...90).contains($0) ||
                                   (97...122).contains($0) || $0 == 45 || $0 == 95 }) else { return nil }
        let parts = raw.replacingOccurrences(of: "_", with: "-").split(separator: "-", omittingEmptySubsequences: false)
        guard let first = parts.first, (2...3).contains(first.count),
              first.utf8.allSatisfy(Self.isLetter) else { return nil }
        let language = aliases[first.lowercased()] ?? first.lowercased()
        var remaining = parts.dropFirst()
        var script: String?
        var region: String?
        if let part = remaining.first, part.count == 4, part.utf8.allSatisfy(Self.isLetter) {
            script = part.prefix(1).uppercased() + part.dropFirst().lowercased()
            remaining = remaining.dropFirst()
        }
        if let part = remaining.first,
           (part.count == 2 && part.utf8.allSatisfy(Self.isLetter)) ||
           (part.count == 3 && part.utf8.allSatisfy({ (48...57).contains($0) })) {
            region = part.uppercased()
            remaining = remaining.dropFirst()
        }
        guard remaining.isEmpty else { return nil }
        let candidates = [language, script, region].compactMap { $0 }
        let exact = candidates.joined(separator: "-")
        if byID[exact] != nil { return exact }
        if language == "zh" {
            if let script { return byID["zh-" + script]?.id }
            if let region { return ["TW", "HK", "MO"].contains(region) ? "zh-Hant" :
                ["CN", "SG", "MY"].contains(region) ? "zh-Hans" : nil }
            return nil
        }
        if let script, byID[language]?.script != script { return nil }
        return byID[language]?.id
    }

    public func selectedID(_ raw: String) -> String {
        guard let id = canonicalID(raw), byID[id]?.isSelectable == true else { return defaultID }
        return id
    }

    public func fallbackIDs(for id: String) -> [String] {
        fallbackByID[id] ?? [defaultID]
    }

    private static func isLetter(_ byte: UInt8) -> Bool { (65...90).contains(byte) || (97...122).contains(byte) }
}
