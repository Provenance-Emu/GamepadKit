@testable import GamepadMapping
import XCTest

final class HomeButtonOverrideTests: XCTestCase {
    private let policy = HomeButtonOverridePromptPolicy(retryInterval: 100)
    private let now = Date(timeIntervalSinceReferenceDate: 1_000)

    private func shouldPrompt(_ status: HomeButtonOverrideStatus, home: Bool = true, never: Bool = false,
                              last: Date? = nil) -> Bool {
        policy.shouldPrompt(status: status, padHasHomeButton: home, neverAsk: never, lastPrompt: last, now: now)
    }

    func testPromptsOnlyWhenTheSettingIsOff() {
        XCTAssertTrue(shouldPrompt(.notEnabled))
        for status in [HomeButtonOverrideStatus.unsupported, .unavailable, .enabled, .unknown] {
            XCTAssertFalse(shouldPrompt(status), "\(status)")
        }
    }

    func testNeedsAHomeButtonAndConsent() {
        XCTAssertFalse(shouldPrompt(.notEnabled, home: false))
        XCTAssertFalse(shouldPrompt(.notEnabled, never: true))
    }

    func testNotNowHoldsForTheRetryInterval() {
        XCTAssertFalse(shouldPrompt(.notEnabled, last: now.addingTimeInterval(-99)))
        XCTAssertTrue(shouldPrompt(.notEnabled, last: now.addingTimeInterval(-100)))
        XCTAssertTrue(shouldPrompt(.notEnabled, last: now.addingTimeInterval(50)), "clock moved backwards")
    }

    func testStoreRoundTripsAndResets() throws {
        let suite = UUID().uuidString
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let store = HomeButtonOverridePromptStore(defaults: defaults)
        XCTAssertFalse(store.neverAsk)
        XCTAssertNil(store.lastPrompt)
        store.neverAsk = true
        store.lastPrompt = now
        XCTAssertTrue(store.neverAsk)
        XCTAssertEqual(store.lastPrompt, now)
        store.reset()
        XCTAssertFalse(store.neverAsk)
        XCTAssertNil(store.lastPrompt)
    }
}
