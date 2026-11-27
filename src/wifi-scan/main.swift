// Wi-Fi Scan: a tiny background app so scripts can see real Wi-Fi network names.
// macOS 26 hides SSIDs from any process without Location permission, so this
// app holds that permission (you click Allow once) and answers for eyes-open.
//
// Run it through `open` so macOS treats it as its own app:
//   open -g -W -n WiFiScan.app --args authorize OUT
//   open -g -W -n WiFiScan.app --args scan OUT
// OUT gets one JSON object:
//   {"status":"ok","current":"HomeWiFi","networks":["HomeWiFi","MyPhone",...]}
// status is ok, denied, timeout or error. Built by build.sh at the repo root.
import Cocoa
import CoreLocation
import CoreWLAN

final class Scanner: NSObject, NSApplicationDelegate, CLLocationManagerDelegate {
    let manager = CLLocationManager()
    var mode = "scan"
    var out: String?
    var finished = false

    func applicationDidFinishLaunching(_ note: Notification) {
        let args = CommandLine.arguments.dropFirst()
        if let m = args.first { mode = m }
        if args.count > 1 { out = args[args.index(after: args.startIndex)] }
        if mode == "authorize" { NSApp.activate(ignoringOtherApps: true) }
        // Never hang a caller: give up after 15s (2 minutes when asking for permission).
        let wait: Double = mode == "authorize" ? 120 : 15
        DispatchQueue.main.asyncAfter(deadline: .now() + wait) {
            self.finish(["status": "timeout", "auth": self.manager.authorizationStatus.rawValue])
        }
        manager.delegate = self  // the delegate is told the current status right away
        // The delegate call sometimes never comes, so also read the status
        // directly instead of only waiting for it.
        poll()
    }

    func poll() {
        if finished { return }
        if manager.authorizationStatus.rawValue >= 3 { run(); return }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) { self.poll() }
    }

    func locationManagerDidChangeAuthorization(_ m: CLLocationManager) {
        let raw = m.authorizationStatus.rawValue  // 0 not asked, 1 restricted, 2 denied, 3+ allowed
        if raw == 0 {
            // On macOS the prompt can need an actual location request, not just
            // the authorization call, so ask both ways.
            m.requestAlwaysAuthorization()
            m.startUpdatingLocation()
        } else if raw >= 3 {
            run()
        } else {
            finish(["status": "denied"])
        }
    }

    func locationManager(_ m: CLLocationManager, didUpdateLocations l: [CLLocation]) {}
    func locationManager(_ m: CLLocationManager, didFailWithError e: Error) {}

    var ran = false
    func run() {
        if ran { return }
        ran = true
        manager.stopUpdatingLocation()
        if mode == "authorize" {
            finish(["status": "ok"])
            return
        }
        guard let iface = CWWiFiClient.shared().interface() else {
            finish(["status": "error", "error": "no Wi-Fi interface"])
            return
        }
        do {
            let nets = try iface.scanForNetworks(withSSID: nil)
            let names = Set(nets.compactMap { $0.ssid }).sorted()
            finish(["status": "ok", "current": iface.ssid() ?? "", "networks": names])
        } catch {
            finish(["status": "error", "error": error.localizedDescription,
                    "current": iface.ssid() ?? ""])
        }
    }

    func finish(_ result: [String: Any]) {
        if finished { return }
        finished = true
        let data = (try? JSONSerialization.data(withJSONObject: result)) ?? Data("{}".utf8)
        if let out = out {
            try? data.write(to: URL(fileURLWithPath: out), options: .atomic)
        } else {
            FileHandle.standardOutput.write(data)
        }
        exit(0)
    }
}

let app = NSApplication.shared
let scanner = Scanner()
app.delegate = scanner
// A background-only app gets no Location prompt, so asking runs as a normal app.
app.setActivationPolicy(CommandLine.arguments.dropFirst().first == "authorize" ? .regular : .accessory)
app.run()
