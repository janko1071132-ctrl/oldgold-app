import Foundation

/// Finds the application behind whatever was dropped: the app itself, a desktop alias, a disk image, a zip or a folder.
enum AppUnpacker {
    /// `archive` is the dmg or zip the application came from. The application inside it is gone once `body` returns.
    static func withApp<T>(from dropped: URL, seconds: TimeInterval = 1, progress: @escaping (Double) -> Void = { _ in }, _ body: (_ app: URL, _ archive: URL?) throws -> T) throws -> T {
        let url = try URL(resolvingAliasFileAt: dropped).resolvingSymlinksInPath()
        let kind = url.pathExtension.lowercased()
        if kind == "app" { return try body(url, nil) }
        guard kind == "dmg" || kind == "zip" else { return try body(findApp(in: url), nil) }

        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("OldGold-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        // Not removeItem for a dmg: if detaching failed, it would walk into the mounted disk.
        defer { if kind == "dmg" { rmdir(folder.path) } else { try? FileManager.default.removeItem(at: folder) } }
        if kind == "zip" {
            // The last line of the listing ends like this: 5 files, 1234 bytes uncompressed, 567 bytes compressed:  54.1%
            let words = (try? AppUnlocker.run("/usr/bin/zipinfo", ["-t", url.path]))?.split(whereSeparator: \.isWhitespace) ?? []
            let size = words.firstIndex(of: "uncompressed,").flatMap { $0 >= 2 ? Int(words[$0 - 2]) : nil }
            try AppUnlocker.watching(folder, growTo: size ?? .max, progress) {
                try AppUnlocker.run("/usr/bin/ditto", ["-x", "-k", url.path, folder.path])
            }
            return try body(findApp(in: folder), url)
        }
        do {
            try AppUnlocker.guessing(seconds, progress) {
                try AppUnlocker.run("/usr/bin/hdiutil", ["attach", url.path, "-readonly", "-nobrowse", "-noautoopen", "-mountpoint", folder.path])
            }
        } catch { // for example a password or a licence to accept
            throw CommandError(errorDescription: "Double-click this file, then drag the icon from inside it here. \(error.localizedDescription)")
        }
        defer { _ = try? AppUnlocker.run("/usr/bin/hdiutil", ["detach", folder.path, "-force"]) }
        return try body(findApp(in: folder), url)
    }

    /// Looks in the folder and one level deeper. Links, such as the one to Applications, are not followed.
    private static func findApp(in folder: URL) throws -> URL {
        func contents(_ url: URL) -> [URL] {
            ((try? FileManager.default.contentsOfDirectory(at: url, includingPropertiesForKeys: nil, options: .skipsHiddenFiles)) ?? [])
                .filter { (try? $0.resourceValues(forKeys: [.isSymbolicLinkKey]).isSymbolicLink) == false }
        }
        let top = contents(folder)
        var apps = top.filter { $0.pathExtension == "app" }
        if apps.isEmpty { apps = top.flatMap(contents).filter { $0.pathExtension == "app" } }
        guard let app = apps.first else { throw InspectionError.notAnApplication }
        guard apps.count == 1 else {
            throw CommandError(errorDescription: "There are several apps inside. Drag here the icon of the one you want to open.")
        }
        return app
    }
}
