import XCTest
@testable import tpad_auto_switch

final class PeerTests: XCTestCase {
    func testRequestIsAcceptedOnlyFromAnotherMacForTheSameDevice() {
        let request = Peer.message("bc:d0:74:bb:e4:e8", from: "work.local")
        XCTAssertTrue(Peer.isRequest(request, for: "BC-D0-74-BB-E4-E8", at: "private.local"))
        XCTAssertFalse(Peer.isRequest(request, for: "BC-D0-74-BB-E4-E8", at: "work.local"))
        XCTAssertFalse(Peer.isRequest(request, for: "AA-BB-CC-DD-EE-FF", at: "private.local"))
        XCTAssertFalse(Peer.isRequest("hello", for: "BC-D0-74-BB-E4-E8", at: "private.local"))
    }
}
