// lid-dim: built-in display brightness follows the lid angle. Started by
// eyes-open (lid-closed keep-awake), where the screen otherwise stays lit.
//
//   closing: brightness is left alone until the lid is under LOW degrees
//            (about an inch from shut on a 16"), then it snaps to 0.
//   opening: from LOW to HIGH degrees brightness slides from 0 up to what it
//            was before, following the angle on an eased curve, so it matches
//            the lid speed. At HIGH and above it is exactly the old value again.
//   parked mid-way (angle steady for SETTLE seconds): it fades back up to the
//            old value.
//   smooth:  the sensor only reports whole degrees, so the shown brightness
//            glides toward the target 120 times a second instead of jumping
//            one step per degree. Nothing ever snaps except going dark.
//   exit (SIGTERM/SIGINT from eyes-open): the old value comes back.
//
// Lid angle: the SPU HID sensor (Apple 0x05AC:0x8104, usage page 0x20,
// usage 0x8A), feature report 1, bytes 1-2 = degrees. Needs no permission.
// Brightness: private DisplayServices Get/SetBrightness on the built-in panel.
//
// Usage: lid-dim [LOW] [HIGH]   (defaults 6 80)
// Saved brightness while dark (crash recovery): ~/.local/state/eyes-open/lid-brightness
import CoreGraphics
import Foundation
import IOKit.hid

let args = CommandLine.arguments
let LOW = args.count > 1 ? Double(args[1]) ?? 6 : 6
let HIGH = args.count > 2 ? Double(args[2]) ?? 80 : 80
let SETTLE = 3.0
let FOLLOW = 0.05   // seconds: how closely the glide trails the lid while opening
let FADE = 0.25     // seconds: the softer fade back up after the lid is parked
let HZ = 120.0      // ticks a second while the lid is moving or below HIGH
let STATE = NSString(string: "~/.local/state/eyes-open/lid-brightness").expandingTildeInPath

func log(_ s: String) {
  let f = DateFormatter(); f.dateFormat = "yyyy-MM-dd HH:mm:ss"
  print("\(f.string(from: Date())) lid-dim: \(s)"); fflush(stdout)
}

// ---- lid angle sensor
let mgr = IOHIDManagerCreate(kCFAllocatorDefault, IOOptionBits(kIOHIDOptionsTypeNone))
IOHIDManagerSetDeviceMatching(mgr, [kIOHIDVendorIDKey: 0x05AC, kIOHIDProductIDKey: 0x8104,
  kIOHIDDeviceUsagePageKey: 0x20, kIOHIDDeviceUsageKey: 0x8A] as CFDictionary)
IOHIDManagerOpen(mgr, IOOptionBits(kIOHIDOptionsTypeNone))
guard let dev = (IOHIDManagerCopyDevices(mgr) as? Set<IOHIDDevice>)?.first,
      IOHIDDeviceOpen(dev, IOOptionBits(kIOHIDOptionsTypeNone)) == kIOReturnSuccess else {
  log("no lid angle sensor on this Mac, not running"); exit(0)
}
func angle() -> Double? {
  var buf = [UInt8](repeating: 0, count: 8); var len = buf.count
  guard IOHIDDeviceGetReport(dev, kIOHIDReportTypeFeature, 1, &buf, &len) == kIOReturnSuccess, len >= 3
  else { return nil }
  let raw = Int(buf[1]) | Int(buf[2]) << 8
  // a lid pressed fully shut can read just under 0, which wraps to 359:
  // that is shut, not wide open (it lit the screen up in a bag)
  return raw > 270 ? 0 : Double(raw)
}

// ---- brightness
let ds = dlopen("/System/Library/PrivateFrameworks/DisplayServices.framework/DisplayServices", RTLD_NOW)
typealias GetFn = @convention(c) (UInt32, UnsafeMutablePointer<Float>) -> Int32
typealias SetFn = @convention(c) (UInt32, Float) -> Int32
guard let g = dlsym(ds, "DisplayServicesGetBrightness"), let s = dlsym(ds, "DisplayServicesSetBrightness") else {
  log("DisplayServices not available, not running"); exit(0)
}
let getB = unsafeBitCast(g, to: GetFn.self), setB = unsafeBitCast(s, to: SetFn.self)
func builtin() -> UInt32? {  // the laptop panel, even with an external display as main
  var ids = [CGDirectDisplayID](repeating: 0, count: 16); var n: UInt32 = 0
  CGGetOnlineDisplayList(16, &ids, &n)
  return ids.prefix(Int(n)).first { CGDisplayIsBuiltin($0) != 0 }
}
func current() -> Float? {
  guard let d = builtin() else { return nil }
  var b: Float = -1
  return getB(d, &b) == 0 && b >= 0 ? b : nil
}
var lastSet: Float = -1
func set(_ v: Float) {
  let v = max(0, min(1, v))
  guard abs(v - lastSet) > 0.0005, let d = builtin() else { return }
  if setB(d, v) == 0 { lastSet = v }
}

// ---- state
enum Mode { case normal, dark, ramp, finish }
var mode = Mode.normal
var saved: Float = current() ?? 0.5
// a crash or power loss while dark leaves the old value in STATE: put it back
if let txt = try? String(contentsOfFile: STATE, encoding: .utf8), let v = Float(txt.trimmingCharacters(in: .whitespacesAndNewlines)) {
  saved = v
  if let a = angle(), a >= HIGH { set(v); log("restored brightness \(v) left over from last run") }
  else { mode = .ramp }
  try? FileManager.default.removeItem(atPath: STATE)
}

func restore(_ why: String) {
  if mode != .normal { lastSet = -1; set(saved); log("\(why): brightness back to \(saved)") }
  try? FileManager.default.removeItem(atPath: STATE)
  mode = .normal
}
var sources: [DispatchSourceSignal] = []   // kept alive for the signal handlers
for sig in [SIGTERM, SIGINT, SIGHUP] {
  signal(sig, SIG_IGN)
  let src = DispatchSource.makeSignalSource(signal: sig, queue: .main)
  src.setEventHandler { restore("stopping"); exit(0) }
  src.resume()
  sources.append(src)
}

log("running: dark under \(Int(LOW))°, full at \(Int(HIGH))°, brightness \(saved)")
var steadyAngle = -1.0, steadySince = Date()
var shown: Float = current() ?? 0, lastTick = Date()

// glide the shown brightness toward target: exponential, so it never overshoots
// and the degree steps blur into one continuous fade
func glide(to target: Float, over tau: Double) {
  let dt = min(Date().timeIntervalSince(lastTick), 0.1)
  shown += (target - shown) * Float(1 - exp(-dt / tau))
  set(shown)
}
// smoothstep: gentle start just off the dark edge and gentle arrival at HIGH
func eased(_ a: Double) -> Float {
  let x = max(0, min(1, (a - LOW) / (HIGH - LOW)))
  return Float(x * x * (3 - 2 * x))
}

func tick() {
  guard let a = angle() else { return }
  if abs(a - steadyAngle) >= 2 { steadyAngle = a; steadySince = Date() }
  switch mode {
  case .normal:
    if a < LOW {
      saved = current() ?? saved
      try? "\(saved)\n".write(toFile: STATE, atomically: true, encoding: .utf8)
      lastSet = -1; set(0); shown = 0; mode = .dark
      log("lid at \(Int(a))°: dark (saved \(saved))")
    } else if let b = current() {
      saved = b   // keeps manual and auto-brightness changes made while open
    }
  case .dark:
    if a > LOW + 1 { mode = .ramp }   // 1° of hysteresis so it doesn't flicker at the edge
    else { set(0); shown = 0 }
  case .ramp:
    if a < LOW { set(0); shown = 0; mode = .dark }
    else if a >= HIGH { mode = .finish; log("lid at \(Int(a))°: fading back to \(saved)") }
    else if Date().timeIntervalSince(steadySince) >= SETTLE { mode = .finish; log("lid parked at \(Int(a))°: fading back to \(saved)") }
    else { glide(to: saved * eased(a), over: FOLLOW) }
  case .finish:   // ease the last bit up to the old value, then hand back control
    if a < LOW { set(0); shown = 0; mode = .dark }
    else if abs(saved - shown) < 0.002 { lastSet = -1; set(saved); try? FileManager.default.removeItem(atPath: STATE); mode = .normal }
    else { glide(to: saved, over: a >= HIGH ? FOLLOW : FADE) }
  }
  lastTick = Date()
}

// fast near the bottom so the snap and slide feel instant, slow when wide open
func loop() {
  tick()
  let fast = mode != .normal || (angle() ?? 90) < HIGH + 10
  DispatchQueue.main.asyncAfter(deadline: .now() + (fast ? 1.0 / HZ : 0.25)) { loop() }
}
loop()
dispatchMain()
