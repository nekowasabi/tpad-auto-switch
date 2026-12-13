import Foundation
import IOBluetooth

struct Trackpad {
    private let device: IOBluetoothDevice

    init(_ address: String) throws {
        let normalized = address.replacingOccurrences(of: ":", with: "-")
        guard let device = IOBluetoothDevice(addressString: normalized) else {
            throw AppError("Bluetooth 機器 \(address) を取得できません")
        }
        self.device = device
    }

    var connected: Bool { device.isConnected() }
    var paired: Bool { device.isPaired() }

    func setConnected(_ target: Bool) throws {
        if connected == target { return }
        if target && !paired { throw AppError("未ペアリングです") }
        let code = target ? device.openConnection() : device.closeConnection()
        guard code == 0 else { throw AppError("IOBluetooth(\(code))") }
        let deadline = Date().addingTimeInterval(10)
        while connected != target && Date() < deadline {
            Thread.sleep(forTimeInterval: 0.1) // runs on a GCD thread with no run loop sources
        }
        guard connected == target else { throw AppError("接続状態の変更を確認できません") }
    }
}
