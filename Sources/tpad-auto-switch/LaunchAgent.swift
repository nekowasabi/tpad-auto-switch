import Foundation

struct LaunchAgent {
    private let label = "local.tpad-auto-switch"
    private let domain = "gui/\(getuid())"
    private let plist: URL
    private let log: URL

    init(home: URL) {
        plist = home.appendingPathComponent("Library/LaunchAgents/\(label).plist")
        log = home.appendingPathComponent("Library/Logs/tpad-auto-switch.log")
    }

    @discardableResult
    private func launchctl(_ arguments: [String], quiet: Bool = false) throws -> Int32 {
        let command = Process()
        command.executableURL = URL(fileURLWithPath: "/bin/launchctl")
        command.arguments = arguments
        if quiet {
            command.standardOutput = FileHandle.nullDevice
            command.standardError = FileHandle.nullDevice
        }
        try command.run()
        command.waitUntilExit()
        return command.terminationStatus
    }

    /// The result of the daemon's last finished attempt. The CLI shows this instead of guessing why a switch failed.
    var lastResult: String { Self.lastResult(in: (try? String(contentsOf: log, encoding: .utf8)) ?? "") }

    static func lastResult(in log: String) -> String {
        // only a finished attempt ends in " connected=…"; an ignored event logs "result=connected=…"
        log.split(separator: "\n").last { $0.contains(" connected=") }.map(String.init) ?? "記録がありません"
    }

    var running: Bool { (try? launchctl(["print", "\(domain)/\(label)"], quiet: true)) == 0 }

    /// Refuses to touch a plist at our path that this tool did not write.
    private func ensureOursOrAbsent() throws {
        guard FileManager.default.fileExists(atPath: plist.path) else { return }
        let data = try Data(contentsOf: plist)
        let job = try PropertyListSerialization.propertyList(from: data, format: nil) as? [String: Any]
        guard job?["Label"] as? String == label,
              let arguments = job?["ProgramArguments"] as? [String],
              arguments.count == 2, arguments.last == "daemon",
              job?["StandardOutPath"] as? String == log.path else {
            throw AppError("tpad-auto-switch の登録と一致しないため変更しません \(plist.path)")
        }
    }

    func start() throws {
        if running { return print("すでに動いています（\(label)）") }
        try ensureOursOrAbsent()
        guard let binary = Bundle.main.executableURL?.resolvingSymlinksInPath() else {
            throw AppError("tpad-auto-switch の実行パスを取得できません")
        }
        let job: [String: Any] = [
            "Label": label, "ProgramArguments": [binary.path, "daemon"],
            "RunAtLoad": true, "KeepAlive": true,
            "StandardOutPath": log.path, "StandardErrorPath": log.path
        ]
        let data = try PropertyListSerialization.data(fromPropertyList: job, format: .xml, options: 0)
        for file in [plist, log] {
            try FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
        }
        try data.write(to: plist)
        let status = try launchctl(["bootstrap", domain, plist.path])
        guard status == 0 else {
            try? FileManager.default.removeItem(at: plist)
            throw AppError("launchctl bootstrap が失敗しました (\(status))")
        }
        print("開始しました \(plist.path)")
    }

    func stop() throws {
        let registered = FileManager.default.fileExists(atPath: plist.path)
        if !registered && !running { return print("動いていません（\(label)）") }
        try ensureOursOrAbsent()
        if running {
            let status = try launchctl(["bootout", "\(domain)/\(label)"])
            if status != 0 { print("警告: launchctl bootout が失敗しました (\(status))。plist の削除は続けます") }
        }
        if registered { try FileManager.default.removeItem(at: plist) }
        print("停止しました \(plist.path)")
    }
}
