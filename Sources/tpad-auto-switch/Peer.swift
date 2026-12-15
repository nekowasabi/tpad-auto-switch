import Foundation

/// Macs on the same LAN ask each other to let go of the trackpad with one UDP broadcast.
/// shortcut: no authentication, so anyone on the LAN can make this Mac release; add a shared secret if that matters.
enum Peer {
    enum Request: String, CaseIterable {
        case release
        case releaseIfIdle = "release-if-idle"
    }

    static let port: UInt16 = 47821

    static func message(_ request: Request, _ device: String, from host: String) -> String {
        "tpad-auto-switch \(request.rawValue) \(device.uppercased().replacingOccurrences(of: ":", with: "-")) from \(host)"
    }

    /// A broadcast also comes back to its sender, seconds late at times, so our own must not make us let go.
    static func request(in text: String, for device: String, at host: String) -> Request? {
        Request.allCases.first { text.hasPrefix(message($0, device, from: "")) && text != message($0, device, from: host) }
    }

    private static func hostName() -> String {
        var name = [CChar](repeating: 0, count: 256)
        gethostname(&name, name.count - 1)
        return String(cString: name)
    }

    private static func address() -> sockaddr_in {
        var addr = sockaddr_in()
        addr.sin_len = UInt8(MemoryLayout<sockaddr_in>.size)
        addr.sin_family = sa_family_t(AF_INET)
        addr.sin_port = port.bigEndian
        return addr
    }

    /// Returns after the holder has had time to unpair (about 1 s); pairing earlier is refused.
    static func ask(_ request: Request, of device: String) throws {
        let fd = socket(AF_INET, SOCK_DGRAM, 0)
        guard fd >= 0 else { throw AppError("UDP ソケットを作れません（errno \(errno)）") }
        defer { close(fd) }
        var on: Int32 = 1
        setsockopt(fd, SOL_SOCKET, SO_BROADCAST, &on, socklen_t(MemoryLayout<Int32>.size))
        var addr = address()
        addr.sin_addr.s_addr = INADDR_BROADCAST
        let bytes = Array(message(request, device, from: hostName()).utf8)
        var delivered = false
        var code: Int32 = 0
        // Wi-Fi drops broadcasts, and macOS refuses the first one after each rebuild until it looks up the permission.
        for attempt in 0..<4 {
            if attempt > 0 { Thread.sleep(forTimeInterval: 0.3) }
            let sent = withUnsafePointer(to: &addr) {
                $0.withMemoryRebound(to: sockaddr.self, capacity: 1) {
                    sendto(fd, bytes, bytes.count, 0, $0, socklen_t(MemoryLayout<sockaddr_in>.size))
                }
            }
            if sent == bytes.count { delivered = true } else { code = errno }
        }
        guard delivered else { throw AppError("手放す依頼を送れません（errno \(code)）。ローカルネットワークの利用許可を確かめてください") }
        Thread.sleep(forTimeInterval: 1.5)
    }

    /// Calls `handler` on the main queue for each request that names `device`. Keep the returned source alive.
    static func listen(for device: String, handler: @escaping (Request) -> Void) throws -> DispatchSourceRead {
        let fd = socket(AF_INET, SOCK_DGRAM, 0)
        guard fd >= 0 else { throw AppError("UDP ソケットを作れません（errno \(errno)）") }
        var on: Int32 = 1
        setsockopt(fd, SOL_SOCKET, SO_REUSEADDR, &on, socklen_t(MemoryLayout<Int32>.size))
        var addr = address()
        let bound = withUnsafePointer(to: &addr) {
            $0.withMemoryRebound(to: sockaddr.self, capacity: 1) { bind(fd, $0, socklen_t(MemoryLayout<sockaddr_in>.size)) }
        }
        guard bound == 0 else {
            let code = errno
            close(fd)
            throw AppError("UDP \(port) 番で待ち受けられません（errno \(code)）")
        }
        let host = hostName()
        let source = DispatchSource.makeReadSource(fileDescriptor: fd, queue: .main)
        source.setEventHandler {
            var buffer = [UInt8](repeating: 0, count: 512)
            let n = recv(fd, &buffer, buffer.count, 0)
            guard n > 0, let request = request(in: String(decoding: buffer[..<n], as: UTF8.self), for: device, at: host) else { return }
            handler(request)
        }
        source.setCancelHandler { close(fd) }
        source.resume()
        return source
    }
}
