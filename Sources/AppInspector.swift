import Foundation

/// What we need to know about a dropped application before deciding where to run it.
struct AppInfo {
    var name: String
    var version: String
    var minimumSystem: OperatingSystemVersion?
    var architectures: Set<String>

    /// Runs directly on a host with this version and architecture.
    func runs(on host: OperatingSystemVersion, architecture: String) -> Bool {
        guard supports(architecture: architecture) else { return false }
        guard let minimum = minimumSystem else { return true }
        return !AppInspector.isVersion(host, olderThan: minimum)
    }

    /// An empty set means the executable was not recognised, so we do not rule it out.
    func supports(architecture: String) -> Bool {
        architectures.isEmpty || architectures.contains(architecture)
    }
}

enum InspectionError: LocalizedError {
    case notAnApplication

    var errorDescription: String? {
        "There is no app here. Drop the icon of an app, or the DMG or ZIP it is in."
    }
}

enum AppInspector {
    static func inspect(_ url: URL) throws -> AppInfo {
        let contents = url.appendingPathComponent("Contents")
        guard url.pathExtension == "app",
              let data = try? Data(contentsOf: contents.appendingPathComponent("Info.plist")),
              let plist = try? PropertyListSerialization.propertyList(from: data, format: nil) as? [String: Any]
        else { throw InspectionError.notAnApplication }

        var architectures: Set<String> = []
        if let executable = plist["CFBundleExecutable"] as? String,
           let handle = try? FileHandle(forReadingFrom: contents.appendingPathComponent("MacOS/\(executable)")) {
            architectures = machOArchitectures(handle.readData(ofLength: 4096))
            try? handle.close()
        }
        return AppInfo(
            name: url.deletingPathExtension().lastPathComponent,
            version: ["CFBundleShortVersionString", "CFBundleVersion"].compactMap { plist[$0] as? String }.joined(separator: " "),
            minimumSystem: (plist["LSMinimumSystemVersion"] as? String).flatMap(parseVersion),
            architectures: architectures
        )
    }

    static func parseVersion(_ text: String) -> OperatingSystemVersion? {
        let parts = text.split(separator: ".").map { Int($0) }
        guard let first = parts.first, let major = first else { return nil }
        let minor = parts.count > 1 ? parts[1] ?? 0 : 0
        let patch = parts.count > 2 ? parts[2] ?? 0 : 0
        return OperatingSystemVersion(majorVersion: major, minorVersion: minor, patchVersion: patch)
    }

    static func isVersion(_ a: OperatingSystemVersion, olderThan b: OperatingSystemVersion) -> Bool {
        (a.majorVersion, a.minorVersion, a.patchVersion) < (b.majorVersion, b.minorVersion, b.patchVersion)
    }

    /// Reads CPU types from a thin or universal Mach-O header.
    static func machOArchitectures(_ data: Data) -> Set<String> {
        let bytes = [UInt8](data)
        func big(_ at: Int) -> UInt32? {
            guard at + 4 <= bytes.count else { return nil }
            return bytes[at..<at + 4].reduce(0) { $0 << 8 | UInt32($1) }
        }
        func name(_ cpu: UInt32) -> String? {
            switch cpu {
            case 0x0100_0007: return "x86_64"
            case 0x0100_000C: return "arm64"
            default: return nil
            }
        }
        guard let magic = big(0), let second = big(4) else { return [] }
        switch magic {
        case 0xCFFA_EDFE: // 64-bit thin, little-endian on disk
            return Set([name(second.byteSwapped)].compactMap { $0 })
        case 0xCAFE_BABE, 0xCAFE_BABF:
            let entrySize = magic == 0xCAFE_BABE ? 20 : 32
            return Set((0..<min(Int(second), 16)).compactMap { big(8 + $0 * entrySize).flatMap(name) })
        default:
            return []
        }
    }
}
