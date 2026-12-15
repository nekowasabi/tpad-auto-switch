import XCTest
@testable import tpad_auto_switch

final class LaunchAgentTests: XCTestCase {
    func testLastResultIsTheLastFinishedAttempt() {
        let failed = "2026-12-15T02:52:53.872Z event=disconnected action=connect result=ペアリング(4) connected=false"
        let log = """
        2026-12-15T02:31:13.155Z event=connected action=connect result=ok connected=true
        \(failed)
        2026-12-15T02:52:55.781Z event=retryTick action=connect result=started
        2026-12-15T02:52:56.000Z event=handOver action=none result=connected=false
        """
        XCTAssertEqual(LaunchAgent.lastResult(in: log), failed)
        XCTAssertEqual(LaunchAgent.lastResult(in: ""), "記録がありません")
    }
}
