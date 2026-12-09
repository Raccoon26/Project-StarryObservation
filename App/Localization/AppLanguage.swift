import Foundation
import StarryCore

struct AppLanguage: RawRepresentable, Identifiable, Hashable, Sendable {
    static let japanese = Self(id: "ja")
    static let allCases = LocaleRegistry.standard.selectable.map { Self(id: $0.id) }

    let rawValue: String
    var id: String { rawValue }

    init?(rawValue: String) {
        let registry = LocaleRegistry.standard
        guard let id = registry.canonicalID(rawValue), registry[id]?.isSelectable == true else { return nil }
        self.init(id: id)
    }

    private init(id: String) { rawValue = id }

    var autonym: String { LocaleRegistry.standard[rawValue]?.autonym ?? "日本語" }
    var direction: LocaleDirection { LocaleRegistry.standard[rawValue]?.direction ?? .ltr }

    func text(_ key: MessageKey) -> String { Self.catalog.text(key, in: rawValue).value }
    func count(_ key: CountMessage, _ value: Int) -> String { Self.catalog.count(key, value, in: rawValue).value }

    private static let catalog: LocalizationCatalog = {
        let registry = LocaleRegistry.standard
        var tables: [String: LocalizationTable] = [:]
        for entry in registry.selectable {
            guard let folder = Bundle.main.resourceURL?.appendingPathComponent(entry.id + ".lproj", isDirectory: true),
                  let data = try? Data(contentsOf: folder.appendingPathComponent("Localizable.strings")),
                  let table = try? LocalizationTable(data: data) else { continue }
            tables[entry.id] = table
        }
        #if DEBUG
        let previews = LocalizationPreviews.tables
        for (id, entries) in previews { tables[id] = LocalizationTable(entries: entries) }
        return LocalizationCatalog(tables: tables, previews: Set(previews.keys))
        #else
        return LocalizationCatalog(tables: tables)
        #endif
    }()

    #if DEBUG
    static var launchPreview: Self? {
        let arguments = ProcessInfo.processInfo.arguments
        guard let index = arguments.firstIndex(of: "--dev03-language-preview"),
              arguments.indices.contains(index + 1),
              let id = LocaleRegistry.standard.canonicalID(arguments[index + 1]),
              LocalizationPreviews.tables[id] != nil else { return nil }
        return Self(id: id)
    }
    #endif
}

extension RootTab {
    var message: MessageKey {
        switch self {
        case .home: .home
        case .sky: .sky
        case .capture: .capture
        case .encyclopedia: .encyclopedia
        case .records: .records
        }
    }
}
