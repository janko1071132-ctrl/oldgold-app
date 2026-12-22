import CoreServices
import Foundation

struct CommandError: LocalizedError {
    let errorDescription: String?
}

/// Makes a copy of an application that this older macOS agrees to open. The original stays untouched.
enum AppUnlocker {
    static func unlock(_ app: URL, into folder: URL, host: OperatingSystemVersion, architecture: String, seconds: TimeInterval, progress: @escaping (_ step: String, _ done: Double) -> Void) throws -> (copy: URL, missing: [String]) {
        // The parts of the bar come from timing Claude, Chrome and ChatGPT on a Mac.
        // The copy loses its signature, so the original has to be trusted by macOS first.
        do {
            try guessing(0.55 * seconds, { progress("checking the signature…", 0.55 * $0) }) {
                try run("/usr/sbin/spctl", ["--assess", "--type", "execute", app.path])
            }
        } catch {
            throw CommandError(errorDescription: "macOS does not trust this app, so OldGold will not change it. \(error.localizedDescription)")
        }
        let copy = try copy(app, into: folder, architecture: architecture) { progress("copying…", 0.55 + 0.2 * $0) }
        let missing = try patch(copy, host: host, isAvailable: isAvailable) { progress("fitting it to your macOS…", 0.75 + 0.08 * $0) }
        try guessing(0.17 * seconds, { progress("signing the copy…", 0.83 + 0.17 * $0) }) { try sign(copy) }
        return (copy, missing)
    }

    static func copy(_ app: URL, into folder: URL, architecture: String, progress: @escaping (Double) -> Void = { _ in }) throws -> URL {
        let copy = folder.appendingPathComponent(app.lastPathComponent)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        if FileManager.default.fileExists(atPath: copy.path) { try FileManager.default.removeItem(at: copy) }
        // Leaving out the other processor's code makes the copy much smaller. codesign refuses Finder's extra attributes.
        try watching(copy, growTo: size(of: app), progress) {
            try run("/usr/bin/ditto", ["--arch", architecture, "--norsrc", "--noextattr", "--noacl", app.path, copy.path])
        }
        return copy
    }

    /// Lowers the required version and makes missing system parts optional. Returns what is missing.
    static func patch(_ app: URL, host: OperatingSystemVersion, isAvailable: @escaping (String, String?) -> Bool, progress: (Double) -> Void = { _ in }) throws -> [String] {
        var missing: [String] = [], changed: [URL] = [], done = 0
        let total = max(size(of: app), 1)
        let files = FileManager.default.enumerator(at: app, includingPropertiesForKeys: [.isRegularFileKey, .fileSizeKey])
        while let file = files?.nextObject() as? URL {
            let values = try file.resourceValues(forKeys: [.isRegularFileKey, .fileSizeKey])
            guard values.isRegularFile == true else { continue }
            progress(Double(done) / Double(total))
            done += values.fileSize ?? 0
            if file.lastPathComponent == "Info.plist" {
                try lowerVersion(file, to: host)
            } else if file.pathExtension != "node" {
                // Node add-ons are optional modules: better that they fail to load than that they crash later.
                guard let gaps = try patchBinary(file, host, isAvailable) else { continue }
                missing += gaps
                changed.append(file)
            }
        }
        // `codesign --deep` skips programs in Resources, and macOS kills a changed one that is not signed again.
        for file in changed.sorted(by: { $0.path.count > $1.path.count }) where file.path.contains("/Resources/") {
            _ = try? run("/usr/bin/codesign", ["--force", "--sign", "-", file.path])
        }
        return Array(Set(missing)).sorted()
    }

    private static func lowerVersion(_ file: URL, to host: OperatingSystemVersion) throws {
        var format = PropertyListSerialization.PropertyListFormat.xml
        guard var plist = try PropertyListSerialization.propertyList(from: Data(contentsOf: file), format: &format) as? [String: Any],
              let minimum = (plist["LSMinimumSystemVersion"] as? String).flatMap(AppInspector.parseVersion),
              AppInspector.isVersion(host, olderThan: minimum) else { return }
        plist["LSMinimumSystemVersion"] = "\(host.majorVersion).0"
        try PropertyListSerialization.data(fromPropertyList: plist, format: format, options: 0).write(to: file)
    }

    /// Returns what is missing, or nil when the file did not need a change.
    private static func patchBinary(_ file: URL, _ host: OperatingSystemVersion, _ isAvailable: @escaping (String, String?) -> Bool) throws -> [String]? {
        let handle = try FileHandle(forReadingFrom: file)
        let magic = handle.readData(ofLength: 4)
        try handle.close()
        guard magic == Data([0xCF, 0xFA, 0xED, 0xFE]) else { return nil }
        let folder = file.deletingLastPathComponent(), libraries = folder.appendingPathComponent("Libraries")
        // The engines of Electron and Chromium keep their libraries in this folder.
        let isEngine = FileManager.default.fileExists(atPath: libraries.path), name = replacements.lastPathComponent
        var data = try Data(contentsOf: file), patcher = MachOPatcher(host: host, isAvailable: isAvailable)
        if FileManager.default.fileExists(atPath: replacements.path) {
            patcher.replacements = ("@loader_path/" + (isEngine ? "Libraries/" : "") + name, { isAvailable(replacements.path, $0) })
        }
        guard patcher.patch(&data) else { return nil }
        let copy = (isEngine ? libraries : folder).appendingPathComponent(name)
        if patcher.usesReplacements, !FileManager.default.fileExists(atPath: copy.path) {
            try FileManager.default.copyItem(at: replacements, to: copy)
        }
        // Writing in place keeps the permissions.
        let output = try FileHandle(forWritingTo: file)
        output.write(data)
        try output.close()
        return patcher.missing
    }

    static func sign(_ app: URL) throws {
        try run("/usr/bin/codesign", ["--force", "--deep", "--sign", "-", app.path])
        // macOS may have noted the old required version while the copy was being made.
        LSRegisterURL(app as CFURL, true)
    }

    /// Built from Compat/og.c.
    private static let replacements = Bundle.main.bundleURL.appendingPathComponent("Contents/Frameworks/og.dylib")

    static func isAvailable(_ library: String, _ symbol: String?) -> Bool {
        guard let handle = dlopen(library, RTLD_LAZY | RTLD_LOCAL) else { return false }
        return symbol.map { dlsym(handle, $0) != nil } ?? true
    }

    /// The size of all files in a folder.
    static func size(of folder: URL) -> Int {
        let files = FileManager.default.enumerator(at: folder, includingPropertiesForKeys: [.fileSizeKey])
        return files?.reduce(0) { $0 + ((try? ($1 as? URL)?.resourceValues(forKeys: [.fileSizeKey]).fileSize) ?? 0) } ?? 0
    }

    /// Reports how much of `total` bytes is already in the folder while `work` fills it.
    @discardableResult
    static func watching<T>(_ folder: URL, growTo total: Int, _ progress: @escaping (Double) -> Void, _ work: () throws -> T) rethrows -> T {
        try reporting(progress, { min(Double(size(of: folder)) / Double(max(total, 1)), 1) }, work)
    }

    /// For tools that do not tell how far they are: goes on by itself, slower and slower, and never says it is done.
    @discardableResult
    static func guessing<T>(_ seconds: TimeInterval, _ progress: @escaping (Double) -> Void, _ work: () throws -> T) rethrows -> T {
        let start = Date()
        return try reporting(progress, { 1 - exp(-1.4 * Date().timeIntervalSince(start) / max(seconds, 1)) }, work)
    }

    private static func reporting<T>(_ progress: @escaping (Double) -> Void, _ done: @escaping () -> Double, _ work: () throws -> T) rethrows -> T {
        progress(0)
        let queue = DispatchQueue(label: "progress"), timer = DispatchSource.makeTimerSource(queue: queue)
        timer.schedule(deadline: .now() + 0.5, repeating: 0.5)
        timer.setEventHandler { progress(done()) }
        timer.resume()
        defer { queue.sync { timer.cancel() } } // no late report after the next step has begun
        return try work()
    }

    @discardableResult
    static func run(_ tool: String, _ arguments: [String]) throws -> String {
        let process = Process(), pipe = Pipe()
        process.executableURL = URL(fileURLWithPath: tool)
        process.arguments = arguments
        process.standardOutput = pipe
        process.standardError = pipe
        try process.run()
        let output = String(decoding: pipe.fileHandleForReading.readDataToEndOfFile(), as: UTF8.self)
            .trimmingCharacters(in: .whitespacesAndNewlines)
        process.waitUntilExit()
        guard process.terminationStatus == 0 else {
            throw CommandError(errorDescription: output.isEmpty ? "The command \(tool) failed." : output)
        }
        return output
    }
}
