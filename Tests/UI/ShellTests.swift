import XCTest

final class ShellTests: XCTestCase {
    #if targetEnvironment(simulator)
    @MainActor
    func testDEV07CalculatedSkyZoomAndSolarSafety() {
        let app = newApp()
        app.launchArguments = ["-starry.locale", "en", "--dev07-sky-preview", "--dev01-banner"]
        app.launch()
        app.buttons["tab.sky"].tap()
        XCTAssertTrue(app.staticTexts["sky.preview"].waitForExistence(timeout: 10), "Fixed observation preview")
        XCTAssertTrue(app.staticTexts["shell.status"].label.contains("catalogs are pending"), "Catalog availability notice")
        XCTAssertFalse(app.staticTexts["fixture.banner"].exists)
        let content = app.scrollViews["page.content"]
        let zoom = app.buttons["sky.zoomIn"]
        let reset = app.buttons["sky.reset"]
        reveal(reset, in: content)
        reset.tap()
        XCTAssertEqual(app.staticTexts["sky.fov"].label, "100°")
        zoom.tap()
        XCTAssertEqual(app.staticTexts["sky.fov"].label, "80°")
        attachScreenshot("DEV07-Sky-Calculated")
        let list = app.buttons["sky.bodies"]
        XCTAssertTrue(list.waitForExistence(timeout: 10), "Calculated Solar System list")
        list.tap()
        let sun = app.buttons["sky.body.solar:sun"]
        XCTAssertTrue(sun.waitForExistence(timeout: 10), "Sun selection action")
        sun.tap()
        let warning = app.descendants(matching: .any)["sky.solarSafety"].firstMatch
        XCTAssertTrue(warning.waitForExistence(timeout: 10), "Solar warning after choosing the Sun")
        XCTAssertFalse(app.staticTexts["fixture.banner"].exists)
        reveal(warning, in: content, skyMargin: true)
        attachScreenshot("DEV07-Sun-Safety")
    }

    @MainActor
    func testDEV07ManualWithoutLocationAndRestoresZoom() {
        let app = newApp(persistent: true)
        app.launchArguments = ["-starry.locale", "en"]
        app.launch()
        app.buttons["tab.sky"].tap()
        XCTAssertTrue(app.staticTexts["sky.context"].label.contains("latitude and longitude"))
        XCTAssertFalse(app.buttons["sky.bodies"].exists)
        let zoom = app.buttons["sky.zoomOut"]
        let content = app.scrollViews["page.content"]
        let reset = app.buttons["sky.reset"]
        reveal(reset, in: content)
        reset.tap()
        zoom.tap()
        XCTAssertEqual(app.staticTexts["sky.fov"].label, "125°")
        app.terminate()
        app.launch()
        app.buttons["tab.sky"].tap()
        XCTAssertTrue(app.staticTexts["sky.fov"].waitForExistence(timeout: 6))
        XCTAssertEqual(app.staticTexts["sky.fov"].label, "125°")
        reveal(reset, in: content)
        reset.tap()
        XCTAssertEqual(app.staticTexts["sky.fov"].label, "100°")
    }

    @MainActor
    func testDEV07NightSkyAndLargeTextHaveAccessibleControls() {
        let app = newApp()
        app.launchArguments = ["-starry.locale", "en", "-starry.design.theme", "nightRed",
                               "--dev07-sky-preview", "-starry.direction.manual", "1|180|25",
                               "-starry.design.gloves", "YES",
                               "-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"]
        app.launch()
        app.buttons["tab.sky"].tap()
        let fieldOfView = app.staticTexts["sky.fov"]
        let zoom = app.buttons["sky.zoomOut"]
        XCTAssertTrue(zoom.waitForExistence(timeout: 6))
        XCTAssertEqual(zoom.label, "Zoom out")
        XCTAssertGreaterThanOrEqual(zoom.frame.height, 56)
        let initial = fieldOfView.label
        let availableZoom = initial == "160°" ? app.buttons["sky.zoomIn"] : zoom
        availableZoom.tap()
        XCTAssertNotEqual(fieldOfView.label, initial)
        XCTAssertFalse(app.staticTexts["fixture.banner"].exists)
        attachScreenshot("DEV07-Sky-Night-Accessibility")
    }

    @MainActor
    func testDEV06SimulatorManualDirectionPersistsAndStaysProtected() {
        let app = newApp()
        app.launchArguments = ["-starry.locale", "en", "--dev01-banner", "--dev06-sensor-diagnostic"]
        app.launch()
        app.buttons["tab.sky"].tap()
        XCTAssertTrue(app.staticTexts["Orientation sensors unavailable"].waitForExistence(timeout: 6))
        XCTAssertFalse(app.staticTexts["fixture.banner"].exists)
        let content = app.scrollViews["page.content"]
        let mode = app.buttons["direction.mode"]
        mode.tap()
        XCTAssertEqual(mode.label, "Use device orientation")
        let reset = app.buttons["direction.reset"]
        reveal(reset, in: content, skyMargin: true)
        reset.tap()
        let azimuth = app.staticTexts["direction.manualAz"]
        XCTAssertEqual(azimuth.label, "0°", "Reset should leave the map facing true north")
        let more = app.buttons["direction.azPlus"]
        XCTAssertTrue(more.waitForExistence(timeout: 10), "Manual azimuth adjustment")
        more.tap()
        XCTAssertEqual(azimuth.label, "5°", "Activating the manual adjustment should add five degrees")
        attachScreenshot("DEV06-Manual-Direction")
        app.terminate()
        app.launch()
        app.buttons["tab.sky"].tap()
        XCTAssertTrue(azimuth.waitForExistence(timeout: 6))
        XCTAssertEqual(azimuth.label, "5°")
        reveal(reset, in: content, skyMargin: true)
        reset.tap()
        XCTAssertEqual(azimuth.label, "0°")
        XCTAssertFalse(app.staticTexts["fixture.banner"].exists)
    }

    @MainActor
    func testDEV06ManualTrueNorthKeepsAzimuthInRTL() {
        let app = newApp()
        app.launchArguments = ["--dev03-language-preview", "ar",
                               "-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"]
        app.launch()
        app.buttons["tab.sky"].tap()
        let content = app.scrollViews["page.content"]
        let more = app.buttons["direction.azPlus"]
        let reset = app.buttons["direction.reset"]
        reveal(reset, in: content)
        reset.tap()
        for _ in 0..<4 {
            if more.isHittable && more.frame.minY >= content.frame.minY { break }
            scrollSky(content, towardEnd: false)
        }
        XCTAssertTrue(more.isHittable)
        more.tap()
        let azimuth = app.staticTexts["direction.manualAz"]
        XCTAssertTrue(azimuth.label.contains("5") || azimuth.label.contains("٥"))
        attachScreenshot("DEV06-Manual-RTL-Large-Text")
        reveal(reset, in: content)
        reset.tap()
    }
    #endif

    @MainActor
    func testDEV05AstronomyRunsOfflineInDebugDiagnostic() {
        let app = newApp()
        app.launchArguments = ["--dev05-astronomy-diagnostic"]
        app.launch()
        let report = app.staticTexts["dev05.astronomy.report"]
        XCTAssertTrue(report.waitForExistence(timeout: 10))
        let predicate = NSPredicate(format: "label BEGINSWITH %@", "DEV05 astronomy PASS bodies=10 streamed=665000")
        XCTAssertEqual(XCTWaiter.wait(for: [XCTNSPredicateExpectation(predicate: predicate, object: report)],
                                      timeout: 20), .completed, report.label)
        let switchBody = app.buttons["dev05.astronomy.switch"]
        XCTAssertEqual(switchBody.label, "Show Sun")
        switchBody.tap()
        XCTAssertEqual(switchBody.label, "Show Moon")
        let evidence = XCTAttachment(string: report.label)
        evidence.name = "DEV05 astronomy evidence"
        evidence.lifetime = .keepAlways
        add(evidence)
    }

    @MainActor
    func testDEV04PrivateStoragePersistsAndReopens() {
        let app = newApp()
        let id = UUID().uuidString.lowercased()
        for phase in ["seed", "read"] {
            app.launchArguments = ["--dev04-storage-smoke", id, phase]
            app.launch()
            let report = app.staticTexts["dev04.storage.report"]
            XCTAssertTrue(report.waitForExistence(timeout: 10))
            let expected = NSPredicate(format: "label BEGINSWITH %@", "DEV04 storage \(phase) PASS sqlite=")
            let matched = XCTNSPredicateExpectation(predicate: expected, object: report)
            XCTAssertEqual(XCTWaiter.wait(for: [matched], timeout: 15), .completed, report.label)
            let evidence = XCTAttachment(string: report.label)
            evidence.name = "DEV04 storage \(phase)"
            evidence.lifetime = .keepAlways
            add(evidence)
            app.terminate()
        }
    }

    @MainActor
    func testJapaneseDefaultAndFiveNativeTabs() {
        let app = newApp()
        // An invalid stored value exercises the same fallback as a clean install.
        app.launchArguments = ["-AppleLanguages", "(en)", "-starry.locale", "invalid"]
        app.launch()
        XCTAssertTrue(app.staticTexts["home.productHeading"].exists)
        XCTAssertEqual(app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH %@", "tab.")).count, 5)
        for (id, label) in [("sky", "星図"), ("capture", "撮影"), ("encyclopedia", "図鑑"), ("records", "記録")] {
            let tab = app.buttons["tab.\(id)"]
            XCTAssertEqual(tab.label, label)
            tab.tap()
            XCTAssertEqual(app.staticTexts["page.heading"].label, label)
            XCTAssertTrue(tab.isSelected)
            XCTAssertTrue(app.staticTexts["shell.status"].exists)
        }
        app.buttons["tab.home"].tap()
        XCTAssertTrue(app.staticTexts["home.productHeading"].exists)
        attachScreenshot("Home-Japanese")
    }

    @MainActor
    func testPriorityLocaleResourcesAndSettings() {
        let titles = [
            ("ko", "별 지도", "설정"), ("en", "Sky Map", "Settings"),
            ("zh-Hans", "星图", "设置"), ("zh-Hant", "星圖", "設定")
        ]
        for (locale, sky, settings) in titles {
            let app = newApp()
            app.launchArguments = ["-starry.locale", locale, "-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"]
            app.launch()
            XCTAssertEqual(app.buttons["tab.sky"].label, sky, locale)
            XCTAssertEqual(app.staticTexts["home.productHeading"].label, "Starry Observation", locale)
            if locale == "ko" { attachScreenshot("Home-\(locale)-AXXXL") }
            attachScreenshot("DEV03-Home-\(locale)-AXXXL")
            app.buttons["home.settings"].tap()
            XCTAssertEqual(app.staticTexts["page.heading"].label, settings, locale)
            attachScreenshot("Settings-\(locale)-AXXXL")
            app.terminate()
        }
    }

    @MainActor
    func testLanguageSwitchAndPersistence() {
        let app = newApp()
        app.launch()
        app.buttons["home.settings"].tap()
        app.buttons["locale.en"].tap()
        XCTAssertEqual(app.staticTexts["page.heading"].label, "Settings")
        app.terminate()
        app.launch()
        XCTAssertEqual(app.buttons["tab.sky"].label, "Sky Map")
        app.buttons["home.settings"].tap()
        app.buttons["locale.ja"].tap()
        XCTAssertEqual(app.staticTexts["page.heading"].label, "設定")
    }

    @MainActor
    func testSettingsDisplayPreferencesAndTouchTargets() {
        let app = newApp()
        app.launchArguments = ["-starry.locale", "en"]
        app.launch()
        let settings = app.buttons["home.settings"]
        XCTAssertGreaterThanOrEqual(settings.frame.width, 44)
        settings.tap()
        attachScreenshot("Settings-Standard")
        let content = app.scrollViews["page.content"]
        let night = app.buttons["theme.nightRed"]
        let gloves = app.switches["Glove mode"]
        reveal(night, in: content)
        night.tap()
        XCTAssertTrue(night.isSelected)
        reveal(gloves, in: content)
        if gloves.value as? String != "1" { gloves.tap() }
        XCTAssertEqual(gloves.value as? String, "1")
        XCTAssertGreaterThanOrEqual(gloves.frame.height, 56)
        app.terminate()
        app.launch()
        XCTAssertGreaterThanOrEqual(settings.frame.width, 56)
        settings.tap()
        reveal(night, in: content)
        XCTAssertTrue(night.isSelected)
        reveal(gloves, in: content)
        XCTAssertEqual(gloves.value as? String, "1")
        gloves.tap()
        XCTAssertEqual(gloves.value as? String, "0")
        let standard = app.buttons["theme.standard"]
        if !standard.isHittable { content.swipeDown() }
        reveal(standard, in: content)
        standard.tap()
    }

    #if targetEnvironment(simulator)
    @MainActor
    func testCameraDiagnosticReportsNoPhysicalCameraInSimulator() {
        let app = newApp()
        app.launchArguments = ["--camera-probe-report"]
        app.launch()
        XCTAssertTrue(app.navigationBars["Camera probe"].exists)
        XCTAssertTrue(app.staticTexts["No physical camera available."].exists)
        XCTAssertFalse(app.buttons["Capture one test image"].exists)
    }
    #endif

    @MainActor
    func testBannerSeparationAndFinalTipIsReachable() {
        let app = newApp()
        app.launchArguments = ["-starry.locale", "ja", "--dev01-banner", "--dev01-tall-banner"]
        app.launch()
        let banner = app.staticTexts["fixture.banner"]
        XCTAssertTrue(banner.waitForExistence(timeout: 8))
        let content = app.scrollViews["page.content"]
        XCTAssertLessThanOrEqual(content.frame.maxY, banner.frame.minY - 7)
        XCTAssertGreaterThanOrEqual(app.buttons["tab.home"].frame.minY - banner.frame.maxY, 7)
        XCTAssertEqual(banner.frame.height, 92, accuracy: 1)
        attachScreenshot("Home-Banner")
        let tip = app.buttons["home.tips.action"]
        reveal(tip, in: content)
        XCTAssertTrue(tip.isHittable)
        XCTAssertLessThanOrEqual(tip.frame.maxY, banner.frame.minY - 7)
        attachScreenshot("Home-Banner-Last-Content")
        tip.tap()
        XCTAssertTrue(app.staticTexts.matching(NSPredicate(format: "identifier == %@ AND label == %@", "page.heading", "観測のヒント"))
            .firstMatch.waitForExistence(timeout: 5))
        XCTAssertFalse(banner.exists)
    }

    @MainActor
    func testAdFreeNoFillAndProtectedRoutesCollapseBanner() {
        let app = newApp()
        app.launchArguments = ["-starry.locale", "ja", "--dev01-banner", "--dev01-ad-free"]
        app.launch()
        XCTAssertFalse(app.staticTexts["fixture.banner"].exists)
        let adFreeHeight = app.scrollViews["page.content"].frame.height
        attachScreenshot("Home-Ad-Free")
        app.launchArguments = ["-starry.locale", "ja", "--dev01-banner", "--dev01-no-fill"]
        app.launch()
        XCTAssertFalse(app.staticTexts["fixture.banner"].exists)
        XCTAssertEqual(app.scrollViews["page.content"].frame.height, adFreeHeight, accuracy: 1)
        app.launchArguments = ["-starry.locale", "ja", "--dev01-banner", "--dev01-oversized-banner"]
        app.launch()
        XCTAssertFalse(app.staticTexts["fixture.banner"].exists)
        XCTAssertEqual(app.scrollViews["page.content"].frame.height, adFreeHeight, accuracy: 1)
        app.launchArguments = ["-starry.locale", "ja", "--dev01-banner"]
        app.launch()
        XCTAssertTrue(app.staticTexts["fixture.banner"].waitForExistence(timeout: 8))
        app.buttons["home.settings"].tap()
        XCTAssertEqual(app.staticTexts["page.heading"].label, "設定")
        XCTAssertFalse(app.staticTexts["fixture.banner"].exists)
        app.buttons["tab.encyclopedia"].tap()
        XCTAssertTrue(app.staticTexts["fixture.banner"].waitForExistence(timeout: 8))
        app.buttons["tab.records"].tap()
        XCTAssertTrue(app.staticTexts["fixture.banner"].waitForExistence(timeout: 8))
        XCTAssertLessThan(app.scrollViews["page.content"].frame.height, adFreeHeight)
        app.buttons["tab.capture"].tap()
        XCTAssertFalse(app.staticTexts["fixture.banner"].exists)
        XCTAssertEqual(app.scrollViews["page.content"].frame.height, adFreeHeight, accuracy: 1)
    }

    @MainActor
    func testGalleryThemesAndAccessibleControls() {
        let app = newApp()
        app.launchArguments = ["-starry.locale", "en", "--dev01-gallery", "--dev01-red", "--dev01-banner",
                               "--dev01-long", "--dev01-gloves",
                               "-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"]
        app.launch()
        XCTAssertTrue(app.staticTexts["Component Gallery"].exists)
        XCTAssertTrue(app.switches["Glove mode"].exists)
        XCTAssertFalse(app.staticTexts["fixture.banner"].exists)
        attachScreenshot("Gallery-Night-Red-AXXXL")
        let primary = app.buttons["gallery.primary"]
        let content = app.scrollViews["page.content"]
        reveal(primary, in: content)
        XCTAssertTrue(primary.isHittable)
        XCTAssertEqual(primary.label, "Beobachtungsinformationen für den ausgewählten Himmelskörper anzeigen")
        XCTAssertGreaterThanOrEqual(primary.frame.height, 56)
        attachScreenshot("Gallery-Long-Controls-AXXXL")
        app.launchArguments = ["-starry.locale", "en", "--dev01-gallery", "--dev01-rtl", "--dev01-power"]
        app.launch()
        XCTAssertTrue(app.buttons["tab.home"].isSelected)
        XCTAssertGreaterThan(app.buttons["tab.home"].frame.midX, app.buttons["tab.records"].frame.midX)
        reveal(app.buttons["gallery.primary"], in: app.scrollViews["page.content"])
        XCTAssertTrue(app.buttons["gallery.primary"].label.contains("إحداثيات"))
        attachScreenshot("Gallery-Power-Saving-RTL")
    }

    @MainActor
    func testGalleryFeedbackAndDisabledStates() {
        let app = newApp()
        app.launchArguments = ["-starry.locale", "en", "--dev01-gallery"]
        app.launch()
        let content = app.scrollViews["page.content"]
        let disable = app.switches["Disable sample actions"]
        reveal(disable, in: content)
        disable.tap()
        let primary = app.buttons["gallery.primary"]
        reveal(primary, in: content)
        XCTAssertTrue(primary.exists)
        XCTAssertFalse(primary.isEnabled)
        attachScreenshot("Gallery-Disabled")
        let loading = app.staticTexts["Loading observations"]
        reveal(loading, in: content)
        XCTAssertTrue(loading.exists)
        XCTAssertTrue(app.staticTexts["Sample could not be opened"].exists)
        XCTAssertTrue(app.staticTexts["Camera permission denied"].exists)
        attachScreenshot("Gallery-Feedback")
    }

    @MainActor
    private func newApp(persistent: Bool = false) -> XCUIApplication {
        let app = XCUIApplication()
        if persistent {
            app.launchEnvironment["STARRY_NAVIGATION_TEST_KEY"] = UUID().uuidString
        } else {
            app.launchEnvironment["STARRY_NAVIGATION_EPHEMERAL"] = "1"
        }
        return app
    }

    @MainActor
    private func reveal(_ element: XCUIElement, in scrollView: XCUIElement, skyMargin: Bool = false) {
        for _ in 0..<8 {
            if element.exists && element.isHittable && element.frame.maxY <= scrollView.frame.maxY { break }
            if skyMargin || scrollView.descendants(matching: .any)["sky.map"].exists {
                let towardEnd = !element.exists || element.frame.midY >= scrollView.frame.midY
                scrollSky(scrollView, towardEnd: towardEnd)
            } else {
                scrollView.swipeUp()
            }
        }
    }

    @MainActor
    private func scrollSky(_ scrollView: XCUIElement, towardEnd: Bool) {
        // The chart consumes pan gestures. Scroll from the margin beside it.
        let origin = scrollView.coordinate(withNormalizedOffset: .zero)
        let height = scrollView.frame.height
        let bottom = origin.withOffset(CGVector(dx: 8, dy: height * 0.75))
        let top = origin.withOffset(CGVector(dx: 8, dy: height * 0.25))
        (towardEnd ? bottom : top).press(forDuration: 0.05, thenDragTo: towardEnd ? top : bottom)
    }

    @MainActor
    private func attachScreenshot(_ name: String) {
        let attachment = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }
}

extension ShellTests {
    @MainActor
    func testNavigationFiveIndependentStacksAndSameTabPolicy() {
        let app = newApp()
        app.launchArguments = ["-starry.locale", "en", "--dev02-routes"]
        app.launch()
        let destinations = [
            ("home", "recommendations", "Recommendation preview", ""),
            ("sky", "skySearch", "Sky search preview", "Sky Map"),
            ("capture", "captureSettings", "Capture settings preview", "Capture"),
            ("encyclopedia", "catalogObject", "Catalog object preview", "Catalog"),
            ("records", "recordDetail", "Record detail preview", "Records")
        ]
        attachScreenshot("DEV02-Home")
        app.buttons["Find stars"].tap()
        expectPage("Sky Map", in: app)
        app.buttons["tab.home"].tap()
        app.buttons["Capture stars"].tap()
        expectPage("Capture", in: app)
        app.buttons["tab.home"].tap()
        app.buttons["Plan a session"].tap()
        expectPage("Plan a session", in: app)
        app.buttons["modal.close"].tap()
        for (tab, route, title, _) in destinations {
            app.buttons["tab.\(tab)"].tap()
            let button = app.buttons["dev02.route.\(route)"]
            reveal(button, in: app.scrollViews["page.content"])
            button.tap()
            expectPage(title, in: app)
            XCTAssertTrue(app.buttons["tab.\(tab)"].isSelected)
            attachScreenshot("DEV02-Route-\(tab)")
        }
        for (tab, _, title, root) in destinations.reversed() {
            let item = app.buttons["tab.\(tab)"]
            item.tap()
            expectPage(title, in: app)
            item.tap()
            expectPage(title, in: app)
            app.buttons["page.back"].tap()
            if tab == "home" {
                XCTAssertTrue(app.staticTexts["home.productHeading"].waitForExistence(timeout: 8))
            } else {
                expectPage(root, in: app)
            }
            let gone = XCTNSPredicateExpectation(predicate: NSPredicate(format: "exists == false"),
                                                 object: heading(title, in: app))
            XCTAssertEqual(XCTWaiter.wait(for: [gone], timeout: 8), .completed, title)
        }
        XCTAssertTrue(app.staticTexts["home.productHeading"].exists)
    }

    @MainActor
    func testNavigationCrossTabContextFullScreenAndInputRetention() {
        let app = newApp()
        app.launchArguments = ["-starry.locale", "en", "--dev02-routes", "--dev01-banner"]
        app.launch()
        app.buttons["tab.sky"].tap()
        app.buttons["dev02.route.skySearch"].tap()
        let search = app.textFields["Fixture search"]
        search.tap()
        search.typeText("M31")
        app.buttons["dev02.filter"].tap()
        XCTAssertTrue(app.buttons["dev02.filter"].isSelected)
        app.buttons["tab.records"].tap()
        XCTAssertTrue(app.staticTexts["fixture.banner"].waitForExistence(timeout: 5))
        app.buttons["dev02.route.recordDetail"].tap()
        expectPage("Record detail preview", in: app)
        XCTAssertFalse(app.staticTexts["fixture.banner"].exists)
        app.buttons["dev02.route.imagePreview"].tap()
        expectPage("Full-screen preview", in: app)
        XCTAssertFalse(app.buttons["tab.home"].exists)
        attachScreenshot("DEV02-Fullscreen")
        app.buttons["modal.close"].tap()
        expectPage("Record detail preview", in: app)
        XCTAssertFalse(app.staticTexts["fixture.banner"].exists)
        app.buttons["page.back"].tap()
        XCTAssertTrue(app.staticTexts["fixture.banner"].waitForExistence(timeout: 5))
        app.buttons["tab.sky"].tap()
        expectPage("Sky search preview", in: app)
        XCTAssertEqual(search.value as? String, "M31")
        XCTAssertTrue(app.buttons["dev02.filter"].isSelected)
        app.buttons["tab.encyclopedia"].tap()
        app.buttons["dev02.route.catalogObject"].tap()
        app.buttons["dev02.route.guidance"].tap()
        expectPage("Direction guidance preview", in: app)
        app.buttons["tab.encyclopedia"].tap()
        expectPage("Catalog object preview", in: app)
        app.buttons["dev02.route.relatedObjects"].tap()
        expectPage("Related objects preview", in: app)
        app.buttons["dev02.root"].tap()
        expectPage("Catalog", in: app)
    }

    @MainActor
    func testNavigationRelaunchRestoresSettingsScrollAndLocaleState() {
        let app = newApp(persistent: true)
        app.launchArguments = ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"]
        app.launch()
        let settings = app.buttons["home.settings"]
        settings.tap()
        app.buttons["locale.ko"].tap()
        expectPage("설정", in: app)
        attachScreenshot("DEV02-Settings-Korean-AXXXL")
        app.buttons["locale.en"].tap()
        expectPage("Settings", in: app)
        let page = app.scrollViews["page.content"]
        let power = app.buttons["theme.powerSaving"]
        reveal(power, in: page)
        power.tap()
        XCTAssertTrue(power.isSelected)
        attachScreenshot("DEV02-Settings-Power")
        XCUIDevice.shared.press(.home)
        app.activate()
        XCTAssertTrue(power.isHittable)
        XCTAssertTrue(power.isSelected)
        app.terminate()
        app.launch()
        XCTAssertTrue(app.buttons["tab.home"].isSelected)
        XCTAssertTrue(power.waitForExistence(timeout: 5))
        XCTAssertTrue(power.isSelected)
        XCTAssertTrue(power.isHittable)
        attachScreenshot("DEV02-Settings-Relaunch")
        let standard = app.buttons["theme.standard"]
        if !standard.isHittable { page.swipeDown() }
        reveal(standard, in: page)
        standard.tap()
        for _ in 0..<5 where !app.buttons["locale.ja"].isHittable { page.swipeDown() }
        app.buttons["locale.ja"].tap()
        expectPage("設定", in: app)
    }

    @MainActor
    func testNavigationRejectsInvalidAndPreviewOnlyRelaunchState() {
        let app = newApp(persistent: true)
        app.launchArguments = ["-starry.locale", "en", "--dev02-routes"]
        app.launch()
        app.buttons["tab.capture"].tap()
        app.buttons["dev02.route.captureSettings"].tap()
        expectPage("Capture settings preview", in: app)
        app.terminate()
        app.launchArguments = ["-starry.locale", "en"]
        app.launch()
        expectPage("Capture", in: app)
        XCTAssertTrue(app.buttons["tab.capture"].isSelected)
        XCTAssertFalse(app.buttons["page.back"].exists)
        XCTAssertFalse(app.buttons["dev02.route.captureSettings"].exists)
        app.terminate()
        app.launchEnvironment["STARRY_NAVIGATION_TEST_SEED"] = "damaged"
        app.launch()
        XCTAssertTrue(app.staticTexts["home.productHeading"].exists)
        XCTAssertTrue(app.buttons["tab.home"].isSelected)
    }

    @MainActor
    func testNavigationProtectsActiveAndUnsavedWork() {
        let app = newApp()
        app.launchArguments = ["-starry.locale", "en", "--dev02-routes", "--dev01-banner"]
        app.launch()
        app.buttons["tab.capture"].tap()
        app.buttons["dev02.route.captureSettings"].tap()
        expectPage("Capture settings preview", in: app)
        app.buttons["dev02.activeWork"].tap()
        app.buttons["tab.encyclopedia"].tap()
        let notice = app.alerts["Work in progress"]
        XCTAssertTrue(notice.waitForExistence(timeout: 5))
        XCTAssertFalse(app.staticTexts["fixture.banner"].exists)
        notice.buttons["Close"].tap()
        expectPage("Capture settings preview", in: app)
        app.buttons["dev02.endWork"].tap()
        app.buttons["dev02.unsavedWork"].tap()
        app.buttons["page.back"].tap()
        XCTAssertTrue(notice.waitForExistence(timeout: 5))
        notice.buttons["Stay here"].tap()
        expectPage("Capture settings preview", in: app)
        app.buttons["tab.records"].tap()
        XCTAssertTrue(notice.waitForExistence(timeout: 5))
        notice.buttons["Finish safely and leave"].tap()
        expectPage("Records", in: app)
        XCTAssertTrue(app.staticTexts["fixture.banner"].waitForExistence(timeout: 5))
        app.buttons["tab.capture"].tap()
        expectPage("Capture settings preview", in: app)
    }

    @MainActor
    func testNavigationRTLBackAndNightBannerSuppression() {
        let app = newApp()
        app.launchArguments = ["-starry.locale", "en", "--dev02-routes", "--dev02-rtl", "--dev01-banner"]
        app.launch()
        XCTAssertTrue(app.staticTexts["fixture.banner"].waitForExistence(timeout: 5))
        app.buttons["home.settings"].tap()
        expectPage("Settings", in: app)
        let back = app.buttons["page.back"]
        XCTAssertEqual(back.label, "Back")
        XCTAssertGreaterThan(back.frame.midX, heading("Settings", in: app).frame.midX)
        let page = app.scrollViews["page.content"]
        let night = app.buttons["theme.nightRed"]
        reveal(night, in: page)
        night.tap()
        XCTAssertTrue(night.isSelected)
        attachScreenshot("DEV02-Settings-Night-RTL")
        app.buttons["tab.records"].tap()
        expectPage("Records", in: app)
        XCTAssertFalse(app.staticTexts["fixture.banner"].exists)
        app.buttons["tab.home"].tap()
        expectPage("Settings", in: app)
        let power = app.buttons["theme.powerSaving"]
        reveal(power, in: page)
        power.tap()
        app.buttons["tab.records"].tap()
        expectPage("Records", in: app)
        XCTAssertFalse(app.staticTexts["fixture.banner"].exists)
        app.buttons["tab.home"].tap()
        let standard = app.buttons["theme.standard"]
        if !standard.isHittable { page.swipeDown() }
        reveal(standard, in: page)
        standard.tap()
        if !back.isHittable { page.swipeDown() }
        back.tap()
        XCTAssertTrue(app.staticTexts["fixture.banner"].waitForExistence(timeout: 5))
    }

    @MainActor
    func testDEV03LanguageSearchSwitchAndRelaunchKeepNavigation() {
        let app = newApp(persistent: true)
        app.launchArguments = ["--dev02-routes", "--dev02-offline", "--dev01-banner"]
        app.launch()
        app.buttons["tab.sky"].tap()
        app.buttons["dev02.route.skySearch"].tap()
        expectPage("Sky search preview", in: app)
        app.buttons["tab.home"].tap()
        app.buttons["home.settings"].tap()
        let page = app.scrollViews["page.content"]
        let english = app.buttons["locale.en"]
        reveal(english, in: page)
        english.tap()
        expectPage("Settings", in: app)
        app.buttons["language.open"].tap()
        expectPage("Display Language", in: app)
        XCTAssertFalse(app.staticTexts["fixture.banner"].exists)
        XCTAssertEqual(app.scrollViews.matching(identifier: "page.content").count, 1)
        XCTAssertTrue(app.buttons["language.option.en"].isSelected)
        attachScreenshot("DEV03-Language-Installed")

        let search = app.textFields["language.search"]
        search.tap()
        search.typeText("korean\n")
        let result = app.buttons["language.option.ko"]
        XCTAssertTrue(result.waitForExistence(timeout: 5))
        XCTAssertEqual(app.staticTexts["language.count"].label, "1 language")
        XCTAssertFalse(app.buttons["language.option.en"].exists)
        result.tap()
        expectPage("표시 언어", in: app)
        XCTAssertTrue(result.isSelected)
        app.buttons["tab.sky"].tap()
        expectPage("Sky search preview", in: app)
        app.buttons["tab.home"].tap()
        expectPage("표시 언어", in: app)
        app.terminate()
        app.launch()
        expectPage("표시 언어", in: app)
        XCTAssertTrue(app.buttons["language.option.ko"].exists)
        attachScreenshot("DEV03-Language-Relaunched")
        app.buttons["page.back"].tap()
        expectPage("설정", in: app)
        attachScreenshot("DEV03-Settings-After-Switch")
        let japanese = app.buttons["locale.ja"]
        reveal(japanese, in: page)
        japanese.tap()
    }

    @MainActor
    func testDEV03ArabicDraftMirrorsControlsAndIsAbsentFromInstalledPicker() {
        let app = newApp()
        app.launchArguments = ["--dev03-language-preview", "ar"]
        app.launch()
        XCTAssertEqual(app.buttons["tab.sky"].label, "خريطة السماء")
        XCTAssertGreaterThan(app.buttons["tab.home"].frame.midX, app.buttons["tab.records"].frame.midX)
        attachScreenshot("DEV03-Arabic-Home-Debug")
        app.buttons["home.settings"].tap()
        expectPage("الإعدادات", in: app)
        app.buttons["language.open"].tap()
        expectPage("لغة العرض", in: app)
        XCTAssertGreaterThan(app.buttons["page.back"].frame.midX, heading("لغة العرض", in: app).frame.midX)
        let search = app.textFields["language.search"]
        XCTAssertTrue(search.exists)
        attachScreenshot("DEV03-Arabic-Picker-Debug")
        search.tap()
        search.typeText("arabic\n")
        XCTAssertTrue(app.staticTexts["language.empty"].waitForExistence(timeout: 5))
        XCTAssertFalse(app.buttons["language.option.ar"].exists)
    }

    @MainActor
    func testDEV03LongAndMixedScriptDraftsAtLargeTextSize() {
        let drafts = [("de", "Sternkarte"), ("hi", "आकाश मानचित्र"), ("bn", "আকাশের মানচিত্র"),
                      ("th", "แผนที่ท้องฟ้า"), ("he", "מפת השמיים"), ("fa", "نقشهٔ آسمان")]
        for (tag, sky) in drafts {
            let app = newApp()
            app.launchArguments = ["--dev03-language-preview", tag, "-UIPreferredContentSizeCategoryName",
                                   "UICTContentSizeCategoryAccessibilityXXXL"]
            app.launch()
            XCTAssertEqual(app.buttons["tab.sky"].label, sky)
            XCTAssertTrue(app.buttons["home.settings"].isHittable)
            attachScreenshot("DEV03-Draft-\(tag)-AXXXL")
            if tag == "de" {
                app.buttons["home.settings"].tap()
                expectPage("Einstellungen", in: app)
                let open = app.buttons["language.open"]
                let page = app.scrollViews["page.content"]
                reveal(open, in: page)
                XCTAssertTrue(open.label.contains("Alle verfügbaren Anzeigesprachen durchsuchen"))
                open.tap()
                expectPage("Anzeigesprache", in: app)
                attachScreenshot("DEV03-Draft-Long-Picker-AXXXL")
            }
            app.terminate()
        }
    }

    @MainActor
    private func heading(_ title: String, in app: XCUIApplication) -> XCUIElement {
        app.staticTexts.matching(NSPredicate(format: "identifier == %@ AND label == %@", "page.heading", title)).firstMatch
    }

    @MainActor
    private func expectPage(_ title: String, in app: XCUIApplication,
                            file: StaticString = #filePath, line: UInt = #line) {
        XCTAssertTrue(heading(title, in: app).waitForExistence(timeout: 8), title, file: file, line: line)
    }
}

extension ShellTests {
    @MainActor
    func testDEV08SearchMapBackAndFavoriteReopen() {
        let app = newApp()
        app.launchEnvironment["STARRY_SEARCH_TEST_KEY"] = UUID().uuidString
        app.launchArguments = ["-starry.locale", "en", "--dev07-sky-preview", "--dev01-banner", "--dev02-offline"]
        app.launch()
        app.buttons["tab.sky"].tap()
        app.buttons["search.open.skySearch"].tap()
        let query = app.textFields["search.query"]
        XCTAssertTrue(query.waitForExistence(timeout: 8))
        query.tap()
        query.typeText("Saturn\n")
        let saturn = app.buttons["search.result.solar:saturn"]
        XCTAssertTrue(saturn.waitForExistence(timeout: 8))
        XCTAssertTrue(app.descendants(matching: .any)["search.unavailable"].firstMatch.exists)
        XCTAssertFalse(app.staticTexts["fixture.banner"].exists)
        attachScreenshot("DEV08-Search-Offline")

        let favorite = app.buttons["search.favorite.solar:saturn"]
        favorite.tap()
        let saved = XCTNSPredicateExpectation(predicate: NSPredicate(format: "value == %@", "Saved"), object: favorite)
        XCTAssertEqual(XCTWaiter.wait(for: [saved], timeout: 8), .completed)
        saturn.tap()
        let selection = app.descendants(matching: .any)["sky.selection"].firstMatch
        XCTAssertTrue(selection.waitForExistence(timeout: 8))
        XCTAssertTrue(app.descendants(matching: .any)["sky.map"].firstMatch.exists)
        XCTAssertTrue(app.buttons["search.favorite.solar:saturn"].label.hasPrefix("Remove from favorites"))
        attachScreenshot("DEV08-Focused-Map")
        app.buttons["page.back"].tap()
        XCTAssertTrue(saturn.waitForExistence(timeout: 8))
        XCTAssertEqual(query.value as? String, "Saturn")

        app.terminate()
        // A different app language must resolve the same stored ID.
        app.launchArguments = ["-starry.locale", "ko", "--dev07-sky-preview"]
        app.launch()
        app.buttons["tab.encyclopedia"].tap()
        app.buttons["search.open.favorites"].tap()
        XCTAssertTrue(saturn.waitForExistence(timeout: 8))
        XCTAssertTrue(saturn.label.contains("토성"))
        XCTAssertFalse(app.staticTexts["fixture.banner"].exists)
        attachScreenshot("DEV08-Favorites-Korean")
        favorite.tap()
        XCTAssertTrue(app.staticTexts["즐겨찾기가 비어 있습니다"].waitForExistence(timeout: 8))
    }

    @MainActor
    func testDEV08NarrowAccessibilitySunAndMissingObserver() {
        let app = newApp()
        app.launchEnvironment["STARRY_SEARCH_TEST_KEY"] = UUID().uuidString
        app.launchArguments = ["-starry.locale", "en", "-starry.design.theme", "nightRed",
                               "-starry.design.gloves", "YES", "--dev01-banner", "--dev08-rtl",
                               "-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"]
        app.launch()
        app.buttons["tab.sky"].tap()
        app.buttons["search.open.skySearch"].tap()
        let query = app.textFields["search.query"]
        XCTAssertTrue(query.waitForExistence(timeout: 8))
        query.tap()
        query.typeText("Sun\n")
        let scroll = app.scrollViews["page.content"]
        let sun = app.buttons["search.result.solar:sun"]
        XCTAssertEqual(query.value as? String, "Sun")
        // At XXXL on a compact screen SwiftUI materializes the row when it enters the viewport.
        reveal(sun, in: scroll)
        XCTAssertTrue(sun.waitForExistence(timeout: 8))
        XCTAssertGreaterThanOrEqual(sun.frame.height, 56)
        XCTAssertFalse(app.staticTexts["fixture.banner"].exists)
        attachScreenshot("DEV08-Search-Night-RTL-XXXL")
        sun.tap()
        let warning = app.descendants(matching: .any)["search.sunWarning"].firstMatch
        XCTAssertTrue(warning.waitForExistence(timeout: 8))
        XCTAssertTrue(warning.label.contains("solar filter"))
        reveal(warning, in: scroll, skyMargin: true)
        attachScreenshot("DEV08-Solar-Warning")
        XCTAssertTrue(app.staticTexts["sky.context"].exists)
        XCTAssertFalse(app.descendants(matching: .any)["sky.selection"].firstMatch.exists)
    }

    @MainActor
    func testDEV08FiltersResetAndStoreFailureKeepCommittedState() {
        let app = newApp()
        app.launchEnvironment["STARRY_SEARCH_TEST_KEY"] = UUID().uuidString
        app.launchArguments = ["-starry.locale", "en", "-starry.design.theme", "powerSaving",
                               "--dev08-favorite-error", "--dev01-banner"]
        app.launch()
        app.buttons["tab.encyclopedia"].tap()
        app.buttons["search.open.catalogSearch"].tap()
        let query = app.textFields["search.query"]
        XCTAssertTrue(query.waitForExistence(timeout: 8))
        let filter = app.buttons["search.category"]
        filter.tap()
        app.buttons["Solar System"].tap()
        query.tap()
        query.typeText("nonesuch\n")
        XCTAssertTrue(app.descendants(matching: .any)["search.empty"].firstMatch.waitForExistence(timeout: 8))
        XCTAssertFalse(app.descendants(matching: .any)["search.unavailable"].firstMatch.exists)
        app.buttons["search.clear"].tap()
        query.tap()
        query.typeText("Mars\n")

        let favorite = app.buttons["search.favorite.solar:mars"]
        XCTAssertTrue(favorite.waitForExistence(timeout: 8))
        favorite.tap()
        XCTAssertTrue(app.alerts.firstMatch.waitForExistence(timeout: 8))
        app.alerts.firstMatch.buttons.firstMatch.tap()
        XCTAssertEqual(favorite.value as? String, "Not saved")
        XCTAssertFalse(app.staticTexts["fixture.banner"].exists)
        app.buttons["tab.sky"].tap()
        app.buttons["tab.encyclopedia"].tap()
        XCTAssertTrue(query.waitForExistence(timeout: 8))
        XCTAssertEqual(query.value as? String, "Mars")
        XCTAssertEqual(filter.value as? String, "Solar System")
        attachScreenshot("DEV08-Catalog-Power-Saving")
    }
}
