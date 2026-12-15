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

func switchTrackpad(_ trackpad: Trackpad, device: String, daemonRunning: Bool) throws {
    guard daemonRunning else { throw AppError("デーモンが動いていません。先に start を実行してください") }
    let wasConnected = trackpad.connected
    if !wasConnected {
        do {
            try Peer.ask(.release, of: device)
        } catch {
            FileHandle.standardError.write(Data("tpad-auto-switch: \(error.localizedDescription)\n".utf8))
        }
    }
    DistributedNotificationCenter.default().postNotificationName(switchNotification, object: nil, deliverImmediately: true)
    // an attempt already running can take ~25 s to fail, then the next tick tries again
    guard waitFor(trackpad, connected: !wasConnected, seconds: 45) else {
        throw AppError(wasConnected
            ? "デーモンが手放しませんでした。ログ（make log）を確かめてください"
            : trackpad.paired
            ? "つなげませんでした。この Mac に古い鍵が残っている可能性があります。トラックパッドの電源が入っていて、ほかの Mac も手放しているなら、システム設定の Bluetooth でこのトラックパッドの登録を解除し、もう一度 switch を実行してください"
            : "つなげませんでした。つないでいる Mac が同じネットワークにいないなら、その Mac で switch を実行してください")
    }
    print(wasConnected
        ? "手放しました。次のロック解除かスリープ復帰まで、この Mac はつなぎ直しません"
        : "この Mac につなぎました")
}

// Private libsystem call (used by LLDB and Chromium); no public API disclaims responsibility.
@_silgen_name("responsibility_spawnattrs_setdisclaim")
func responsibilitySpawnattrsSetdisclaim(_ attr: UnsafeMutablePointer<posix_spawnattr_t?>, _ disclaim: Int32) -> Int32

let disclaimedKey = "TPAD_AUTO_SWITCH_DISCLAIMED"

/// Run from a terminal, TCC checks the terminal's Info.plist for the Bluetooth usage description and aborts us.
/// Respawning with responsibility disclaimed makes TCC use the Info.plist embedded in this binary.
func respawnDisclaimed() throws -> Never {
    guard let path = Bundle.main.executablePath else { throw AppError("実行ファイルの場所を取得できません") }
    var attr: posix_spawnattr_t?
    posix_spawnattr_init(&attr)
    defer { posix_spawnattr_destroy(&attr) }
    _ = responsibilitySpawnattrsSetdisclaim(&attr, 1)
    setenv(disclaimedKey, "1", 1)
    var pid = pid_t()
    let code = posix_spawn(&pid, path, nil, &attr, CommandLine.unsafeArgv, environ)
    guard code == 0 else { throw AppError("再起動に失敗しました（posix_spawn \(code)）") }
    var status: Int32 = 0
    while waitpid(pid, &status, 0) == -1 && errno == EINTR {}
    let signal = status & 0x7f
    exit(signal == 0 ? (status >> 8) & 0xff : 128 + signal)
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

    if command != .daemon && ProcessInfo.processInfo.environment[disclaimedKey] == nil { try respawnDisclaimed() }
    let trackpad = try Trackpad(config.device)
    switch command {
    case .daemon: return Daemon(trackpad, device: config.device).run(interval: config.retryIntervalSeconds)
    case .switch: try switchTrackpad(trackpad, device: config.device, daemonRunning: agent.running)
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
