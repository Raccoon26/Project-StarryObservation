import Foundation

enum AppLanguage: String, CaseIterable, Identifiable {
    case japanese = "ja"
    case korean = "ko"
    case english = "en"
    case simplifiedChinese = "zh-Hans"
    case traditionalChinese = "zh-Hant"

    var id: Self { self }

    var autonym: String {
        switch self {
        case .japanese: "日本語"
        case .korean: "한국어"
        case .english: "English"
        case .simplifiedChinese: "简体中文"
        case .traditionalChinese: "繁體中文"
        }
    }

    func text(_ key: String) -> String {
        if let value = lookup(key) { return value }
        return Self.japanese.lookup(key) ?? key
    }

    private func lookup(_ key: String) -> String? {
        guard let directory = Bundle.main.url(forResource: rawValue, withExtension: "lproj"),
              let bundle = Bundle(url: directory) else { return nil }
        let missing = "\u{0000}"
        let value = bundle.localizedString(forKey: key, value: missing, table: nil)
        return value == missing ? nil : value
    }
}
