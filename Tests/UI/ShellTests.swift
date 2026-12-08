import XCTest

final class ShellTests: XCTestCase {
    @MainActor
    func testJapaneseDefaultAndFiveNativeTabs() {
        let app = XCUIApplication()
        // An invalid stored value exercises the same fallback as a clean install.
        app.launchArguments = ["-AppleLanguages", "(en)", "-starry.locale", "invalid"]
        app.launch()
        XCTAssertTrue(app.navigationBars["星空観測"].exists)
        XCTAssertEqual(app.tabBars.buttons.count, 5)
        for tab in ["星図", "撮影", "図鑑", "記録"] {
            app.tabBars.buttons[tab].tap()
            XCTAssertTrue(app.navigationBars[tab].exists)
            XCTAssertTrue(app.staticTexts["shell.status"].exists)
        }
        app.tabBars.buttons["ホーム"].tap()
        XCTAssertTrue(app.navigationBars["星空観測"].exists)
        attachScreenshot("Home-Japanese")
    }

    @MainActor
    func testPriorityLocaleResourcesAndSettings() {
        let titles = [
            ("ko", "별 지도", "설정"), ("en", "Sky Map", "Settings"),
            ("zh-Hans", "星图", "设置"), ("zh-Hant", "星圖", "設定")
        ]
        for (locale, sky, settings) in titles {
            let app = XCUIApplication()
            app.launchArguments = ["-starry.locale", locale, "-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"]
            app.launch()
            XCTAssertTrue(app.tabBars.buttons[sky].exists, locale)
            XCTAssertEqual(app.staticTexts["home.productHeading"].label, "Starry Observation", locale)
            if locale == "ko" { attachScreenshot("Home-\(locale)-AXXXL") }
            app.buttons["home.settings"].tap()
            XCTAssertTrue(app.navigationBars[settings].exists, locale)
            attachScreenshot("Settings-\(locale)-AXXXL")
            app.terminate()
        }
    }

    @MainActor
    func testLanguageSwitchAndPersistence() {
        let app = XCUIApplication()
        app.launch()
        app.buttons["home.settings"].tap()
        app.buttons["locale.en"].tap()
        XCTAssertTrue(app.navigationBars["Settings"].exists)
        app.terminate()
        app.launch()
        XCTAssertTrue(app.tabBars.buttons["Sky Map"].exists)
        app.buttons["home.settings"].tap()
        app.buttons["locale.ja"].tap()
        XCTAssertTrue(app.navigationBars["設定"].exists)
    }

    #if targetEnvironment(simulator)
    @MainActor
    func testCameraDiagnosticReportsNoPhysicalCameraInSimulator() {
        let app = XCUIApplication()
        app.launchArguments = ["--camera-probe-report"]
        app.launch()
        XCTAssertTrue(app.navigationBars["Camera probe"].exists)
        XCTAssertTrue(app.staticTexts["No physical camera available."].exists)
        XCTAssertFalse(app.buttons["Capture one test image"].exists)
    }
    #endif

    @MainActor
    private func attachScreenshot(_ name: String) {
        let attachment = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }
}
