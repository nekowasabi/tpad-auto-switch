import XCTest
@testable import tpad_auto_switch

final class ConfigTests: XCTestCase {
    func testDeviceOnlyUsesDefaultRetryInterval() throws {
        let c = try Config.parse("device: AA-BB-CC-DD-EE-FF\n")
        XCTAssertEqual(c.device, "AA-BB-CC-DD-EE-FF")
        XCTAssertEqual(c.retryIntervalSeconds, 10)
    }

    func testReadsBothKeysWithCommentsBlankLinesAndQuotes() throws {
        let text = """
        # trackpad
        device: "aa:bb:CC:dd:ee:ff"   # colon form

        retry_interval_seconds: 30
        """
        let c = try Config.parse(text)
        XCTAssertEqual(c.device, "aa:bb:CC:dd:ee:ff")
        XCTAssertEqual(c.retryIntervalSeconds, 30)
    }

    func testRejectsInvalidInput() {
        let cases: [(String, String)] = [
            ("", "device"),
            ("retry_interval_seconds: 10", "device"),
            ("device: AA-BB-CC-DD-EE-FF\nretry: 5", "retry"),
            ("device: AA-BB-CC-DD-EE", "device"),
            ("device: AA-BB:CC-DD-EE-FF", "device"),
            ("device: ", "device"),
            ("device: AA-BB-CC-DD-EE-FF\nretry_interval_seconds: 0", "retry_interval_seconds"),
            ("device: AA-BB-CC-DD-EE-FF\nretry_interval_seconds: -5", "retry_interval_seconds"),
            ("device: AA-BB-CC-DD-EE-FF\nretry_interval_seconds: ten", "retry_interval_seconds"),
            ("device: AA-BB-CC-DD-EE-FF\ndevice: AA-BB-CC-DD-EE-F0", "device"),
            ("device AA-BB-CC-DD-EE-FF", "key: value"),
        ]
        for (text, mention) in cases {
            XCTAssertThrowsError(try Config.parse(text), "accepted: \(text)") { error in
                guard let e = error as? AppError else { return XCTFail("not AppError: \(error)") }
                XCTAssertTrue(e.description.contains(mention), "\(text) -> \(e.description)")
            }
        }
    }
}
