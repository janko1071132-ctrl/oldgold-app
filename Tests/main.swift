import Foundation

// Test runner without XCTest.
var failures = 0
func check(_ condition: Bool, _ name: String) {
    print(condition ? "ok   \(name)" : "FAIL \(name)")
    if !condition { failures += 1 }
}

let monterey = OperatingSystemVersion(majorVersion: 12, minorVersion: 7, patchVersion: 6)

func makeApp(_ name: String, minimum: String, executable: [UInt8]) throws -> URL {
    let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    let app = root.appendingPathComponent("\(name).app"), macOS = app.appendingPathComponent("Contents/MacOS")
    try FileManager.default.createDirectory(at: macOS, withIntermediateDirectories: true)
    let plist: [String: Any] = ["CFBundleExecutable": name, "LSMinimumSystemVersion": minimum]
    try PropertyListSerialization.data(fromPropertyList: plist, format: .xml, options: 0)
        .write(to: app.appendingPathComponent("Contents/Info.plist"))
    try Data(executable).write(to: macOS.appendingPathComponent(name))
    return app
}

let intel: [UInt8] = [0xCF, 0xFA, 0xED, 0xFE, 7, 0, 0, 1]
let arm: [UInt8] = [0xCF, 0xFA, 0xED, 0xFE, 12, 0, 0, 1]
var universal: [UInt8] = [0xCA, 0xFE, 0xBA, 0xBE, 0, 0, 0, 2]
universal += [1, 0, 0, 7] + [UInt8](repeating: 0, count: 16) + [1, 0, 0, 12] + [UInt8](repeating: 0, count: 16)

let new = try AppInspector.inspect(makeApp("Nowa", minimum: "13.0", executable: universal))
let begin = Date()
var left = TimeLeft(bytes: 1_000_000_000, speed: 10_000_000)
check(left.finish(done: 0, now: begin) == begin + 100, "the first guess comes from the size")
check(left.finish(done: 0.5, now: begin + 50) == begin + 100, "going as expected keeps the guess")
check(left.finish(done: 0.75, now: begin + 175) == begin + 225, "going slower moves the end")
check(left.speed(now: begin + 225) == 5_000_000, "the next guess uses the real speed")
check(TimeLeft(bytes: 1_000_000, speed: 1).speed() == nil, "a small app does not change the usual speed")
check(TimeLeft.text(3) == "a few seconds left" && TimeLeft.text(41) == "about 40 sec left" && TimeLeft.text(59) == "about 1 min left" && TimeLeft.text(100) == "about 2 min left", "time left in words")

check(new.architectures == ["x86_64", "arm64"], "universal architectures")
check(!new.runs(on: monterey, architecture: "x86_64"), "13.0 is blocked on 12.7.6")
let old = try AppInspector.inspect(makeApp("Stara", minimum: "12.7", executable: intel))
check(old.runs(on: monterey, architecture: "x86_64"), "12.7 runs on 12.7.6")
let apple = try AppInspector.inspect(makeApp("Apple", minimum: "11.0", executable: arm))
check(!apple.supports(architecture: "x86_64"), "Apple silicon only is refused on Intel")
check((try? AppInspector.inspect(URL(fileURLWithPath: "/tmp/x.dmg"))) == nil, "non-app is refused")

// Everything that can be dropped leads to the same application.
let folder = try makeApp("Nowa", minimum: "13.0", executable: intel).deletingLastPathComponent()
let app = folder.appendingPathComponent("Nowa.app"), files = FileManager.default
let drops = files.temporaryDirectory.appendingPathComponent(UUID().uuidString)
try files.createDirectory(at: drops, withIntermediateDirectories: true)
try files.createSymbolicLink(at: folder.appendingPathComponent("Applications"), withDestinationURL: URL(fileURLWithPath: "/Applications"))
let zip = drops.appendingPathComponent("Nowa.zip"), dmg = drops.appendingPathComponent("Nowa.DMG")
try AppUnlocker.run("/usr/bin/ditto", ["-c", "-k", "--keepParent", app.path, zip.path])
try AppUnlocker.run("/usr/bin/hdiutil", ["create", "-srcfolder", folder.path, "-volname", "Nowa", drops.appendingPathComponent("temp.dmg").path])
try files.moveItem(at: drops.appendingPathComponent("temp.dmg"), to: dmg)
func alias(_ name: String, to target: URL) throws -> URL {
    let file = drops.appendingPathComponent(name)
    try URL.writeBookmarkData(target.bookmarkData(options: .suitableForBookmarkFile), to: file)
    return file
}
let link = drops.appendingPathComponent("link")
try files.createSymbolicLink(at: link, withDestinationURL: app)
for (drop, isArchive) in [(app, false), (folder, false), (link, false), (try alias("alias", to: app), false),
                          (zip, true), (dmg, true), (try alias("alias dmg", to: dmg), true)] {
    var inside: URL?
    let name: String? = try AppUnpacker.withApp(from: drop) { found, archive in
        inside = found
        check((archive != nil) == isArchive, "\(drop.lastPathComponent) archive")
        return try AppInspector.inspect(found).name
    }
    check(name == "Nowa", "\(drop.lastPathComponent) leads to the app")
    check(files.fileExists(atPath: inside!.path) == !isArchive, "\(drop.lastPathComponent) is cleaned up")
}
check(files.fileExists(atPath: zip.path) && files.fileExists(atPath: dmg.path), "dropped files stay")
check((try? AppUnpacker.withApp(from: drops) { _, _ in }) == nil, "folder without an app is refused")
try files.copyItem(at: app, to: folder.appendingPathComponent("Druga.app"))
check((try? AppUnpacker.withApp(from: folder) { _, _ in }) == nil, "two apps are refused")

// macOS itself has to agree to open the copy. Both the Info.plist and the program ask for macOS 99.
let source = drops.appendingPathComponent("main.c"), program = drops.appendingPathComponent("program")
try Data("#include <stdio.h>\nint main(int c, char **v) { return c > 1 && fopen(v[1], \"w\") ? 0 : 1; }".utf8).write(to: source)
try AppUnlocker.run("/usr/bin/xcrun", ["clang", "-arch", "x86_64", "-o", program.path, source.path])
try AppUnlocker.run("/usr/bin/xcrun", ["vtool", "-set-build-version", "macos", "99.0", "99.0", "-replace", "-output", program.path, program.path])
let future = try makeApp("Przyszla", minimum: "99.0", executable: [UInt8](Data(contentsOf: program)))
try files.setAttributes([.posixPermissions: 0o755], ofItemAtPath: future.appendingPathComponent("Contents/MacOS/Przyszla").path)
try AppUnlocker.sign(future)
// Programs for older systems import dyld_stub_binder, which dlsym cannot see. Changing them would break their signature.
let classic = drops.appendingPathComponent("classic")
try AppUnlocker.run("/usr/bin/xcrun", ["clang", "-arch", "x86_64", "-mmacosx-version-min=10.12", "-o", classic.path, source.path])
var classicData = try Data(contentsOf: classic), classicPatcher = MachOPatcher(host: monterey, isAvailable: AppUnlocker.isAvailable)
check(!classicPatcher.patch(&classicData), "a program without gaps stays unchanged")
func opens(_ app: URL) -> Bool {
    let flag = drops.appendingPathComponent(UUID().uuidString)
    do { try AppUnlocker.run("/usr/bin/open", ["-n", "-a", app.path, "--args", flag.path]) } catch { print(error.localizedDescription) }
    Thread.sleep(forTimeInterval: 3)
    return files.fileExists(atPath: flag.path)
}
check(!opens(future), "macOS refuses the original")
// Chrome comes with Finder attributes, which codesign does not accept.
try AppUnlocker.run("/usr/bin/xattr", ["-wx", "com.apple.FinderInfo", String(repeating: "00", count: 8) + "0400" + String(repeating: "00", count: 22), future.path])
let host = ProcessInfo.processInfo.operatingSystemVersion
let unlocked = try AppUnlocker.copy(future, into: drops.appendingPathComponent("kopie"), architecture: "x86_64")
let plist = unlocked.appendingPathComponent("Contents/Info.plist")
try Data(String(contentsOf: plist, encoding: .utf8).replacingOccurrences(of: "99.0", with: "12.0").utf8).write(to: plist)
try AppUnlocker.sign(unlocked)
print("opens with only Info.plist lowered: \(opens(unlocked))")
_ = try AppUnlocker.patch(unlocked, host: host, isAvailable: AppUnlocker.isAvailable)
try AppUnlocker.sign(unlocked)
check(opens(unlocked), "macOS opens the unlocked copy")

// Makes a copy of a real application as if this were macOS 12: named parts are really gone, not just optional.
// Arguments: the application, the folder for the copy.
if CommandLine.arguments.count > 2 {
    let gone = ["OBJC_CLASS_$_SMAppService", "OBJC_CLASS_$_NSPreviewRepresentingActivityItem", "kVTCompressionPropertyKey_ReferenceBufferCount"]
    let copy = try AppUnlocker.copy(URL(fileURLWithPath: CommandLine.arguments[1]), into: URL(fileURLWithPath: CommandLine.arguments[2]), architecture: "x86_64")
    let missing = try AppUnlocker.patch(copy, host: monterey) { library, symbol in
        !gone.contains(symbol ?? "") && AppUnlocker.isAvailable(library, symbol)
    }
    print("missing: \(missing)")
    check(gone.allSatisfy { name in missing.contains { $0.hasPrefix("_\(name) ") } }, "missing parts are found")
    check(try AppInspector.inspect(copy).runs(on: monterey, architecture: "x86_64"), "copy accepts macOS 12")

    func replace(_ old: String, _ new: String, in path: String) throws {
        let file = copy.appendingPathComponent(path)
        var data = try Data(contentsOf: file), found = 0
        while let range = data.range(of: Data(old.utf8 + [0])) {
            data.replaceSubrange(range, with: Data(new.utf8 + [0]))
            found += 1
        }
        check(found > 0 && old.utf8.count == new.utf8.count, "\(old) removed")
        let output = try FileHandle(forWritingTo: file)
        output.write(data)
        try output.close()
    }
    for name in gone {
        try replace("_\(name)", "_\(name.dropLast())~", in: "Contents/Frameworks/Electron Framework.framework/Versions/A/Electron Framework")
    }
    // This library does not exist in macOS 12, so the add-on that needs it cannot load there.
    try replace("/usr/lib/swift/libswift_StringProcessing.dylib", "/usr/lib/swift/libswift_StringProcessing.dyli~",
                in: "Contents/Resources/app.asar.unpacked/node_modules/@ant/claude-swift/build/Release/swift_addon.node")
    try AppUnlocker.sign(copy)
    print(copy.path)
}
exit(failures == 0 ? 0 : 1)
