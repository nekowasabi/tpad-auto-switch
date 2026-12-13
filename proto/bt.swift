// throwaway prototype: can this Mac connect / disconnect / reconnect the Magic Trackpad via IOBluetooth?
import Foundation
import IOBluetooth

let addr = CommandLine.arguments.count > 2 ? CommandLine.arguments[2] : "AA-BB-CC-DD-EE-FF"
guard let dev = IOBluetoothDevice(addressString: addr) else { print("no device \(addr)"); exit(2) }
let t0 = Date()
func ts() -> String { String(format: "%6.2fs", Date().timeIntervalSince(t0)) }
func state(_ label: String) { print("\(ts()) \(label): paired=\(dev.isPaired()) connected=\(dev.isConnected()) name=\(dev.name ?? "?")") }
func waitFor(_ want: Bool, _ timeout: Double) -> Bool {
  let end = Date().addingTimeInterval(timeout)
  while Date() < end { if dev.isConnected() == want { return true }; RunLoop.current.run(until: Date().addingTimeInterval(0.1)) }
  return dev.isConnected() == want
}
func connect() { let r = dev.openConnection(); print("\(ts()) openConnection -> \(r) (0=success)"); print("\(ts()) connected within 10s: \(waitFor(true, 10))") }
func disconnect() { let r = dev.closeConnection(); print("\(ts()) closeConnection -> \(r) (0=success)"); print("\(ts()) disconnected within 10s: \(waitFor(false, 10))") }

switch CommandLine.arguments.count > 1 ? CommandLine.arguments[1] : "state" {
case "connect": state("before"); connect(); state("after")
case "disconnect": state("before"); disconnect(); state("after")
case "cycle":
  state("start")
  connect(); state("after connect #1")
  disconnect(); state("after disconnect")
  connect(); state("after connect #2")
case "rounds":
  let n = CommandLine.arguments.count > 3 ? Int(CommandLine.arguments[3]) ?? 5 : 5
  state("start")
  for i in 1...n {
    let a = Date(); disconnect(); let d = Date().timeIntervalSince(a)
    RunLoop.current.run(until: Date().addingTimeInterval(3)); state("round \(i) 3s after disconnect")
    let b = Date(); connect(); let c = Date().timeIntervalSince(b)
    state(String(format: "round %d done (disconnect %.2fs, connect %.2fs)", i, d, c))
    RunLoop.current.run(until: Date().addingTimeInterval(2))
  }
default: state("state")
}
