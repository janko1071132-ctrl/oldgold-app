import AppKit
import UniformTypeIdentifiers

/// An application unlocked before.
struct LibraryApp: Identifiable {
    let name: String
    let copy: URL
    var id: String { name }
}

/// Unlocks applications, opens them and remembers them.
final class Library: ObservableObject {
    /// The most recently opened first, unless the user arranged them.
    @Published private(set) var apps: [LibraryApp] = []
    @Published private(set) var hasRemoved = false
    @Published private(set) var isArranged = false
    /// Installed applications that this macOS refuses to open.
    @Published private(set) var blocked: [(url: URL, info: AppInfo)] = []
    @Published private(set) var suggestions: [Suggestion] = []
    @Published private(set) var isBusy = false
    @Published var status: String?
    /// How much of the installation is done, from 0 to 1.
    @Published private(set) var progress: Double? { didSet { if progress == nil { finish = nil } } }
    /// When it should be done.
    @Published private(set) var finish: Date?
    private var timeLeft: TimeLeft?
    /// How many bytes of an application the last installation handled in a second. The first value comes from a cloud Mac.
    private var speed: Double {
        get { UserDefaults.standard.object(forKey: "tempo") as? Double ?? 12_000_000 }
        set { UserDefaults.standard.set(newValue, forKey: "tempo") }
    }
    @Published var isDropTarget = false

    #if arch(arm64)
    private let architecture = "arm64"
    #else
    private let architecture = "x86_64"
    #endif
    // The cloud test pretends to be an older macOS: defaults write local.oldgold macOS 12.7.6
    let host = UserDefaults.standard.string(forKey: "macOS").flatMap(AppInspector.parseVersion) ?? ProcessInfo.processInfo.operatingSystemVersion
    private let folder = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0].appendingPathComponent("OldGold")
    /// Finished copies by name: the version they were made from, then what this macOS lacks.
    private var unlocked: [String: [String]] {
        get { UserDefaults.standard.dictionary(forKey: "odblokowane") as? [String: [String]] ?? [:] }
        set { UserDefaults.standard.set(newValue, forKey: "odblokowane") }
    }
    private var opened: [String: Date] {
        get { UserDefaults.standard.dictionary(forKey: "otwarte") as? [String: Date] ?? [:] }
        set { UserDefaults.standard.set(newValue, forKey: "otwarte") }
    }

    /// The names in the order chosen by the user, empty until then.
    private var order: [String] {
        get { UserDefaults.standard.stringArray(forKey: "kolejnosc") ?? [] }
        set { UserDefaults.standard.set(newValue, forKey: "kolejnosc") }
    }
    /// Applications taken out of the library. Their files stay.
    private var removed: [String] {
        get { UserDefaults.standard.stringArray(forKey: "usuniete") ?? [] }
        set { UserDefaults.standard.set(newValue, forKey: "usuniete") }
    }

    init() { refresh() }

    func move(_ app: LibraryApp, by step: Int) {
        var names = apps.map(\.name)
        guard let from = names.firstIndex(of: app.name), names.indices.contains(from + step) else { return }
        names.swapAt(from, from + step)
        order = names
        refresh()
    }

    func remove(_ app: LibraryApp) { removed.append(app.name); refresh() }
    func restoreRemoved() { removed = []; refresh() }
    func sortByLastOpened() { order = []; refresh() }

    private func refresh() {
        let opened = self.opened, order = self.order, removed = self.removed
        let all = unlocked.keys.map { LibraryApp(name: $0, copy: copy(of: $0)) }
            .filter { FileManager.default.fileExists(atPath: $0.copy.path) }
            .sorted { (opened[$0.name] ?? .distantPast, $1.name) > (opened[$1.name] ?? .distantPast, $0.name) }
        let known = Set(all.map(\.name))
        // Applications added since then come first.
        apps = all.filter { !order.contains($0.name) } + order.compactMap { name in all.first { $0.name == name } }
        apps.removeAll { removed.contains($0.name) }
        hasRemoved = !known.isDisjoint(with: removed)
        isArranged = !order.isEmpty
        DispatchQueue.global(qos: .utility).async { [self] in
            let blocked = installedApps().compactMap { url -> (url: URL, info: AppInfo)? in
                guard let info = try? AppInspector.inspect(url), !known.contains(info.name),
                      info.supports(architecture: architecture), !info.runs(on: host, architecture: architecture) else { return nil }
                return (url, info)
            }
            let hidden = known.union(blocked.map(\.info.name))
            let suggestions = Suggestion.all.filter {
                !hidden.contains($0.name) && $0.link(for: host) != nil && AppInspector.isVersion(host, olderThan: AppInspector.parseVersion($0.minimum)!)
            }
            DispatchQueue.main.async { self.blocked = blocked; self.suggestions = suggestions }
        }
    }

    private func installedApps() -> [URL] {
        let home = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Applications")
        return [URL(fileURLWithPath: "/Applications"), home]
            .flatMap { (try? FileManager.default.contentsOfDirectory(at: $0, includingPropertiesForKeys: nil)) ?? [] }
            .filter { $0.pathExtension == "app" }
            .sorted { $0.lastPathComponent < $1.lastPathComponent }
    }

    private func markOpened(_ name: String) {
        opened[name] = Date()
        removed.removeAll { $0 == name }
    }

    func open(_ url: URL) {
        guard !isBusy else { return } // one application at a time
        show("Checking “\(url.lastPathComponent)”…")
        perform(url.lastPathComponent) { [self] in
            let file = (try? URL(resolvingAliasFileAt: url)) ?? url, folderSize = AppUnlocker.size(of: file)
            // A DMG or ZIP holds about three times its size.
            let bytes = folderSize > 0 ? folderSize : 3 * ((try? file.resourceValues(forKeys: [.fileSizeKey]).fileSize) ?? 0)
            let seconds = Double(bytes) / speed
            DispatchQueue.main.async { self.timeLeft = TimeLeft(bytes: bytes, speed: self.speed) }
            let unpacking: (Double) -> Void = { self.report("Unpacking “\(url.lastPathComponent)”…", 0.22 * $0) }
            if let result = try AppUnpacker.withApp(from: url, seconds: 0.22 * seconds, progress: unpacking, { try prepare($0, archive: $1, seconds: 0.78 * seconds) }) {
                try launch(result.copy, result.name, missing: result.missing)
            }
        }
    }

    func open(_ app: LibraryApp) {
        guard !isBusy, let record = unlocked[app.name] else { return }
        perform(app.name) { [self] in try launch(app.copy, app.name, missing: Array(record.dropFirst())) }
    }

    func chooseFile() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.applicationBundle, .diskImage, .zip]
        panel.message = "Choose an app that will not open, or the DMG or ZIP it came in."
        if panel.runModal() == .OK, let url = panel.url { open(url) }
    }

    private func perform(_ name: String, _ work: @escaping () throws -> Void) {
        isBusy = true
        DispatchQueue.global(qos: .userInitiated).async { [self] in
            do { try work() } catch { show("Could not open “\(name)”. \(error.localizedDescription)") }
            DispatchQueue.main.async { [self] in isBusy = false; progress = nil; refresh() }
        }
    }

    private func copy(of name: String) -> URL {
        folder.appendingPathComponent("Aplikacje/\(name).app")
    }

    private func isRunning(_ copy: URL) -> Bool {
        NSWorkspace.shared.runningApplications.contains {
            $0.bundleURL?.resolvingSymlinksInPath().path == copy.resolvingSymlinksInPath().path
        }
    }

    /// Makes the unlocked copy, or returns nil when there is nothing to unlock.
    private func prepare(_ url: URL, archive: URL?, seconds: TimeInterval) throws -> (copy: URL, name: String, missing: [String])? {
        let app = try AppInspector.inspect(url)
        guard app.supports(architecture: architecture) else {
            show("\(app.name) is made for another type of processor and will not run on this Mac. Look for an Intel version.")
            return nil
        }
        if app.runs(on: host, architecture: architecture) {
            if let archive = archive {
                show("\(app.name) supports your macOS, so it does not need OldGold. Opening the file so you can install it.")
                NSWorkspace.shared.open(archive)
                return nil
            }
            show("\(app.name) supports your macOS, so it opens as usual.")
            NSWorkspace.shared.openApplication(at: url, configuration: NSWorkspace.OpenConfiguration()) { [weak self] _, error in
                if let error = error { self?.show(error.localizedDescription) }
            }
            return nil
        }
        // The same copy again keeps its signature, so macOS does not ask for the saved passwords anew.
        let copy = self.copy(of: app.name), oldGold = Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") ?? ""
        let version = "\(app.version), OldGold \(oldGold)"
        if let record = unlocked[app.name], record.first == version, FileManager.default.fileExists(atPath: copy.path) {
            return (copy, app.name, Array(record.dropFirst()))
        }
        guard !isRunning(copy) else { throw CommandError(errorDescription: "Close \(app.name) first.") }
        unlocked[app.name] = nil
        let result = try AppUnlocker.unlock(url, into: folder.appendingPathComponent("Aplikacje"), host: host, architecture: architecture, seconds: seconds) { step, done in
            self.report("\(app.name): \(step)", 0.22 + 0.78 * done)
        }
        DispatchQueue.main.async { if let speed = self.timeLeft?.speed() { self.speed = speed } }
        unlocked[app.name] = [version] + result.missing
        return (result.copy, app.name, result.missing)
    }

    /// Opens the copy, then watches whether it is still there after a while.
    private func launch(_ copy: URL, _ name: String, missing: [String]) throws {
        guard !isRunning(copy) else {
            try AppUnlocker.run("/usr/bin/open", ["-a", copy.path]) // brings its window back
            markOpened(name)
            return show("\(name) is already open.")
        }
        show("Opening \(name)…")
        let log = folder.appendingPathComponent("\(name).log")
        let system = ProcessInfo.processInfo.operatingSystemVersionString
        try Data("macOS: \(system)\nMissing in this system: \(missing.joined(separator: ", "))\n\n".utf8).write(to: log)
        var arguments: [String] = []
        let frameworks = copy.appendingPathComponent("Contents/Frameworks")
        let isChromium = ((try? FileManager.default.contentsOfDirectory(atPath: frameworks.path)) ?? []).contains {
            FileManager.default.fileExists(atPath: frameworks.appendingPathComponent("\($0)/Resources/chrome_100_percent.pak").path)
        }
        if isChromium { // Electron apps and browsers such as Chrome
            // Its own data folder keeps the data of the older installed version safe.
            arguments = ["--user-data-dir=\(folder.appendingPathComponent("Dane/\(name)").path)", "--enable-logging=stderr"]
        }
        do {
            try AppUnlocker.run("/usr/bin/open", ["-n", "-a", copy.path, "--stdout", log.path, "--stderr", log.path, "--args"] + arguments)
        } catch { // macOS still refuses, or its `open` has no log options: start the program inside directly
            guard let program = Bundle(url: copy)?.executableURL else { throw error }
            let output = try FileHandle(forWritingTo: log), process = Process()
            output.seekToEndOfFile()
            output.write(Data("open: \(error.localizedDescription)\n\n".utf8))
            process.executableURL = program
            process.arguments = arguments
            process.standardOutput = output
            process.standardError = output
            try process.run()
        }
        markOpened(name)
        Thread.sleep(forTimeInterval: 20)
        guard !isRunning(copy) else { return show("\(name) is running.") }
        show("\(name) closed right away. The error is in the file “\(name).log”.")
        NSWorkspace.shared.activateFileViewerSelecting([log])
    }

    private func report(_ step: String, _ done: Double) {
        DispatchQueue.main.async { [self] in status = step; progress = done; finish = timeLeft?.finish(done: done) }
    }

    /// Every message also goes to OldGold.log, because an app that fails early has no log of its own.
    private func show(_ text: String) {
        DispatchQueue.main.async { [self] in
            status = text
            progress = nil
            let log = folder.appendingPathComponent("OldGold.log")
            let earlier = ((try? Data(contentsOf: log)) ?? Data()).suffix(100_000)
            try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            try? (earlier + Data("\(Date()) \(text)\n".utf8)).write(to: log)
        }
    }
}
