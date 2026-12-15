import XCTest
@testable import tpad_auto_switch

final class PeerTests: XCTestCase {
    func testRequestIsAcceptedOnlyFromAnotherMacForTheSameDevice() {
        for kind in Peer.Request.allCases {
            let text = Peer.message(kind, "bc:d0:74:bb:e4:e8", from: "work.local")
            XCTAssertEqual(Peer.request(in: text, for: "BC-D0-74-BB-E4-E8", at: "private.local"), kind)
            XCTAssertNil(Peer.request(in: text, for: "BC-D0-74-BB-E4-E8", at: "work.local"))
            XCTAssertNil(Peer.request(in: text, for: "AA-BB-CC-DD-EE-FF", at: "private.local"))
        }
        XCTAssertNil(Peer.request(in: "hello", for: "BC-D0-74-BB-E4-E8", at: "private.local"))
    }
}
