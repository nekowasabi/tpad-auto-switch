import XCTest
@testable import tpad_auto_switch

final class PeerTests: XCTestCase {
    func testRequestIsAcceptedOnlyFromAnotherMacForTheSameDevice() {
        for kind in Peer.Request.allCases {
            let text = Peer.message(kind, "aa:bb:cc:dd:ee:ff", from: "work.local")
            XCTAssertEqual(Peer.request(in: text, for: "AA-BB-CC-DD-EE-FF", at: "private.local"), kind)
            XCTAssertNil(Peer.request(in: text, for: "AA-BB-CC-DD-EE-FF", at: "work.local"))
            XCTAssertNil(Peer.request(in: text, for: "AA-BB-CC-DD-EE-00", at: "private.local"))
        }
        XCTAssertNil(Peer.request(in: "hello", for: "AA-BB-CC-DD-EE-FF", at: "private.local"))
    }
}
