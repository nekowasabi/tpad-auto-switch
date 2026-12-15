import Foundation

/// Macs on the same LAN ask each other to let go of the trackpad with one UDP broadcast.
/// shortcut: no authentication, so anyone on the LAN can make this Mac release; add a shared secret if that matters.
enum Peer {
    static let port: UInt16 = 47821

    static func message(_ device: String) -> String {
        "tpad-auto-switch release " + device.uppercased().replacingOccurrences(of: ":", with: "-")
    }

    private static func address() -> sockaddr_in {
        var addr = sockaddr_in()
        addr.sin_len = UInt8(MemoryLayout<sockaddr_in>.size)
        addr.sin_family = sa_family_t(AF_INET)
        addr.sin_port = port.bigEndian
        return addr
    }

    static func requestRelease(of device: String) throws {
        let fd = socket(AF_INET, SOCK_DGRAM, 0)
        guard fd >= 0 else { throw AppError("UDP ソケットを作れません（errno \(errno)）") }
        defer { close(fd) }
        var on: Int32 = 1
        setsockopt(fd, SOL_SOCKET, SO_BROADCAST, &on, socklen_t(MemoryLayout<Int32>.size))
        var addr = address()
        addr.sin_addr.s_addr = INADDR_BROADCAST
        let bytes = Array(message(device).utf8)
        let sent = withUnsafePointer(to: &addr) {
            $0.withMemoryRebound(to: sockaddr.self, capacity: 1) {
                sendto(fd, bytes, bytes.count, 0, $0, socklen_t(MemoryLayout<sockaddr_in>.size))
            }
        }
        guard sent == bytes.count else { throw AppError("手放す依頼を送れません（errno \(errno)）") }
    }

    /// Calls `handler` on the main queue for each request that names `device`. Keep the returned source alive.
    static func listen(for device: String, handler: @escaping () -> Void) throws -> DispatchSourceRead {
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
        let expected = message(device)
        let source = DispatchSource.makeReadSource(fileDescriptor: fd, queue: .main)
        source.setEventHandler {
            var buffer = [UInt8](repeating: 0, count: 256)
            let n = recv(fd, &buffer, buffer.count, 0)
            if n > 0 && String(decoding: buffer[..<n], as: UTF8.self) == expected { handler() }
        }
        source.setCancelHandler { close(fd) }
        source.resume()
        return source
    }
}
