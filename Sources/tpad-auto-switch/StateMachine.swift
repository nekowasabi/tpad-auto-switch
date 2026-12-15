struct StateMachine {
    enum Event {
        case lock, unlock, willSleep, didWake, retryTick, connected, disconnected
        /// The user ran `switch`: hand the trackpad over if this Mac holds it, otherwise take it now.
        case toggle
        /// Another Mac on the LAN ran `switch`: hand the trackpad over if this Mac holds it, otherwise ignore.
        case handOver
    }

    enum Action {
        case connect, release, none
    }

    private(set) var locked = true
    private(set) var sleeping = false
    private(set) var connected = false
    /// Set when `toggle` hands the trackpad over; cleared by the next unlock or wake, the same moments that mean "this Mac is in use again".
    private(set) var yielded = false
    private(set) var pending = Action.none

    mutating func handle(_ event: Event, observedConnection: Bool? = nil) -> Action {
        if let observedConnection { connected = observedConnection }
        switch event {
        case .lock: locked = true
        case .unlock: locked = false; yielded = false
        case .willSleep: sleeping = true
        case .didWake: sleeping = false; yielded = false
        case .retryTick: break
        case .toggle: yielded = connected
        case .handOver:
            guard connected else { return .none }
            yielded = true
        case .connected:
            connected = true
            let failedRelease = pending == .release
            pending = .none
            if failedRelease { return .none }
        case .disconnected:
            connected = false
            let released = pending == .release
            pending = .none
            if !released { return .none }
        }

        guard pending == .none else { return .none }
        if locked || sleeping || yielded {
            pending = connected ? .release : .none
        } else {
            pending = connected ? .none : .connect
        }
        return pending
    }
}
