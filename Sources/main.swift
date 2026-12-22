import AppKit
import SwiftUI

/// Takes files dropped anywhere in the window. The visible part is the SwiftUI view inside.
final class DropView: NSView {
    private let library: Library

    init(_ library: Library) {
        self.library = library
        super.init(frame: .zero)
        registerForDraggedTypes([.fileURL])
        let content = NSHostingView(rootView: RootView(library: library))
        content.autoresizingMask = [.width, .height]
        content.frame = bounds
        addSubview(content)
    }

    required init?(coder: NSCoder) { fatalError("not used") }

    private func droppedURL(_ sender: NSDraggingInfo) -> URL? {
        sender.draggingPasteboard.readObjects(forClasses: [NSURL.self], options: [.urlReadingFileURLsOnly: true])?.first as? URL
    }

    override func draggingEntered(_ sender: NSDraggingInfo) -> NSDragOperation {
        guard !library.isBusy, droppedURL(sender) != nil else { return [] }
        library.isDropTarget = true
        return .copy
    }

    override func draggingExited(_ sender: NSDraggingInfo?) { library.isDropTarget = false }
    override func draggingEnded(_ sender: NSDraggingInfo) { library.isDropTarget = false }

    override func performDragOperation(_ sender: NSDraggingInfo) -> Bool {
        guard !library.isBusy, let url = droppedURL(sender) else { return false }
        library.open(url)
        return true
    }
}

final class AppDelegate: NSObject, NSApplicationDelegate {
    private let library = Library()
    private var window: NSWindow!

    // Not "did": files dropped on the icon arrive before the launch is finished.
    func applicationWillFinishLaunching(_ notification: Notification) {
        let menu = NSMenu(), item = NSMenuItem(), appMenu = NSMenu()
        appMenu.addItem(withTitle: "Quit OldGold", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
        item.submenu = appMenu
        menu.addItem(item)
        NSApp.mainMenu = menu
        NSApp.appearance = NSAppearance(named: .darkAqua)

        window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 1080, height: 700),
                          styleMask: [.titled, .closable, .miniaturizable, .resizable], backing: .buffered, defer: false)
        window.title = "OldGold"
        window.titlebarAppearsTransparent = true
        window.backgroundColor = NSColor(Theme.bar)
        window.contentMinSize = NSSize(width: 640, height: 440)
        window.contentView = DropView(library)
        window.center()
        window.isReleasedWhenClosed = false
        window.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
    }

    /// Also reached by dropping on the Dock icon.
    func application(_ sender: NSApplication, openFiles filenames: [String]) {
        if let path = filenames.first { library.open(URL(fileURLWithPath: path)) }
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { true }
}

let application = NSApplication.shared
let delegate = AppDelegate()
application.delegate = delegate
application.setActivationPolicy(.regular)
application.run()
