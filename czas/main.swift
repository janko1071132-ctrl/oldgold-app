import Foundation
let host = OperatingSystemVersion(majorVersion: 12, minorVersion: 7, patchVersion: 6)
for path in CommandLine.arguments.dropFirst() {
    for round in 1...2 {
    let start = Date(); var last = "", lastDone = 0.0
    let lock = NSLock()
    func note(_ step: String, _ done: Double) {
        lock.lock(); defer { lock.unlock() }
        let now = Date().timeIntervalSince(start)
        if step != last { print(String(format: "%6.1f s  end %.2f of %@", now, lastDone, last)); print(String(format: "%6.1f s  start %.2f %@", now, done, step)) }
        last = step; lastDone = done
    }
    print("=== \(path) round \(round)")
    do {
        try AppUnpacker.withApp(from: URL(fileURLWithPath: path), progress: { note("unpack", 0.2 * $0) }) { app, _ in
            note("found", 0.2)
            print("size \(AppUnlocker.size(of: app) / 1_000_000) MB")
            let r = try AppUnlocker.unlock(app, into: URL(fileURLWithPath: "/tmp/kopie"), host: host, architecture: "x86_64") { note($0, 0.2 + 0.8 * $1) }
            print("copy \(AppUnlocker.size(of: r.copy) / 1_000_000) MB"); note("done", 1)
        }
    } catch { print("FAILED \(error)") }
    }
}
