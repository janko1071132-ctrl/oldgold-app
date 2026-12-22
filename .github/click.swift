// Clicks the button with the given label in OldGold's window: click "Open Claude"
// Not AppleScript, because it cannot read the labels SwiftUI gives.
import AppKit

func value(_ element: AXUIElement, _ name: String) -> AnyObject? {
    var result: AnyObject?
    AXUIElementCopyAttributeValue(element, name as CFString, &result)
    return result
}

func labels(_ element: AXUIElement) -> [String] {
    [kAXDescriptionAttribute, kAXTitleAttribute, "AXAttributedDescription"].compactMap {
        let label = value(element, $0)
        return label as? String ?? (label as? NSAttributedString)?.string
    }
}

func buttons(_ element: AXUIElement) -> [AXUIElement] {
    let own = ["AXButton", "AXRadioButton"].contains(value(element, kAXRoleAttribute) as? String ?? "") ? [element] : []
    return own + (value(element, kAXChildrenAttribute) as? [AXUIElement] ?? []).flatMap(buttons)
}

let target = CommandLine.arguments[1]
guard let process = NSRunningApplication.runningApplications(withBundleIdentifier: "local.oldgold").first else { fatalError("OldGold is not running") }
let app = AXUIElementCreateApplication(process.processIdentifier)
let found = (value(app, kAXWindowsAttribute) as? [AXUIElement] ?? []).flatMap(buttons)
guard let button = found.first(where: { labels($0).contains(target) }) else {
    print("no button \(target), trusted: \(AXIsProcessTrusted()), found: \(found.map(labels))")
    exit(1)
}
let result = AXUIElementPerformAction(button, kAXPressAction as CFString)
print("clicked \(target): \(result.rawValue)")
exit(result == .success ? 0 : 1)
