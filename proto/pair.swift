// throwaway prototype: can this Mac pair the Magic Trackpad again without a USB cable?
// usage: pair state|repair|pair <address>
//   repair: disconnect, forget this Mac's key (the trackpad keeps its own), pair, connect
//   pair:   forget any stale key, pair, connect
import Foundation
import IOBluetooth

@_silgen_name("responsibility_spawnattrs_setdisclaim")
func setdisclaim(_ attr: UnsafeMutablePointer<posix_spawnattr_t?>, _ disclaim: Int32) -> Int32

setvbuf(stdout, nil, _IONBF, 0)
if getenv("PAIR_DISCLAIMED") == nil {
  var attr: posix_spawnattr_t?
  posix_spawnattr_init(&attr); _ = setdisclaim(&attr, 1); setenv("PAIR_DISCLAIMED", "1", 1)
  var pid = pid_t()
  guard posix_spawn(&pid, Bundle.main.executablePath!, nil, &attr, CommandLine.unsafeArgv, environ) == 0 else { exit(1) }
  var status: Int32 = 0
  waitpid(pid, &status, 0)
  exit(status == 0 ? 0 : 1)
}

guard CommandLine.arguments.count == 3 else { print("usage: pair state|repair|pair <address>"); exit(64) }
let mode = CommandLine.arguments[1], address = CommandLine.arguments[2]
let t0 = Date()
func say(_ s: String) { print(String(format: "%6.2fs ", Date().timeIntervalSince(t0)) + s) }
func spin(_ seconds: Double) { RunLoop.current.run(until: Date().addingTimeInterval(seconds)) }
func device() -> IOBluetoothDevice { IOBluetoothDevice(addressString: address)! }
func state(_ label: String) {
  let d = device()
  say("\(label): paired=\(d.isPaired()) connected=\(d.isConnected()) link=\(d.getLinkType()) handle=\(d.connectionHandle)")
}

final class Delegate: NSObject, IOBluetoothDevicePairDelegate {
  var result: IOReturn?
  func devicePairingStarted(_ sender: Any!) { say("pairing started") }
  func devicePairingConnecting(_ sender: Any!) { say("pairing connecting") }
  func devicePairingUserConfirmationRequest(_ sender: Any!, numericValue: BluetoothNumericValue) {
    say("confirm request"); (sender as? IOBluetoothDevicePair)?.replyUserConfirmation(true)
  }
  func devicePairingFinished(_ sender: Any!, error: IOReturn) { say("pairing finished error=\(error)"); result = error }
}

func forget() {
  let d = device()
  let remove = Selector(("remove"))
  guard d.isPaired() else { say("no key to forget"); return }
  guard d.responds(to: remove) else { say("remove is not available"); exit(2) }
  d.perform(remove); spin(1.5); state("after forget")
}
func pair() -> Bool {
  for attempt in 1...3 {
    let delegate = Delegate()
    guard let p = IOBluetoothDevicePair(device: device()) else { say("no pair object"); return false }
    p.delegate = delegate
    say("pair attempt \(attempt): start -> \(p.start())")
    let end = Date().addingTimeInterval(25)
    while delegate.result == nil && Date() < end { spin(0.1) }
    if delegate.result == 0 { return true }
    if delegate.result == nil { say("pairing timed out"); p.stop() }
    spin(2)
  }
  return false
}

state("start")
if mode == "state" { exit(0) }
if mode == "repair" { say("closeConnection -> \(device().closeConnection())"); spin(2); state("after disconnect") }
forget()
let ok = pair()
state("after pair ok=\(ok)")
if ok && !device().isConnected() { say("openConnection -> \(device().openConnection())") }
spin(3)
state("end")
exit(ok ? 0 : 1)
