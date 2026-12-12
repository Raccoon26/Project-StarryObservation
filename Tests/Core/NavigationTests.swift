import Foundation
import XCTest
@testable import StarryCore

final class NavigationTests: XCTestCase {
    func testFiveIndependentPathsReselectionAndExplicitPopToRoot() throws {
        let object = try XCTUnwrap(NavigationID("catalog:m31"))
        let record = try XCTUnwrap(NavigationID("record-005"))
        let routes = try [
            XCTUnwrap(ObservationRoute(.settings)),
            XCTUnwrap(ObservationRoute(.skySearch)),
            XCTUnwrap(ObservationRoute(.captureSettings)),
            XCTUnwrap(ObservationRoute(.catalogObject, reference: .object(object))),
            XCTUnwrap(ObservationRoute(.recordDetail, reference: .record(record)))
        ]
        var navigation = ObservationNavigation(allowPreviews: true)
        for route in routes {
            navigation.request(.select(route.kind.tab))
            XCTAssertEqual(navigation.request(.push(route)), .changed)
            XCTAssertEqual(navigation.request(.push(route)), .ignored)
            XCTAssertEqual(navigation.request(.select(route.kind.tab)), .ignored)
            XCTAssertEqual(navigation.screen.route, route)
        }
        for route in routes.reversed() {
            navigation.request(.select(route.kind.tab))
            XCTAssertEqual(navigation.path(for: route.kind.tab), [route])
            XCTAssertEqual(navigation.request(.popToRoot), .changed)
            XCTAssertNil(navigation.screen.route)
        }
    }

    func testInvalidRouteAndBoundedPath() throws {
        let id = try XCTUnwrap(NavigationID("a"))
        XCTAssertNil(NavigationID(""))
        XCTAssertNil(NavigationID("星空 観測"))
        XCTAssertNil(NavigationID(String(repeating: "a", count: 97)))
        XCTAssertNil(NavigationID("../../observation"))
        XCTAssertNil(ObservationRoute(.recordDetail, reference: .object(id)))
        XCTAssertNil(ObservationRoute(.catalogObject))
        let search = try XCTUnwrap(ObservationRoute(.skySearch))
        let storage = try XCTUnwrap(ObservationRoute(.storage))
        var production = ObservationNavigation()
        let guidance = try XCTUnwrap(ObservationRoute(.guidance, reference: .object(id)))
        XCTAssertEqual(production.request(.open(guidance)), .ignored)
        XCTAssertEqual(production.request(.open(search)), .changed)
        XCTAssertEqual(production.bannerRoute, .protected)
        XCTAssertEqual(production.request(.pop), .changed)
        var preview = ObservationNavigation(allowPreviews: true)
        XCTAssertEqual(preview.request(.push(search)), .ignored)
        XCTAssertEqual(preview.request(.push(storage)), .ignored)
        preview.request(.select(.encyclopedia))
        for number in 0..<16 {
            let id = try XCTUnwrap(NavigationID("catalog:\(number)"))
            let item = try XCTUnwrap(ObservationRoute(.catalogObject, reference: .object(id)))
            XCTAssertEqual(preview.request(.push(item)), .changed)
        }
        let overflow = try XCTUnwrap(ObservationRoute(.catalogObject, reference: .object(id)))
        XCTAssertEqual(preview.request(.push(overflow)), .ignored)
        XCTAssertEqual(preview.path(for: .encyclopedia).count, 16)
    }

    func testCrossTabOpenWithStableReferencesAndPrefixPop() throws {
        let target = try XCTUnwrap(NavigationID("catalog:m31"))
        let catalog = try XCTUnwrap(ObservationRoute(.catalogObject, reference: .object(target)))
        let related = try XCTUnwrap(ObservationRoute(.relatedObjects, reference: .object(target)))
        let guidance = try XCTUnwrap(ObservationRoute(.guidance, reference: .object(target)))
        let capture = try XCTUnwrap(ObservationRoute(.captureSettings, reference: .object(target)))
        var navigation = ObservationNavigation(allowPreviews: true)
        XCTAssertEqual(navigation.request(.open(catalog)), .changed)
        XCTAssertEqual(navigation.request(.push(related)), .changed)
        XCTAssertEqual(navigation.request(.open(guidance)), .changed)
        XCTAssertEqual(navigation.screen.route?.reference, .object(target))
        XCTAssertEqual(navigation.request(.open(capture)), .changed)
        XCTAssertEqual(navigation.path(for: .encyclopedia), [catalog, related])
        XCTAssertEqual(navigation.request(.nativePop(tab: .encyclopedia, remaining: [])), .ignored)
        XCTAssertEqual(navigation.request(.open(catalog)), .changed)
        XCTAssertEqual(navigation.path(for: .encyclopedia), [catalog])
        XCTAssertEqual(navigation.request(.nativePop(tab: .encyclopedia, remaining: [related])), .ignored)
        XCTAssertEqual(navigation.request(.nativePop(tab: .encyclopedia, remaining: [])), .changed)
        XCTAssertEqual(navigation.path(for: .capture), [capture])
    }

    func testSettingsParentAndContextualPresentations() throws {
        let settings = try XCTUnwrap(ObservationRoute(.settings))
        let storage = try XCTUnwrap(ObservationRoute(.storage))
        let camera = try XCTUnwrap(ObservationRoute(.permissionCamera))
        let planner = try XCTUnwrap(ObservationRoute(.planner))
        var navigation = ObservationNavigation(allowPreviews: true)
        XCTAssertEqual(navigation.request(.push(settings)), .changed)
        XCTAssertEqual(navigation.request(.push(storage)), .changed)
        XCTAssertEqual(navigation.request(.pop), .changed)
        XCTAssertEqual(navigation.screen.route, settings)
        navigation.request(.select(.sky))
        XCTAssertEqual(navigation.request(.present(camera)), .changed)
        XCTAssertEqual(navigation.presentation?.form, .sheet)
        XCTAssertEqual(navigation.request(.present(planner)), .ignored)
        XCTAssertEqual(navigation.request(.dismiss), .changed)
        XCTAssertEqual(navigation.request(.present(planner)), .changed)
    }

    func testPresentationAndImmersiveRouteBlockAdsAndControlDock() throws {
        let tips = try XCTUnwrap(ObservationRoute(.tips))
        let onboarding = try XCTUnwrap(ObservationRoute(.onboarding))
        let ar = try XCTUnwrap(ObservationRoute(.ar))
        var navigation = ObservationNavigation(allowPreviews: true)
        XCTAssertEqual(navigation.bannerRoute, .home)
        XCTAssertEqual(navigation.request(.present(tips)), .changed)
        XCTAssertTrue(navigation.showsDock)
        XCTAssertEqual(navigation.bannerRoute, .protected)
        XCTAssertEqual(navigation.request(.select(.records)), .ignored)
        XCTAssertEqual(navigation.request(.present(onboarding)), .ignored)
        XCTAssertEqual(navigation.request(.dismiss), .changed)
        XCTAssertEqual(navigation.request(.present(onboarding)), .changed)
        XCTAssertFalse(navigation.showsDock)
        XCTAssertEqual(navigation.request(.dismiss), .changed)
        navigation.request(.select(.records))
        XCTAssertEqual(navigation.bannerRoute, .recordsList)
        navigation.request(.select(.encyclopedia))
        XCTAssertEqual(navigation.bannerRoute, .encyclopediaList)
        navigation.request(.select(.sky))
        XCTAssertEqual(navigation.request(.push(ar)), .changed)
        XCTAssertFalse(navigation.showsDock)
        XCTAssertEqual(navigation.bannerRoute, .protected)
    }

    func testActiveWorkDefersEveryLeavingOperation() throws {
        let detail = try XCTUnwrap(ObservationRoute(.captureSettings))
        for kind in [NavigationWork.Kind.capturing, .compositing, .backup, .restore, .exporting] {
            var navigation = ObservationNavigation(allowPreviews: true)
            navigation.request(.open(detail))
            let work = NavigationWork(kind: kind)
            navigation.setWork(work)
            XCTAssertEqual(navigation.request(.select(.home)), .deferred)
            XCTAssertEqual(navigation.request(.pop), .deferred)
            XCTAssertEqual(navigation.request(.nativePop(tab: .capture, remaining: [])), .deferred)
            XCTAssertEqual(navigation.work, work)
            XCTAssertEqual(navigation.screen.route, detail)
            XCTAssertNil(navigation.confirmExit())
        }
    }

    func testUnsavedWorkAcknowledgementCancellationAndStaleCompletions() throws {
        let settings = try XCTUnwrap(ObservationRoute(.settings))
        var navigation = ObservationNavigation()
        navigation.request(.push(settings))
        let screen = navigation.screen
        var state = NavigationScreenState()
        state.setDraft("draft stays in its owner")
        navigation.updateState(for: screen, state)
        let work = NavigationWork(kind: .unsavedResult)
        navigation.setWork(work)
        XCTAssertEqual(navigation.request(.pop), .confirmationRequired)
        XCTAssertEqual(navigation.request(.select(.sky)), .ignored)
        navigation.cancelExit()
        XCTAssertEqual(navigation.screen, screen)
        XCTAssertEqual(navigation.state(for: screen).draft, state.draft)
        XCTAssertEqual(navigation.request(.select(.records)), .confirmationRequired)
        let first = try XCTUnwrap(navigation.confirmExit())
        XCTAssertEqual(first.work, work)
        XCTAssertNil(navigation.confirmExit())
        navigation.setWork(nil)
        XCTAssertEqual(navigation.finishExit(requestID: UUID(), succeeded: true), .ignored)
        XCTAssertEqual(navigation.finishExit(requestID: first.id, succeeded: false), .deferred)
        XCTAssertEqual(navigation.work, work)
        XCTAssertEqual(navigation.screen, screen)
        XCTAssertEqual(navigation.request(.select(.records)), .confirmationRequired)
        let second = try XCTUnwrap(navigation.confirmExit())
        XCTAssertEqual(second.work, work)
        XCTAssertNotEqual(second.id, first.id)
        XCTAssertEqual(navigation.finishExit(requestID: first.id, succeeded: true), .ignored)
        XCTAssertEqual(navigation.finishExit(requestID: second.id, succeeded: true), .changed)
        XCTAssertEqual(navigation.selected, .records)
        XCTAssertEqual(navigation.state(for: screen).draft, state.draft)
        XCTAssertNil(navigation.work)
    }

    func testInputRetentionAndPruningAfterPop() throws {
        let search = try XCTUnwrap(ObservationRoute(.skySearch))
        let id = try XCTUnwrap(NavigationID("object:m31"))
        var navigation = ObservationNavigation(allowPreviews: true)
        navigation.request(.open(search))
        let screen = navigation.screen
        var state = NavigationScreenState()
        state.setQuery("Andromeda")
        state.sort = .date
        state.day = Date(timeIntervalSince1970: 42)
        state.setDraft("Notes")
        state.setFilters([id])
        state.setMapOptions([id])
        state.selectedObject = id
        state.expanded = true
        navigation.updateState(for: screen, state)
        navigation.request(.select(.home))
        navigation.request(.select(.sky))
        XCTAssertEqual(navigation.state(for: navigation.screen), state)
        navigation.request(.pop)
        XCTAssertEqual(navigation.state(for: screen), NavigationScreenState())
    }

    func testSafeRelaunchKeepsTabSettingsAndKnownAnchors() throws {
        let settings = try XCTUnwrap(ObservationRoute(.settings))
        let search = try XCTUnwrap(ObservationRoute(.skySearch))
        var navigation = ObservationNavigation(allowPreviews: true)
        let home = navigation.screen
        var state = NavigationScreenState()
        state.scrollAnchor = "home.tips"
        navigation.updateState(for: home, state)
        navigation.request(.push(settings))
        let settingsScreen = navigation.screen
        state.scrollAnchor = "settings.display"
        state.setDraft("private draft")
        navigation.updateState(for: settingsScreen, state)
        navigation.request(.open(search))
        navigation.setWork(NavigationWork(kind: .capturing))
        let data = try XCTUnwrap(navigation.checkpointData())
        XCTAssertFalse(String(decoding: data, as: UTF8.self).contains("private"))
        let next = ObservationNavigation.restoring(data)
        XCTAssertEqual(next.selected, .sky)
        XCTAssertEqual(next.path(for: .home), [settings])
        XCTAssertEqual(next.path(for: .sky), [])
        XCTAssertNil(next.work)
        XCTAssertNil(next.presentation)
        XCTAssertEqual(next.state(for: home).scrollAnchor, "home.tips")
        XCTAssertEqual(next.state(for: settingsScreen).scrollAnchor, "settings.display")
        XCTAssertTrue(next.state(for: settingsScreen).draft.isEmpty)
    }

    func testMalformedOversizedOldAndUnsupportedCheckpoints() throws {
        for data in [Data("malformed".utf8), Data(repeating: 32, count: 16_385),
                     Data(#"{"version":0,"selected":"records"}"#.utf8),
                     Data(#"{"version":99,"selected":"records"}"#.utf8)] {
            let result = ObservationNavigation.restoring(data)
            XCTAssertEqual(result.selected, .home)
            XCTAssertTrue(result.path(for: .home).isEmpty)
            XCTAssertEqual(result.bannerRoute, .home)
        }
        let mixed = Data(#"""
        {"version":1,"selected":"retired-tab","paths":{"home":["settings","unknown","tips"],
        "sky":["ar"],"capture":["longCapture"],"records":["settings"],"encyclopedia":["catalogObject"]},
        "anchors":{"home":"invalid","home.settings":"settings.display","records":"home.tips"},
        "presentation":"permissionCamera","work":"capturing"}
        """#.utf8)
        for previews in [false, true] {
            let restored = ObservationNavigation.restoring(mixed, allowPreviews: previews)
            XCTAssertEqual(restored.selected, .home)
            XCTAssertEqual(restored.path(for: .home).map(\.kind), [.settings])
            for tab in RootTab.allCases where tab != .home { XCTAssertTrue(restored.path(for: tab).isEmpty) }
            XCTAssertEqual(restored.state(for: restored.screen).scrollAnchor, "settings.display")
            XCTAssertNil(restored.state(for: NavigationScreen(tab: .home)).scrollAnchor)
            XCTAssertNil(restored.presentation)
            XCTAssertNil(restored.work)
            XCTAssertEqual(restored.bannerRoute, .protected)
        }
    }
}
