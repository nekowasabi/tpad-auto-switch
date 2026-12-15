import Foundation
import IOBluetooth
import IOKit

/// The trackpad keeps the key of one Mac only, and refuses to pair while it has one.
/// So releasing means unpairing over the live link, which clears the key on both sides, and taking it means pairing again.
struct Trackpad {
    private let address: String
    private let device: IOBluetoothDevice

    init(_ address: String) throws {
        let normalized = address.uppercased().replacingOccurrences(of: ":", with: "-")
        guard let device = IOBluetoothDevice(addressString: normalized) else {
            throw AppError("Bluetooth 機器 \(address) を取得できません")
        }
        self.address = normalized
        self.device = device
    }

    /// True only when the trackpad works as an input device. IOBluetooth's isConnected() is also true while a connection is being tried.
    var connected: Bool {
        let match: [String: Any] = [
            "IOProviderClass": "IOHIDDevice",
            "IOPropertyMatch": ["Transport": "Bluetooth", "SerialNumber": address.replacingOccurrences(of: "-", with: ":")],
        ]
        let service = IOServiceGetMatchingService(kIOMainPortDefault, match as CFDictionary)
        guard service != 0 else { return false }
        IOObjectRelease(service)
        return true
    }

    var paired: Bool { device.isPaired() }

    /// Blocks; call it off the main thread while the main run loop is running, which delivers the pairing callbacks.
    func setConnected(_ target: Bool) throws {
        if connected == target { return }
        guard target else {
            try unpair()
            guard wait(for: false, seconds: 10) else { throw AppError("接続状態の変更を確認できません") }
            return
        }
        if paired {
            // An unreachable trackpad may still hold our key, so keep it: only a USB cable could pair again without it.
            let code = device.openConnection()
            guard code == 0 else {
                throw AppError("IOBluetooth(\(code)) 登録済みのトラックパッドに接続できません。電源を確かめてください。別の Mac と USB でペアリングしたあとなら、システム設定の Bluetooth で登録を解除してください")
            }
            if wait(for: true, seconds: 5) { return }
            try unpair() // reachable but not usable: another Mac has paired since, so our key is stale
        }
        let code = Pairing().run(device)
        guard code == 0 else {
            throw AppError("ペアリング(\(code)) トラックパッドが応じません。別の Mac がつないだままか、手放されてから時間がたっています。後者なら電源を入れ直してください")
        }
        guard wait(for: true, seconds: 10) else { throw AppError("接続状態の変更を確認できません") }
    }

    /// Private selector (blueutil uses it too); IOBluetooth has no public way to unpair.
    private func unpair() throws {
        let remove = Selector(("remove"))
        guard device.responds(to: remove) else { throw AppError("ペアリングを解除できません") }
        device.perform(remove)
        let deadline = Date().addingTimeInterval(5)
        while paired && Date() < deadline { Thread.sleep(forTimeInterval: 0.1) }
        guard !paired else { throw AppError("ペアリングの解除を確認できません") }
    }

    private func wait(for target: Bool, seconds: Double) -> Bool {
        let deadline = Date().addingTimeInterval(seconds)
        while connected != target && Date() < deadline { Thread.sleep(forTimeInterval: 0.1) }
        return connected == target
    }
}

private final class Pairing: NSObject, IOBluetoothDevicePairDelegate {
    private let done = DispatchSemaphore(value: 0)
    private var result = kIOReturnTimeout

    func run(_ device: IOBluetoothDevice) -> IOReturn {
        var pair: IOBluetoothDevicePair?
        DispatchQueue.main.async {
            pair = IOBluetoothDevicePair(device: device)
            pair?.delegate = self
            let code = pair?.start() ?? kIOReturnError
            if code != kIOReturnSuccess { self.finish(code) }
        }
        let timedOut = done.wait(timeout: .now() + 25) == .timedOut
        return DispatchQueue.main.sync {
            pair?.delegate = nil
            if timedOut { pair?.stop() }
            return result
        }
    }

    private func finish(_ code: IOReturn) {
        result = code
        done.signal()
    }

    func devicePairingUserConfirmationRequest(_ sender: Any!, numericValue: BluetoothNumericValue) {
        (sender as? IOBluetoothDevicePair)?.replyUserConfirmation(true)
    }

    func devicePairingFinished(_ sender: Any!, error: IOReturn) { finish(error) }
}
