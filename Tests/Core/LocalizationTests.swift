import Foundation
import XCTest
@testable import StarryCore

final class LocalizationTests: XCTestCase {
    private let registry = LocaleRegistry.standard

    func testRegistryAndDefaultDoNotDependOnSystemPreferences() {
        XCTAssertGreaterThanOrEqual(registry.entries.count, 33)
        XCTAssertEqual(registry.selectable.map(\.id), ["ja", "ko", "en", "zh-Hans", "zh-Hant"])
        XCTAssertEqual(registry.selectedID(""), "ja")
        XCTAssertEqual(registry.selectedID("ar"), "ja")
        XCTAssertEqual(registry.selectedID("xx-ZZ"), "ja")
        XCTAssertEqual(registry.selectedID("en-CA"), "en")
        XCTAssertEqual(registry["ar"]?.direction, .rtl)
        XCTAssertEqual(registry["he"]?.direction, .rtl)
        XCTAssertEqual(registry["fa"]?.direction, .rtl)
        XCTAssertEqual(registry["hi"]?.script, "Deva")
        XCTAssertEqual(registry["bn"]?.script, "Beng")
        XCTAssertEqual(registry["th"]?.script, "Thai")
        XCTAssertTrue(registry.entries.allSatisfy { !$0.releaseReady })
    }

    func testNormalizationPreservesExplicitChineseScriptAndRejectsMalformedIDs() {
        XCTAssertEqual(registry.canonicalID("NO_no"), "nb")
        XCTAssertEqual(registry.canonicalID("iw-IL"), "he")
        XCTAssertEqual(registry.canonicalID("pt-BR"), "pt")
        XCTAssertEqual(registry.canonicalID("ZH_hAnT_HK"), "zh-Hant")
        XCTAssertEqual(registry.canonicalID("zh-CN"), "zh-Hans")
        XCTAssertEqual(registry.canonicalID("zh-Hant-CN"), "zh-Hant")
        XCTAssertEqual(registry.canonicalID("zh-SG"), "zh-Hans")
        for invalid in ["zh", "zh-Latn", "zh--CN", "en-US-extra", "../ja", "ja\u{0}", "en-A1", "zz"] {
            XCTAssertNil(registry.canonicalID(invalid), invalid)
        }
    }

    func testFallbackUsesTrustedTablesAndNeverDisplaysKey() throws {
        let japanese = LocalizationTable(entries: ["settings": "設定", "home": "ホーム"])
        let english = LocalizationTable(entries: ["settings": "Settings", "home": "   "])
        let draft = LocalizationTable(entries: ["settings": "الإعدادات"])
        let catalog = LocalizationCatalog(tables: ["ja": japanese, "en": english, "ar": draft])
        XCTAssertEqual(catalog.text(.settings, in: "en-US"), .init(value: "Settings", source: .exact))
        XCTAssertEqual(catalog.text(.home, in: "en"), .init(value: "ホーム", source: .japanese))
        XCTAssertEqual(catalog.text(.settings, in: "ar"), .init(value: "設定", source: .japanese))
        XCTAssertEqual(catalog.text(.capture, in: "missing").source, .emergency)
        XCTAssertFalse(catalog.text(.capture, in: "missing").value.contains("capture"))
        let preview = LocalizationCatalog(tables: ["ja": japanese, "ar": draft], previews: ["ar"])
        XCTAssertEqual(preview.text(.settings, in: "ar").source, .exact)
        XCTAssertEqual(preview.text(.home, in: "ar").source, .japanese)
    }

    func testMalformedTableIsRejectedAndMissingTableFallsBack() throws {
        XCTAssertThrowsError(try LocalizationTable(data: Data([0xff, 0x11, 0x22])))
        let array = try PropertyListSerialization.data(fromPropertyList: ["home", "Home"], format: .binary, options: 0)
        XCTAssertThrowsError(try LocalizationTable(data: array))
        let wrong = try PropertyListSerialization.data(fromPropertyList: ["home": 7], format: .xml, options: 0)
        XCTAssertThrowsError(try LocalizationTable(data: wrong))
        let japanese = try PropertyListSerialization.data(fromPropertyList: ["home": "ホーム"], format: .binary, options: 0)
        let catalog = try LocalizationCatalog(tables: ["ja": LocalizationTable(data: japanese)])
        XCTAssertEqual(catalog.text(.home, in: "zh-Hant"), .init(value: "ホーム", source: .japanese))
    }

    func testApprovedParentFallbackAndCycleAndUnknownParent() throws {
        let root = try XCTUnwrap(registry["ja"])
        func entry(_ id: String, _ fallback: [String]) -> LocaleEntry {
            .init(id: id, autonym: id, script: "Latn", direction: .ltr, regions: [],
                  selection: .approved, resource: .installed, review: .reviewed, aliases: [],
                  cardinal: .one, fallback: fallback, science: .missing, releaseReady: false)
        }
        let valid = try LocaleRegistry(entries: [root, entry("en", ["ja"]), entry("en-GB", ["en", "ja"])])
        XCTAssertEqual(valid.fallbackIDs(for: "en-GB"), ["en-GB", "en", "ja"])
        XCTAssertEqual(valid.canonicalID("en-GB"), "en-GB")
        let catalog = LocalizationCatalog(registry: valid, tables: ["en": .init(entries: ["home":"Home"])])
        XCTAssertEqual(catalog.text(.home, in: "en-GB"), .init(value: "Home", source: .parent))
        XCTAssertThrowsError(try LocaleRegistry(entries: [root, entry("en", ["de"]), entry("de", ["en"])])) {
            XCTAssertEqual($0 as? LocaleRegistry.ValidationError, .cycle)
        }
        XCTAssertThrowsError(try LocaleRegistry(entries: [root, entry("en", ["xx"])])) {
            XCTAssertEqual($0 as? LocaleRegistry.ValidationError, .unknownFallback)
        }
    }

    func testArabicAndRussianIntegerCardinalsIncludingExtremes() {
        for (count, expected): (Int, CardinalCategory) in [(0, .zero), (1, .one), (2, .two), (3, .few),
                                                          (11, .many), (99, .many), (100, .other), (103, .few)] {
            XCTAssertEqual(CardinalRule.arabic.category(for: count), expected, "\(count)")
        }
        for (count, expected): (Int, CardinalCategory) in [(0, .many), (1, .one), (2, .few),
                                                          (5, .many), (11, .many), (14, .many),
                                                          (21, .one), (24, .few), (-21, .one), (.min, .many)] {
            XCTAssertEqual(CardinalRule.russian.category(for: count), expected, "\(count)")
        }
        XCTAssertEqual(CardinalRule.other.category(for: 1), .other)
        XCTAssertEqual(CardinalRule.one.category(for: 1), .one)
    }

    func testTypedArgumentsPermitReorderingAndRejectUnsafeFormats() {
        XCTAssertEqual(MessageTemplate.render("%2$@ · %1$@ %%", arguments: ["M31", "科目"]), "科目 · M31 %")
        XCTAssertEqual(MessageTemplate.render("%1$@", arguments: ["literal %n"]), "literal %n")
        for invalid in ["missing", "%n", "%1$d", "%0$@", "%2$@", "%@", "%", "%1$"] {
            XCTAssertNil(MessageTemplate.render(invalid, arguments: ["value"]), invalid)
        }
        let catalog = LocalizationCatalog(tables: [
            "ja": .init(entries: ["language.matches.other":"%1$@ 件"]),
            "en": .init(entries: ["language.matches.one":"%1$@ language", "language.matches.other":"%1$d languages"]),
            "ar": .init(entries: ["language.matches.two":"لغتان (%1$@)"])
        ], previews: ["ar"])
        XCTAssertEqual(catalog.count(.languageMatches, 1, in: "en").value, "1 language")
        XCTAssertEqual(catalog.count(.languageMatches, 4, in: "en"), .init(value: "4 件", source: .japanese))
        XCTAssertEqual(catalog.count(.languageMatches, 2, in: "ar").source, .exact)
    }

    func testSearchNormalizesCandidateSpellingsWithoutChangingStableIDs() throws {
        let a = try XCTUnwrap(NavigationID("catalog:M31"))
        let b = try XCTUnwrap(NavigationID("catalog:ambiguous"))
        let names = ["アンドロメダ銀河", "안드로메다 은하", "Andromeda Galaxy", "Ｍ３１", "NGC 224"]
        let aliases = names.map { CatalogAlias(objectID: a, language: "en", spelling: $0) }
        XCTAssertEqual(Set(aliases.map(\.objectID)), [a])
        XCTAssertEqual(aliases[3].searchText, "m31")
        XCTAssertEqual(CatalogAlias(objectID: b, language: "en", spelling: "M31").searchText, aliases[3].searchText)
        XCTAssertNotEqual(a, b)
        XCTAssertEqual(LocaleSearch.normalized("François", language: "fr"), "francois")
        XCTAssertEqual(LocaleSearch.normalized("বাংলা", language: "bn"), "বাংলা")
        XCTAssertTrue(try XCTUnwrap(registry["zh-Hant"]).matches("traditional", in: "ja"))
    }

    func testDateTimeNumberUnitsAndCatalogDirectionUseExplicitDisplayContext() throws {
        let instant = Date(timeIntervalSince1970: 1_783_080_000)
        let utc = try XCTUnwrap(TimeZone(identifier: "UTC"))
        let newYork = try XCTUnwrap(TimeZone(identifier: "America/New_York"))
        let usa = ObservationDisplay(locale: Locale(identifier: "en-US"), timeZone: utc, hourCycle: .twelve)
        let german = ObservationDisplay(locale: Locale(identifier: "de-DE"), timeZone: newYork, hourCycle: .twentyFour)
        XCTAssertNotEqual(usa.date(instant), german.date(instant))
        XCTAssertTrue(usa.time(instant).contains("PM"))
        XCTAssertFalse(german.time(instant).contains("PM"))
        XCTAssertTrue(newYork.isDaylightSavingTime(for: instant))
        XCTAssertTrue(ObservationDisplay.utc(instant).hasSuffix("Z"))
        XCTAssertEqual(usa.number(1234.5), "1,234.5")
        XCTAssertEqual(german.number(1234.5), "1.234,5")
        XCTAssertEqual(german.quantity(1.5, unit: .lightYears), "\u{2066}1,5\u{202F}ly\u{2069}")
        XCTAssertNil(german.quantity(.infinity, unit: .degrees))
        XCTAssertEqual(usa.rightAscension(degrees: 360), usa.rightAscension(degrees: 0))
        XCTAssertEqual(usa.rightAscension(degrees: 359.99999), usa.rightAscension(degrees: 0))
        XCTAssertTrue(try XCTUnwrap(usa.declination(degrees: -90)).contains("−90°"))
        XCTAssertNil(usa.declination(degrees: 91))
        let id = try XCTUnwrap(NavigationID("NGC:224"))
        XCTAssertEqual(ObservationDisplay.catalogLabel(id), "\u{2066}NGC:224\u{2069}")
        let calculate = {
            HorizontalCoordinates.geometric(rightAscension: 0.31, declination: -0.12,
                                            latitude: 0.63, localSiderealTime: 1.47)
        }
        let coordinates = try XCTUnwrap(calculate())
        let arabic = ObservationDisplay(locale: Locale(identifier: "ar"), timeZone: utc)
        XCTAssertNotNil(arabic.quantity(coordinates.altitude * 180 / .pi, unit: .degrees))
        XCTAssertEqual(calculate(), coordinates)
    }

    func testSettingsLanguageChildIsRestorableAndKeepsIndependentPaths() throws {
        let settings = try XCTUnwrap(ObservationRoute(.settings))
        let language = try XCTUnwrap(ObservationRoute(.language))
        var navigation = ObservationNavigation()
        XCTAssertNotEqual(navigation.request(.push(language)), .changed)
        XCTAssertEqual(navigation.request(.push(settings)), .changed)
        XCTAssertEqual(navigation.request(.push(language)), .changed)
        XCTAssertEqual(navigation.bannerRoute, .protected)
        navigation.request(.select(.sky))
        navigation.request(.select(.home))
        XCTAssertEqual(navigation.path(for: .home), [settings, language])
        XCTAssertEqual(ObservationNavigation.restoring(navigation.checkpointData()).path(for: .home), [settings, language])
    }

    func testOfflineLookupStress() {
        let tables = Dictionary(uniqueKeysWithValues: registry.selectable.map {
            ($0.id, LocalizationTable(entries: ["home": $0.autonym]))
        })
        let catalog = LocalizationCatalog(tables: tables)
        let start = ContinuousClock.now
        let languages = registry.selectable.map(\.id)
        var characters = 0
        for index in 0..<50_000 {
            characters += catalog.text(.home, in: languages[index % languages.count]).value.count
        }
        print("DEV-03 50000 offline lookups:", start.duration(to: .now), "aggregate characters:", characters)
        XCTAssertGreaterThan(characters, 50_000)
    }
}
