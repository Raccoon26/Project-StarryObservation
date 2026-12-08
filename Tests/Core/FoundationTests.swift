import Foundation
import XCTest
@testable import StarryCore

final class FoundationTests: XCTestCase {
    func testNativeDimensionsAndShortDelivery() throws {
        let small = try XCTUnwrap(ImageDimensions(width: 4_032, height: 3_024))
        let large = try XCTUnwrap(ImageDimensions(width: 8_064, height: 6_048))
        XCTAssertEqual(ImageDimensions.largest(in: [large, small]), large)
        XCTAssertNil(ImageDimensions.largest(in: []))
        XCTAssertNil(ImageDimensions(width: 0, height: 1))
        XCTAssertNil(ImageDimensions(width: Int.max, height: 2))
        XCTAssertFalse(PhotoDelivery(requestedMaximum: large, encodedDimensions: small).matchesRequest)
        XCTAssertTrue(PhotoDelivery(requestedMaximum: large, encodedDimensions: large).matchesRequest)
    }

    func testUnlimitedHasNoRemainingDurationAndTimedStopsAtZero() {
        XCTAssertNil(CaptureDuration.untilStopped.remaining(after: .seconds(86_400 * 10)))
        XCTAssertEqual(CaptureDuration.timed(.seconds(60)).remaining(after: .seconds(15)), .seconds(45))
        XCTAssertEqual(CaptureDuration.timed(.seconds(60)).remaining(after: .seconds(61)), .zero)
        XCTAssertEqual(CaptureDuration.timed(.seconds(60)).remaining(after: .seconds(-1)), .seconds(60))
        XCTAssertEqual(CaptureDuration.timed(.seconds(Int64.min)).remaining(after: .seconds(Int64.max)), .zero)
    }

    func testHorizontalCardinalDirectionsAndWrap() throws {
        let east = try XCTUnwrap(HorizontalCoordinates.geometric(
            rightAscension: .pi / 2, declination: 0, latitude: 0, localSiderealTime: 2 * .pi
        ))
        let west = try XCTUnwrap(HorizontalCoordinates.geometric(
            rightAscension: 0, declination: 0, latitude: 0, localSiderealTime: .pi / 2
        ))
        XCTAssertEqual(try XCTUnwrap(east.azimuth), .pi / 2, accuracy: 1e-14)
        XCTAssertEqual(try XCTUnwrap(west.azimuth), 3 * .pi / 2, accuracy: 1e-14)
        XCTAssertEqual(east.altitude, 0, accuracy: 1e-14)
    }

    func testHorizontalZenithPolarAltitudeAndInvalidInput() throws {
        let zenith = try XCTUnwrap(HorizontalCoordinates.geometric(
            rightAscension: 0, declination: -.pi / 6, latitude: -.pi / 6, localSiderealTime: 0
        ))
        XCTAssertNil(zenith.azimuth)
        XCTAssertEqual(zenith.altitude, .pi / 2, accuracy: 1e-14)
        for direction in [-1.0, 1.0] {
            let pole = try XCTUnwrap(HorizontalCoordinates.geometric(
                rightAscension: 0, declination: .pi / 6, latitude: direction * .pi / 2, localSiderealTime: .pi / 2
            ))
            XCTAssertEqual(pole.altitude, direction * .pi / 6, accuracy: 1e-14)
        }
        XCTAssertNil(HorizontalCoordinates.geometric(
            rightAscension: .infinity, declination: 0, latitude: 0, localSiderealTime: 0
        ))
        XCTAssertNil(HorizontalCoordinates.geometric(
            rightAscension: 0, declination: 0, latitude: .pi, localSiderealTime: 0
        ))
    }

    func testHorizontalNadirAndWholeTurnInvariance() throws {
        let nadir = try XCTUnwrap(HorizontalCoordinates.geometric(
            rightAscension: .pi, declination: 0, latitude: 0, localSiderealTime: 0
        ))
        XCTAssertEqual(nadir.altitude, -.pi / 2, accuracy: 1e-14)
        XCTAssertNil(nadir.azimuth)
        let southernMeridian = try XCTUnwrap(HorizontalCoordinates.geometric(
            rightAscension: -4 * .pi, declination: 0, latitude: -.pi / 3, localSiderealTime: 2 * .pi
        ))
        XCTAssertEqual(southernMeridian.altitude, .pi / 6, accuracy: 1e-14)
        XCTAssertEqual(try XCTUnwrap(southernMeridian.azimuth), 0, accuracy: 1e-14)
    }

    func testBannerFailClosedAndEligibleRoutes() {
        var state = BannerContext()
        XCTAssertFalse(state.mayAccessSDK)
        state.entitlement = .verifiedAdSupported
        state.isOnline = true
        state.hasConsent = true
        state.hasSpace = true
        XCTAssertFalse(state.mayAccessSDK)
        for route in [AdRoute.home, .encyclopediaList, .recordsList] {
            state.route = route
            XCTAssertTrue(state.mayShowBanner(hasFill: true))
            XCTAssertFalse(state.mayShowBanner(hasFill: false))
        }
        let blockers: [(inout BannerContext) -> Void] = [
            { $0.route = .protected }, { $0.entitlement = .unresolved }, { $0.entitlement = .pending },
            { $0.entitlement = .verifiedAdFree }, { $0.isOnline = false }, { $0.hasConsent = false },
            { $0.hasSpace = false }, { $0.isNightRed = true }, { $0.isEducationOrEvent = true },
            { $0.hasProtectedActivity = true }
        ]
        for block in blockers {
            var blocked = state
            block(&blocked)
            XCTAssertFalse(blocked.mayAccessSDK)
            XCTAssertFalse(blocked.mayShowBanner(hasFill: true))
            XCTAssertFalse(blocked.mayShowBanner(hasFill: false))
        }
    }
}
