// Controls the KingSmith WalkingPad Z3 (KS-Z3F) over Bluetooth LE.
// The pad speaks the standard Fitness Machine Service (FTMS, 0x1826). It takes
// one connection at a time, so each run connects, does one thing and lets go.
import CoreBluetooth
import Foundation

let namePrefix = "KS-AP-"
let speeds = 1.0...6.0
let step = 0.5

struct Failure: Error { let message: String }

struct Reading {
  var speed = 0.0, metres = 0, kcal = 0, seconds = 0, steps = 0

  // Treadmill Data (0x2ACD): flags, speed, then one field per flag, in order.
  init?(_ data: Data) {
    let b = [UInt8](data)
    guard b.count >= 4 else { return nil }
    let flags = Int(b[0]) | Int(b[1]) << 8
    speed = Double(Int(b[2]) | Int(b[3]) << 8) / 100
    var at = 4
    // Bit 13 is KingSmith's own step counter.
    let sizes = [1: 2, 2: 3, 3: 4, 4: 4, 5: 1, 6: 1, 7: 5, 8: 1, 9: 1, 10: 2, 11: 2, 12: 4, 13: 3]
    for bit in 1...13 where flags & (1 << bit) != 0 {
      let size = sizes[bit]!
      guard at + size <= b.count else { return }
      let u16 = size >= 2 ? Int(b[at]) | Int(b[at + 1]) << 8 : 0
      switch bit {
      case 2: metres = u16 | Int(b[at + 2]) << 16
      case 7: kcal = u16
      case 10: seconds = u16
      case 13: steps = u16
      default: break
      }
      at += size
    }
  }
}

final class Treadmill: NSObject, CBCentralManagerDelegate, CBPeripheralDelegate {
  private var central: CBCentralManager!
  private var pad: CBPeripheral?
  private var characteristics: [String: CBCharacteristic] = [:]
  private var subscribed: Set<String> = []
  private var reply: [UInt8]?
  private var lost = false
  private(set) var reading: Reading?

  // Runs the Bluetooth callbacks until the condition holds.
  @discardableResult
  private func wait(_ seconds: Double, until done: () -> Bool = { false }) -> Bool {
    let end = Date().addingTimeInterval(seconds)
    while !done() && !lost && Date() < end {
      RunLoop.main.run(mode: .default, before: min(end, Date().addingTimeInterval(0.05)))
    }
    return done()
  }

  func connect() throws {
    central = CBCentralManager(delegate: self, queue: nil)
    wait(20) { central.state == .poweredOn || central.state == .unauthorized || central.state == .poweredOff }
    switch central.state {
    case .poweredOn: break
    case .unauthorized: throw Failure(message: "Allow Bluetooth in System Settings > Privacy & Security")
    default: throw Failure(message: "Bluetooth is off")
    }
    guard wait(25, until: { characteristics["2AD9"] != nil }) else {
      throw Failure(message: "Treadmill not found. Is it on, and is KS Fit closed?")
    }
    // The firmware drops subscriptions that arrive close together, and wants
    // the control point last.
    for (id, pause) in [("2ACD", 0.1), ("2ADA", 0.2), ("2AD9", 0.1)] {
      guard let c = characteristics[id] else { throw Failure(message: "Treadmill lacks \(id)") }
      pad?.setNotifyValue(true, for: c)
      guard wait(3, until: { subscribed.contains(id) }) else { throw Failure(message: "Treadmill did not answer") }
      wait(pause)
    }
    reading = nil
    guard wait(3, until: { reading != nil }) else { throw Failure(message: "Treadmill sent no data") }
  }

  func disconnect() {
    guard let pad, !lost else { return }
    central.cancelPeripheralConnection(pad)
    wait(1)
  }

  var speed: Double { reading?.speed ?? 0 }

  // Sends one control point command; true when the pad reports success.
  private func send(_ bytes: [UInt8]) -> Bool {
    guard let pad, let control = characteristics["2AD9"] else { return false }
    reply = nil
    pad.writeValue(Data(bytes), for: control, type: .withResponse)
    wait(3) { reply?.count ?? 0 >= 3 && reply?[1] == bytes[0] }
    return reply?.count ?? 0 >= 3 && reply?[1] == bytes[0] && reply?[2] == 1
  }

  func start() throws {
    guard speed == 0 else { return }
    _ = send([0x00])  // Request control.
    // A lost reply does not mean a lost command: the belt itself is the proof.
    _ = send([0x07])
    // The pad counts down first, and drops the link if a speed comes too early.
    guard wait(15, until: { speed > 0 }) else { throw Failure(message: "The belt did not start") }
  }

  func set(_ target: Double) throws {
    guard speed > 0 else { throw Failure(message: "The belt is not running") }
    let raw = UInt16((target * 100).rounded())
    _ = send([0x00])
    guard send([0x02, UInt8(raw & 0xff), UInt8(raw >> 8)]) else {
      throw Failure(message: "The treadmill refused \(format(target))")
    }
  }

  // The pad refuses a stop while the belt moves: pause, wait, then stop.
  func stop() throws {
    _ = send([0x00])
    let end = Date().addingTimeInterval(25)
    while !lost && Date() < end {
      _ = send([0x08, 0x02])
      if wait(8, until: { speed == 0 }) {
        _ = send([0x08, 0x01])
        return
      }
    }
    throw Failure(message: "The belt did NOT stop. Use the remote.")
  }

  func centralManagerDidUpdateState(_ c: CBCentralManager) {
    if c.state == .poweredOn { c.scanForPeripherals(withServices: nil) }
  }
  func centralManager(_ c: CBCentralManager, didDiscover p: CBPeripheral, advertisementData: [String: Any], rssi: NSNumber) {
    let name = advertisementData[CBAdvertisementDataLocalNameKey] as? String ?? p.name ?? ""
    guard pad == nil, name.hasPrefix(namePrefix) else { return }
    pad = p
    p.delegate = self
    c.stopScan()
    c.connect(p)
  }
  func centralManager(_ c: CBCentralManager, didConnect p: CBPeripheral) {
    p.discoverServices([CBUUID(string: "1826")])
  }
  func centralManager(_ c: CBCentralManager, didFailToConnect p: CBPeripheral, error: Error?) { lost = true }
  func centralManager(_ c: CBCentralManager, didDisconnectPeripheral p: CBPeripheral, error: Error?) { lost = true }
  func peripheral(_ p: CBPeripheral, didDiscoverServices error: Error?) {
    p.services?.forEach { p.discoverCharacteristics(nil, for: $0) }
  }
  func peripheral(_ p: CBPeripheral, didDiscoverCharacteristicsFor s: CBService, error: Error?) {
    s.characteristics?.forEach { characteristics[$0.uuid.uuidString] = $0 }
  }
  func peripheral(_ p: CBPeripheral, didUpdateNotificationStateFor c: CBCharacteristic, error: Error?) {
    if c.isNotifying { subscribed.insert(c.uuid.uuidString) }
  }
  func peripheral(_ p: CBPeripheral, didUpdateValueFor c: CBCharacteristic, error: Error?) {
    guard let data = c.value else { return }
    if c.uuid.uuidString == "2ACD" { reading = Reading(data) ?? reading }
    if c.uuid.uuidString == "2AD9" { reply = [UInt8](data) }
  }
}

func format(_ speed: Double) -> String { String(format: "%.1f km/h", speed) }

func parseSpeed(_ text: String) throws -> Double {
  guard let value = Double(text.replacingOccurrences(of: ",", with: ".")), speeds.contains(value) else {
    throw Failure(message: "Speed must be 1.0 to 6.0 km/h")
  }
  return value
}

// The belt takes seconds to reach a new speed, so a second quick press counts
// from the last speed asked for, not from the one it has reached so far.
let memory = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent(".cache/treadmill/target")
func recentTarget() -> Double? {
  guard let date = (try? memory.resourceValues(forKeys: [.contentModificationDateKey]))?.contentModificationDate,
    Date().timeIntervalSince(date) < 10 else { return nil }
  return (try? String(contentsOf: memory, encoding: .utf8)).flatMap(Double.init)
}

func run(_ args: [String]) throws -> String {
  let command = args.first ?? "status"
  guard ["start", "stop", "faster", "slower", "speed", "status"].contains(command) else {
    throw Failure(message: "Usage: treadmill start [km/h] | stop | faster | slower | speed <km/h> | status")
  }
  // Checked before connecting, so a typo never moves the belt.
  let given = args.count > 1 && !args[1].isEmpty ? try parseSpeed(args[1]) : nil
  if command == "speed" && given == nil { throw Failure(message: "Give a speed, 1.0 to 6.0 km/h") }

  let pad = Treadmill()
  defer { pad.disconnect() }
  try pad.connect()

  func change(to target: Double) throws -> String {
    try pad.set(target)
    try? String(target).write(to: memory, atomically: false, encoding: .utf8)
    return "Treadmill at \(format(target))"
  }

  switch command {
  case "start":
    try pad.start()
    return try given.map(change) ?? "Treadmill running at \(format(pad.speed))"
  case "stop":
    try pad.stop()
    try? FileManager.default.removeItem(at: memory)
    return "Treadmill stopped"
  case "speed":
    return try change(to: given!)
  case "faster", "slower":
    guard pad.speed > 0 else { throw Failure(message: "The belt is not running") }
    let next = (recentTarget() ?? pad.speed) + (command == "faster" ? step : -step)
    return try change(to: min(max(next, speeds.lowerBound), speeds.upperBound))
  default:
    let r = pad.reading!
    let state = r.speed > 0 ? format(r.speed) : "Stopped"
    let km = String(format: "%.2f km", Double(r.metres) / 1000)
    return "\(state) · \(km) · \(r.seconds / 60) min · \(r.steps) steps · \(r.kcal) kcal"
  }
}

do {
  // One run at a time: quick key presses queue up.
  try? FileManager.default.createDirectory(at: memory.deletingLastPathComponent(), withIntermediateDirectories: true)
  let lock = open(memory.deletingLastPathComponent().path + "/lock", O_CREAT | O_RDWR, 0o600)
  flock(lock, LOCK_EX)
  print(try run(Array(CommandLine.arguments.dropFirst())))
} catch let failure as Failure {
  print(failure.message)
  exit(1)
}
