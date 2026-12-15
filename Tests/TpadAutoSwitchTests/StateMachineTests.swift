import XCTest
@testable import tpad_auto_switch

// One test per row of VERIFICATION.md. Each action the machine returns is followed by the
// completion event the daemon would feed back (connected or disconnected), so the sequences
// match what a real Mac sees.
final class StateMachineTests: XCTestCase {
    private func run(_ m: inout StateMachine, _ steps: [(StateMachine.Event, StateMachine.Action)],
                     file: StaticString = #filePath, line: UInt = #line) {
        for (i, (event, want)) in steps.enumerated() {
            XCTAssertEqual(m.handle(event), want, "step \(i + 1) \(event)", file: file, line: line)
        }
    }

    // Row 初期状態 / OnlyActiveStarts
    func testInitiallyLocked() {
        var m = StateMachine()
        run(&m, [(.retryTick, .none), (.disconnected, .none), (.didWake, .none), (.retryTick, .none)])
    }

    // Row 解除で取得 / SoloProgress
    func testUnlockConnects() {
        var m = StateMachine()
        run(&m, [(.unlock, .connect), (.connected, .none), (.retryTick, .none)])
    }

    // Row 先客と排他性 / Exclusive, NoSteal: once connected, ticks and repeated unlocks do nothing.
    func testConnectedDoesNotRetry() {
        var m = StateMachine()
        run(&m, [(.unlock, .connect), (.connected, .none),
                 (.retryTick, .none), (.unlock, .none), (.didWake, .none), (.retryTick, .none)])
    }

    // Row タイムアウト後の再試行 / SoloProgress, SingleFlight
    func testTimeoutRetriesOnTick() {
        var m = StateMachine()
        run(&m, [(.unlock, .connect), (.disconnected, .none),
                 (.retryTick, .connect), (.disconnected, .none),
                 (.retryTick, .connect), (.connected, .none), (.retryTick, .none)])
    }

    // Row ロック中に求められて手放す / EventuallyRelease, SoloProgress: keep it while locked, hand over when a Mac in use asks.
    func testLockedMacHandsOverOnlyWhenAsked() {
        var m = StateMachine()
        run(&m, [(.unlock, .connect), (.connected, .none), (.handOverIfIdle, .none),
                 (.lock, .none), (.retryTick, .none),
                 (.handOverIfIdle, .release), (.disconnected, .none), (.retryTick, .none), (.handOverIfIdle, .none),
                 (.unlock, .connect), (.connected, .none)])
        var asleep = StateMachine()
        run(&asleep, [(.unlock, .connect), (.connected, .none), (.willSleep, .none), (.handOverIfIdle, .release)])
        var waiting = StateMachine()
        run(&waiting, [(.handOverIfIdle, .none), (.retryTick, .none)])
    }

    // Row 睡眠と復帰 / NoSteal, SoloProgress: the key stays, so waking up reconnects without pairing.
    func testSleepKeepsAndWakeReconnects() {
        var kept = StateMachine()
        run(&kept, [(.unlock, .connect), (.connected, .none), (.willSleep, .none), (.lock, .none),
                    (.didWake, .none), (.unlock, .none)])
        var lost = StateMachine()
        run(&lost, [(.unlock, .connect), (.connected, .none), (.willSleep, .none), (.disconnected, .none),
                    (.retryTick, .none), (.didWake, .connect), (.connected, .none)])
    }

    // Row ロックしたまま復帰 / OnlyActiveStarts
    func testWakeWhileLockedDoesNotConnect() {
        var m = StateMachine()
        run(&m, [(.unlock, .connect), (.lock, .none), (.disconnected, .none),
                 (.willSleep, .none), (.didWake, .none), (.retryTick, .none)])
    }

    // Row 睡眠中の解除 / OnlyActiveStarts: unlock and wake arrive in either order; connect only after both.
    func testUnlockWhileAsleepWaitsForWake() {
        var m = StateMachine()
        run(&m, [(.willSleep, .none), (.unlock, .none), (.retryTick, .none), (.didWake, .connect)])
    }

    // Row 接続中の重複通知 / SingleFlight: no second attempt while one is in flight.
    func testNoOverlappingConnect() {
        var m = StateMachine()
        run(&m, [(.unlock, .connect), (.retryTick, .none), (.unlock, .none), (.didWake, .none),
                 (.disconnected, .none), (.retryTick, .connect)])
    }

    // Row 遅れて成功 / NoSteal, SoloProgress: a connection that completes after the lock is kept until asked for.
    func testLateConnectionIsKeptUntilAsked() {
        var m = StateMachine()
        run(&m, [(.unlock, .connect), (.lock, .none), (.connected, .none), (.retryTick, .none),
                 (.handOverIfIdle, .release), (.disconnected, .none)])
    }

    // Row 切断中の解除 / SoloProgress: wait for the release to finish, then reconnect.
    func testUnlockDuringRelease() {
        var m = StateMachine()
        run(&m, [(.unlock, .connect), (.connected, .none), (.lock, .none), (.handOverIfIdle, .release),
                 (.unlock, .none), (.retryTick, .none), (.disconnected, .connect), (.connected, .none)])
    }

    // Row 外部切断 / SoloProgress: link loss in use waits for the next tick, locked Mac never retries.
    func testDisconnectedRetries() {
        var inUse = StateMachine()
        run(&inUse, [(.unlock, .connect), (.connected, .none),
                     (.disconnected, .none), (.retryTick, .connect), (.connected, .none)])
        var locked = StateMachine()
        run(&locked, [(.unlock, .connect), (.connected, .none), (.lock, .none), (.disconnected, .none),
                      (.retryTick, .none)])
        // The daemon learns about link loss by reading the real connection on its next tick.
        var observed = StateMachine()
        run(&observed, [(.unlock, .connect), (.connected, .none)])
        XCTAssertEqual(observed.handle(.retryTick, observedConnection: false), .connect)
    }

    // Row 手放したあとの自発的な再接続 / YieldReleases: the trackpad coming back on its own is handed back.
    func testSpontaneousReconnectAfterHandOverIsReleased() {
        var m = StateMachine()
        run(&m, [(.unlock, .connect), (.connected, .none), (.toggle, .release), (.disconnected, .none)])
        XCTAssertEqual(m.handle(.retryTick, observedConnection: true), .release)
    }

    // Row switch で手放す / YieldReleases, YieldNoRetake: hand over, then stay off until the next unlock or wake.
    func testToggleWhileConnectedHandsOver() {
        var m = StateMachine()
        run(&m, [(.unlock, .connect), (.connected, .none),
                 (.toggle, .release), (.disconnected, .none), (.retryTick, .none), (.retryTick, .none),
                 (.lock, .none), (.unlock, .connect), (.connected, .none)])
        var wake = StateMachine()
        run(&wake, [(.unlock, .connect), (.connected, .none), (.toggle, .release), (.disconnected, .none),
                    (.willSleep, .none), (.didWake, .connect)])
    }

    // Row switch で取りに行く / SoloProgress: an unconnected Mac in use tries at once instead of waiting a tick.
    func testToggleWhileDisconnectedConnectsNow() {
        var m = StateMachine()
        run(&m, [(.unlock, .connect), (.disconnected, .none), (.toggle, .connect), (.connected, .none)])
        // switch on the Mac that handed over takes the trackpad back without an unlock.
        var back = StateMachine()
        run(&back, [(.unlock, .connect), (.connected, .none), (.toggle, .release), (.disconnected, .none),
                    (.toggle, .connect), (.connected, .none)])
        // While locked, switch does nothing.
        var locked = StateMachine()
        run(&locked, [(.toggle, .none), (.retryTick, .none)])
    }

    // Row 別の Mac の switch で手放す / YieldReleases, YieldNoRetake: a holder hands over; a non-holder ignores it.
    func testHandOverReleasesOnlyWhenConnected() {
        var holder = StateMachine()
        run(&holder, [(.unlock, .connect), (.connected, .none),
                      (.handOver, .release), (.disconnected, .none), (.retryTick, .none),
                      (.unlock, .connect), (.connected, .none)])
        var waiting = StateMachine()
        run(&waiting, [(.unlock, .connect), (.disconnected, .none), (.handOver, .none), (.retryTick, .connect)])
    }

    // A release whose closeConnection did not take is retried on the next tick.
    func testFailedReleaseRetriesOnTick() {
        var m = StateMachine()
        run(&m, [(.unlock, .connect), (.connected, .none), (.toggle, .release), (.connected, .none)])
        XCTAssertEqual(m.handle(.retryTick, observedConnection: true), .release)
    }
}
