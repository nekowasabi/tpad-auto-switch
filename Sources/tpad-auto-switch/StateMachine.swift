struct StateMachine {
    enum Event {
        case lock, unlock, willSleep, didWake, retryTick, connected, disconnected
        /// The user ran `switch`: hand the trackpad over if this Mac holds it, otherwise take it now.
        case toggle
        /// Another Mac on the LAN ran `switch`: hand the trackpad over if this Mac holds it, otherwise ignore.
        case handOver
        /// Another Mac in use wants the trackpad: hand it over only if this Mac holds it and is locked or asleep.
        case handOverIfIdle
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
        case .handOverIfIdle:
            guard connected, locked || sleeping else { return .none }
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
        // A locked or sleeping Mac keeps the trackpad until someone asks: once unpaired and left alone,
        // the trackpad stops answering and needs its power switch.
        if yielded {
            pending = connected ? .release : .none
        } else if !locked && !sleeping {
            pending = connected ? .none : .connect
        }
        return pending
    }
}
