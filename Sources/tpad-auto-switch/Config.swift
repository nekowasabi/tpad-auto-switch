import Foundation

struct AppError: LocalizedError, CustomStringConvertible {
    let description: String
    var errorDescription: String? { description }

    init(_ message: String) {
        description = message
    }
}

struct Config {
    let device: String
    let retryIntervalSeconds: Int

    static func parse(_ text: String) throws -> Config {
        var device: String?
        var interval: Int?
        for (index, raw) in text.split(omittingEmptySubsequences: false, whereSeparator: \.isNewline).enumerated() {
            let line = raw.prefix { $0 != "#" }.trimmingCharacters(in: .whitespaces)
            if line.isEmpty { continue }
            let row = "\(index + 1)行目"
            guard let colon = line.firstIndex(of: ":") else {
                throw AppError("\(row)は key: value の形式で指定してください")
            }
            let key = line[..<colon].trimmingCharacters(in: .whitespaces)
            var value = line[line.index(after: colon)...].trimmingCharacters(in: .whitespaces)
            if value.count >= 2, value.first == value.last, value.first == "\"" || value.first == "'" {
                value = String(value.dropFirst().dropLast())
            }
            switch key {
            case "device":
                guard device == nil else { throw AppError("\(row)で device が重複しています") }
                let pattern = #"^[0-9a-fA-F]{2}([:-])[0-9a-fA-F]{2}(?:\1[0-9a-fA-F]{2}){4}$"#
                guard value.range(of: pattern, options: .regularExpression) != nil else {
                    throw AppError("\(row)の device は AA-BB-CC-DD-EE-FF または AA:BB:CC:DD:EE:FF 形式で指定してください")
                }
                device = value
            case "retry_interval_seconds":
                guard interval == nil else { throw AppError("\(row)で \(key) が重複しています") }
                guard let seconds = Int(value), seconds > 0 else {
                    throw AppError("\(row)の \(key) は正の整数で指定してください")
                }
                interval = seconds
            default:
                throw AppError("\(row)に未知のキー「\(key)」があります")
            }
        }
        guard let device else { throw AppError("device が必要です") }
        return Config(device: device, retryIntervalSeconds: interval ?? 10)
    }
}
