import AppKit

func screenUnlocked() -> Bool {
    guard let session = CGSessionCopyCurrentDictionary() as? [String: Any],
          session[kCGSessionOnConsoleKey as String] as? Bool == true else { return false }
    return session["CGSSessionScreenIsLocked"] as? Bool != true
}

final class Daemon {
    private let trackpad: Trackpad
    private var machine = StateMachine()
    private let clock = ISO8601DateFormatter()

    init(_ trackpad: Trackpad) {
        self.trackpad = trackpad
        clock.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
    }

    func run(interval: Int, device: String) {
        let screen = DistributedNotificationCenter.default()
        _ = screen.addObserver(forName: .init("com.apple.screenIsLocked"), object: nil, queue: .main) { _ in
            self.receive(.lock)
        }
        _ = screen.addObserver(forName: .init("com.apple.screenIsUnlocked"), object: nil, queue: .main) { _ in
            self.receive(.unlock)
        }
        _ = screen.addObserver(forName: switchNotification, object: nil, queue: .main) { _ in
            self.receive(.toggle)
        }
        let workspace = NSWorkspace.shared.notificationCenter
        _ = workspace.addObserver(forName: NSWorkspace.willSleepNotification, object: nil, queue: .main) { _ in
            self.receive(.willSleep)
        }
        _ = workspace.addObserver(forName: NSWorkspace.didWakeNotification, object: nil, queue: .main) { _ in
            if !screenUnlocked() { self.receive(.lock) }
            self.receive(.didWake)
        }
        _ = Timer.scheduledTimer(withTimeInterval: TimeInterval(interval), repeats: true) { _ in
            self.receive(!self.machine.locked && !screenUnlocked() ? .lock : .retryTick)
        }
        var peer: DispatchSourceRead?
        do {
            peer = try Peer.listen(for: device) { self.receive(.handOver) }
        } catch {
            print("\(clock.string(from: Date())) event=listen result=\(error)")
        }
        receive(screenUnlocked() ? .unlock : .lock)
        RunLoop.main.run()
        _ = peer
    }

    private func log(_ event: String, _ action: StateMachine.Action, _ result: String) {
        print("\(clock.string(from: Date())) event=\(event) action=\(action) result=\(result)")
        fflush(stdout)
    }

    private func receive(_ event: StateMachine.Event) {
        let busy = machine.pending != .none
        let action = machine.handle(event, observedConnection: busy ? nil : trackpad.connected)
        if action != .none {
            perform(action, event: event)
        } else if event != .retryTick {
            log("\(event)", .none, busy ? "busy" : "connected=\(machine.connected)")
        }
    }

    private func perform(_ action: StateMachine.Action, event: StateMachine.Event) {
        log("\(event)", action, "started")
        DispatchQueue.global().async {
            let result: String
            do {
                try self.trackpad.setConnected(action == .connect)
                result = "ok"
            } catch {
                result = "\(error)"
            }
            let connected = self.trackpad.connected
            DispatchQueue.main.async {
                let completion: StateMachine.Event = connected ? .connected : .disconnected
                self.log("\(completion)", action, "\(result) connected=\(connected)")
                let next = self.machine.handle(completion)
                if next != .none { self.perform(next, event: completion) }
            }
        }
    }
}
