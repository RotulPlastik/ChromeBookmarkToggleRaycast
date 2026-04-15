#!/usr/bin/swift

import AppKit
import ApplicationServices
import Foundation

let chromeBundleIdentifier = "com.google.Chrome"
let bookmarksButtonTerm = "bookmarks"
let bookmarksAndListsTerm = "bookmarks and lists"
let searchDepthLimit = 12
let fullscreenToolbarRevealTimeout: TimeInterval = 0.8
let fullscreenToolbarPollInterval: useconds_t = 40_000
let fullscreenAttribute = "AXFullScreen"

func fail(_ message: String) -> Never {
    print(message)
    exit(1)
}

func attributeValue(_ element: AXUIElement, _ attribute: String) -> CFTypeRef? {
    var value: CFTypeRef?
    let result = AXUIElementCopyAttributeValue(element, attribute as CFString, &value)
    return result == .success ? value : nil
}

func stringValue(_ rawValue: CFTypeRef?) -> String? {
    switch rawValue {
    case let value as String:
        return value
    case let value as NSString:
        return value as String
    case let value as NSNumber:
        return value.stringValue
    default:
        return nil
    }
}

func boolValue(_ rawValue: CFTypeRef?) -> Bool? {
    switch rawValue {
    case let value as Bool:
        return value
    case let value as NSNumber:
        return value.boolValue
    default:
        return nil
    }
}

func elementValue(_ element: AXUIElement, _ attribute: String) -> AXUIElement? {
    guard let value = attributeValue(element, attribute),
          CFGetTypeID(value) == AXUIElementGetTypeID() else {
        return nil
    }

    return unsafeBitCast(value, to: AXUIElement.self)
}

func normalizedString(_ value: CFTypeRef?) -> String? {
    stringValue(value)?
        .trimmingCharacters(in: .whitespacesAndNewlines)
        .lowercased()
}

func pointValue(_ rawValue: CFTypeRef?) -> CGPoint? {
    guard let rawValue,
          CFGetTypeID(rawValue) == AXValueGetTypeID() else {
        return nil
    }

    let axValue = unsafeBitCast(rawValue, to: AXValue.self)
    guard AXValueGetType(axValue) == .cgPoint else {
        return nil
    }

    var point = CGPoint.zero
    guard AXValueGetValue(axValue, .cgPoint, &point) else {
        return nil
    }

    return point
}

func sizeValue(_ rawValue: CFTypeRef?) -> CGSize? {
    guard let rawValue,
          CFGetTypeID(rawValue) == AXValueGetTypeID() else {
        return nil
    }

    let axValue = unsafeBitCast(rawValue, to: AXValue.self)
    guard AXValueGetType(axValue) == .cgSize else {
        return nil
    }

    var size = CGSize.zero
    guard AXValueGetValue(axValue, .cgSize, &size) else {
        return nil
    }

    return size
}

func elementStrings(_ element: AXUIElement) -> [String] {
    let attributes = [
        kAXTitleAttribute as String,
        kAXDescriptionAttribute as String,
        kAXHelpAttribute as String,
        kAXIdentifierAttribute as String,
        kAXValueAttribute as String,
    ]

    return attributes.compactMap { attribute in
        normalizedString(attributeValue(element, attribute))
    }
}

func elementRole(_ element: AXUIElement) -> String {
    stringValue(attributeValue(element, kAXRoleAttribute as String)) ?? ""
}

func deduplicatedElements(_ elements: [AXUIElement]) -> [AXUIElement] {
    var seen = Set<CFHashCode>()
    var deduplicated: [AXUIElement] = []

    for element in elements {
        let hash = CFHash(element)
        if seen.insert(hash).inserted {
            deduplicated.append(element)
        }
    }

    return deduplicated
}

func childElements(_ element: AXUIElement) -> [AXUIElement] {
    let visibleChildren = attributeValue(element, kAXVisibleChildrenAttribute as String) as? [AXUIElement] ?? []
    let children = attributeValue(element, kAXChildrenAttribute as String) as? [AXUIElement] ?? []

    return deduplicatedElements(visibleChildren + children)
}

func firstMatch(
    in element: AXUIElement,
    depth: Int = 0,
    predicate: (AXUIElement) -> Bool
) -> AXUIElement? {
    if predicate(element) {
        return element
    }

    if depth >= searchDepthLimit {
        return nil
    }

    for child in childElements(element) {
        if let match = firstMatch(in: child, depth: depth + 1, predicate: predicate) {
            return match
        }
    }

    return nil
}

func focusedWindow(for appElement: AXUIElement) -> AXUIElement? {
    if let window = elementValue(appElement, kAXFocusedWindowAttribute as String) {
        return window
    }

    if let window = elementValue(appElement, kAXMainWindowAttribute as String) {
        return window
    }

    if let windows = attributeValue(appElement, kAXWindowsAttribute as String) as? [AXUIElement] {
        return windows.first
    }

    return nil
}

func windowFrame(_ window: AXUIElement) -> CGRect? {
    guard let origin = pointValue(attributeValue(window, kAXPositionAttribute as String)),
          let size = sizeValue(attributeValue(window, kAXSizeAttribute as String)) else {
        return nil
    }

    return CGRect(origin: origin, size: size)
}

func isFullscreen(_ window: AXUIElement) -> Bool {
    boolValue(attributeValue(window, fullscreenAttribute)) ?? false
}

func findToolbar(in root: AXUIElement) -> AXUIElement? {
    firstMatch(in: root) { element in
        elementRole(element) == (kAXToolbarRole as String)
    }
}

func isBookmarksButton(_ element: AXUIElement) -> Bool {
    let actionableRoles: Set<String> = [
        kAXButtonRole as String,
        kAXMenuButtonRole as String,
        kAXPopUpButtonRole as String,
        kAXCheckBoxRole as String,
        kAXRadioButtonRole as String,
    ]
    let role = elementRole(element)
    guard actionableRoles.contains(role) else {
        return false
    }

    let strings = elementStrings(element)
    return strings.contains(bookmarksButtonTerm)
        || strings.contains(bookmarksAndListsTerm)
        || strings.contains(where: { $0.contains(bookmarksButtonTerm) })
        || strings.contains(where: { $0.contains(bookmarksAndListsTerm) })
}

func findBookmarksButton(in root: AXUIElement) -> AXUIElement? {
    if let toolbar = findToolbar(in: root),
       let button = firstMatch(in: toolbar, predicate: isBookmarksButton) {
        return button
    }

    return firstMatch(in: root, predicate: isBookmarksButton)
}

func revealFullscreenToolbar(
    in window: AXUIElement,
    appElement: AXUIElement
) -> AXUIElement? {
    guard isFullscreen(window),
          let frame = windowFrame(window),
          frame.width > 0,
          frame.height > 0 else {
        return nil
    }

    let revealPoint = CGPoint(
        x: frame.midX,
        y: max(frame.minY + 2, 1)
    )

    let originalCursorLocation = CGEvent(source: nil)?.location

    guard CGWarpMouseCursorPosition(revealPoint) == .success else {
        return nil
    }

    defer {
        if let originalCursorLocation {
            _ = CGWarpMouseCursorPosition(originalCursorLocation)
        }
    }

    let deadline = Date().addingTimeInterval(fullscreenToolbarRevealTimeout)
    repeat {
        if let bookmarksButton = findBookmarksButton(in: window) ?? findBookmarksButton(in: appElement) {
            return bookmarksButton
        }

        usleep(fullscreenToolbarPollInterval)
    } while Date() < deadline

    return nil
}

guard AXIsProcessTrusted() else {
    fail("Accessibility access is required for the app running this command.")
}

guard let chromeApp = NSRunningApplication.runningApplications(
    withBundleIdentifier: chromeBundleIdentifier
).first else {
    fail("Chrome is not running")
}

chromeApp.activate()

let appElement = AXUIElementCreateApplication(chromeApp.processIdentifier)

guard let initialWindow = focusedWindow(for: appElement) else {
    fail("No Chrome window found")
}

let bookmarksButton =
    findBookmarksButton(in: initialWindow)
    ?? findBookmarksButton(in: appElement)
    ?? revealFullscreenToolbar(in: initialWindow, appElement: appElement)

guard let bookmarksButton else {
    fail("Bookmarks toolbar button not found. Keep the Bookmarks button visible in Chrome's toolbar and try again.")
}

guard AXUIElementPerformAction(bookmarksButton, kAXPressAction as CFString) == .success else {
    fail("Could not press Chrome's Bookmarks button")
}
