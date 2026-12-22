import Foundation

/// Marks what this macOS lacks as optional in a 64-bit Mach-O file. dyld then fills the gap with
/// a null pointer instead of refusing to start the program.
struct MachOPatcher {
    /// Whether a system library, or a symbol in it, exists here. Symbols come without the leading underscore.
    let isAvailable: (_ library: String, _ symbol: String?) -> Bool
    /// OldGold's own library with parts that this macOS lacks. It also passes on everything from CoreFoundation, so it
    /// can take its place: programs have no free space for one more library.
    var replacements: (path: String, has: (_ symbol: String) -> Bool)?
    private(set) var usesReplacements = false
    /// A file that asks for a newer macOS than this gets it lowered; macOS checks it as well as Info.plist.
    let system: UInt32
    private(set) var missing: [String] = []

    init(host: OperatingSystemVersion, isAvailable: @escaping (String, String?) -> Bool) {
        system = UInt32(host.majorVersion << 16 | host.minorVersion << 8 | host.patchVersion)
        self.isAvailable = isAvailable
    }

    /// Returns true when the file was changed.
    mutating func patch(_ data: inout Data) -> Bool {
        guard data.count >= 32, data.read32(0) == 0xFEED_FACF else { return false }
        let before = missing.count
        var lowered = false
        var libraries: [String] = [], offset = 32
        var coreFoundation: Int?
        var chained: Int?, binds: [(Int, Int)] = []

        for _ in 0..<data.read32(16) {
            guard offset + 8 <= data.count else { return false }
            let command = data.read32(offset), size = Int(data.read32(offset + 4))
            guard size >= 8, offset + size <= data.count else { return false }
            switch command {
            case 0xC, 0x8000_0018, 0x8000_001F, 0x20, 0x8000_0023: // every way to load a library, in ordinal order
                let name = data.string(offset + Int(data.read32(offset + 8)))
                libraries.append(name)
                if name == Self.coreFoundation, size > 24 + (replacements?.path.utf8.count ?? 0) { coreFoundation = offset }
                if command != 0x8000_0018, isSystem(name), !isAvailable(name, nil) {
                    data.write32(0x8000_0018, at: offset) // LC_LOAD_WEAK_DYLIB
                    missing.append(name)
                }
            case 0x24, 0x32: // LC_VERSION_MIN_MACOSX, LC_BUILD_VERSION
                let at = offset + (command == 0x24 ? 8 : 12)
                if data.read32(at) > system {
                    data.write32(system & 0xFFFF_0000, at: at)
                    lowered = true
                }
            case 0x8000_0034: // LC_DYLD_CHAINED_FIXUPS
                chained = Int(data.read32(offset + 8))
            case 0x22, 0x8000_0022: // LC_DYLD_INFO
                binds = [16, 32].map { (Int(data.read32(offset + $0)), Int(data.read32(offset + $0 + 4))) }
            default: break
            }
            offset += size
        }
        if let start = chained { patchChainedImports(&data, start, libraries, canReplace: coreFoundation != nil) }
        if usesReplacements, let at = coreFoundation, let path = replacements?.path {
            let room = Int(data.read32(at + 4)) - 24
            data.replaceSubrange(at + 24..<at + 24 + room, with: Data(path.utf8) + Data(count: room - path.utf8.count))
            data.write32(24, at: at + 8)
        }
        for (start, size) in binds { patchBindOpcodes(&data, start, size, libraries) }
        return lowered || missing.count > before
    }

    private static let coreFoundation = "/System/Library/Frameworks/CoreFoundation.framework/Versions/A/CoreFoundation"

    private func isSystem(_ library: String) -> Bool {
        library.hasPrefix("/usr/lib/") || library.hasPrefix("/System/")
    }

    /// True when the import has to become optional; records it.
    private mutating func isMissing(_ symbol: String, _ ordinal: Int, _ libraries: [String]) -> Bool {
        guard ordinal >= 1, ordinal <= libraries.count, isSystem(libraries[ordinal - 1]) else { return false }
        // dlsym adds the underscore itself, so it cannot find dyld_stub_binder, which every macOS has.
        guard symbol.hasPrefix("_") else { return false }
        let library = libraries[ordinal - 1]
        guard !isAvailable(library, String(symbol.dropFirst())) else { return false }
        missing.append("\(symbol) (\((library as NSString).lastPathComponent))")
        return true
    }

    private mutating func patchChainedImports(_ data: inout Data, _ start: Int, _ libraries: [String], canReplace: Bool) {
        guard start + 28 <= data.count, data.read32(start + 24) == 0 else { return } // compressed names are never used in practice
        let imports = start + Int(data.read32(start + 8)), names = start + Int(data.read32(start + 12))
        let format = data.read32(start + 20)
        let stride = format == 1 ? 4 : format == 2 ? 8 : 16
        // Formats 1 and 2: ordinal 8 bits, weak 1, name 23. Format 3: ordinal 16, weak 1, unused 15, name 32.
        let weak: UInt32 = format == 3 ? 1 << 16 : 1 << 8
        for index in 0..<Int(data.read32(start + 16)) {
            let at = imports + index * stride, entry = data.read32(at)
            let name = data.string(names + Int(format == 3 ? data.read32(at + 4) : entry >> 9))
            if entry & weak == 0, isMissing(name, Int(entry & (weak - 1)), libraries) {
                data.write32(entry | weak, at: at)
                // The first reference counts from 1. It stays optional, so nothing gets worse if the library is lost.
                if canReplace, let ours = libraries.firstIndex(of: Self.coreFoundation), replacements?.has(String(name.dropFirst())) == true {
                    data.write32(entry & ~(weak - 1) | weak | UInt32(ours + 1), at: at)
                    usesReplacements = true
                }
            }
        }
    }

    private mutating func patchBindOpcodes(_ data: inout Data, _ start: Int, _ size: Int, _ libraries: [String]) {
        var at = start, ordinal = 0
        let end = min(start + size, data.count)
        func number() -> Int { // unsigned LEB128; signed values only need skipping
            var value = 0, shift = 0
            while at < end {
                let byte = Int(data[at])
                at += 1
                if shift < 57 { value |= (byte & 0x7F) << shift }
                shift += 7
                if byte & 0x80 == 0 { break }
            }
            return value
        }
        while at < end {
            let position = at, byte = data[at], immediate = Int(byte & 0x0F)
            at += 1
            switch byte & 0xF0 {
            case 0x10: ordinal = immediate
            case 0x20: ordinal = number()
            case 0x30: ordinal = 0 // self, main program or flat lookup
            case 0x40:
                let name = data.string(at)
                at += name.utf8.count + 1
                if immediate & 1 == 0, isMissing(name, ordinal, libraries) { data[position] = byte | 1 }
            case 0x60, 0x70, 0x80, 0xA0: _ = number()
            case 0xC0: _ = number(); _ = number()
            default: break
            }
        }
    }
}

private extension Data {
    func read32(_ at: Int) -> UInt32 {
        guard at >= 0, at + 4 <= count else { return 0 }
        var value: UInt32 = 0
        _ = Swift.withUnsafeMutableBytes(of: &value) { copyBytes(to: $0, from: at..<at + 4) }
        return UInt32(littleEndian: value)
    }

    mutating func write32(_ value: UInt32, at: Int) {
        Swift.withUnsafeBytes(of: value.littleEndian) { replaceSubrange(at..<at + 4, with: $0) }
    }

    func string(_ at: Int) -> String {
        guard at >= 0, at < count else { return "" }
        return String(decoding: self[at..<(self[at...].firstIndex(of: 0) ?? count)], as: UTF8.self)
    }
}
