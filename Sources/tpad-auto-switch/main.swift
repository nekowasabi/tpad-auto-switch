import Foundation

enum Command: String {
    case daemon, status, start, stop, restart, `switch`
}

/// Posted by `switch`; the daemon hands the trackpad over or takes it, so it never fights the CLI.
let switchNotification = Notification.Name("local.tpad-auto-switch.switch")

func waitFor(_ trackpad: Trackpad, connected target: Bool, seconds: Double) -> Bool {
    let deadline = Date().addingTimeInterval(seconds)
    while trackpad.connected != target && Date() < deadline { Thread.sleep(forTimeInterval: 0.1) }
    return trackpad.connected == target
}

func switchTrackpad(_ trackpad: Trackpad, daemonRunning: Bool) throws {
    guard daemonRunning else { throw AppError("デーモンが動いていません。先に start を実行してください") }
    let wasConnected = trackpad.connected
    DistributedNotificationCenter.default().postNotificationName(switchNotification, object: nil, deliverImmediately: true)
    // connect can take ~15 s to time out when another Mac holds the trackpad
    guard waitFor(trackpad, connected: !wasConnected, seconds: 20) else {
        throw AppError(wasConnected
            ? "デーモンが手放しませんでした。ログ（make log）を確かめてください"
            : "つなげませんでした。ほかの Mac がつないでいるなら、その Mac で switch を実行してください")
    }
    print(wasConnected
        ? "手放しました。次のロック解除かスリープ復帰まで、この Mac はつなぎ直しません"
        : "この Mac につなぎました")
}

func run() throws {
    guard CommandLine.arguments.count == 2, let command = Command(rawValue: CommandLine.arguments[1]) else {
        throw AppError("使い方: tpad-auto-switch start|stop|restart|switch|status|daemon")
    }
    let home = URL(fileURLWithPath: ProcessInfo.processInfo.environment["HOME"] ?? NSHomeDirectory())
    let agent = LaunchAgent(home: home)
    if command == .stop { return try agent.stop() }

    let file = home.appendingPathComponent(".config/tpad-auto-switch/config.yaml")
    let config: Config
    do {
        config = try Config.parse(String(contentsOf: file, encoding: .utf8))
    } catch {
        throw AppError("\(file.path) の読み込みに失敗しました。\(error.localizedDescription)")
    }
    if command == .start { return try agent.start() }
    if command == .restart { try agent.stop(); return try agent.start() }

    let trackpad = try Trackpad(config.device)
    switch command {
    case .daemon: return Daemon(trackpad).run(interval: config.retryIntervalSeconds)
    case .switch: try switchTrackpad(trackpad, daemonRunning: agent.running)
    default: break
    }
    print("device=\(config.device) paired=\(trackpad.paired) connected=\(trackpad.connected) daemon=\(agent.running ? "running" : "stopped")")
}

do {
    try run()
} catch {
    FileHandle.standardError.write(Data("tpad-auto-switch: \(error.localizedDescription)\n".utf8))
    exit(1)
}
