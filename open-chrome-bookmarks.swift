#!/usr/bin/swift

import AppKit
import ApplicationServices
import Foundation

let chromeBundleIdentifier = "com.google.Chrome"
let bookmarksButtonTerm = "bookmarks"
let searchDepthLimit = 12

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

func elementStrings(_ element: AXUIElement) -> [String] {
    let attributes = [
        kAXTitleAttribute as String,
        kAXDescriptionAttribute as String,
        kAXHelpAttribute as String,
        kAXIdentifierAttribute as String,
    ]

    return attributes.compactMap { attribute in
        normalizedString(attributeValue(element, attribute))
    }
}

func elementRole(_ element: AXUIElement) -> String {
    stringValue(attributeValue(element, kAXRoleAttribute as String)) ?? ""
}

func childElements(_ element: AXUIElement) -> [AXUIElement] {
    if let visibleChildren = attributeValue(element, kAXVisibleChildrenAttribute as String) as? [AXUIElement],
       !visibleChildren.isEmpty {
        return visibleChildren
    }

    return attributeValue(element, kAXChildrenAttribute as String) as? [AXUIElement] ?? []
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

func findToolbar(in root: AXUIElement) -> AXUIElement? {
    firstMatch(in: root) { element in
        elementRole(element) == (kAXToolbarRole as String)
    }
}

func findBookmarksButton(in root: AXUIElement) -> AXUIElement? {
    let actionableRoles: Set<String> = [
        kAXButtonRole as String,
        kAXMenuButtonRole as String,
        kAXPopUpButtonRole as String,
        kAXCheckBoxRole as String,
    ]

    let searchRoot = findToolbar(in: root) ?? root

    return firstMatch(in: searchRoot) { element in
        let role = elementRole(element)
        guard actionableRoles.contains(role) else {
            return false
        }

        let strings = elementStrings(element)
        return strings.contains(bookmarksButtonTerm)
            || strings.contains(where: { $0.contains(bookmarksButtonTerm) })
    }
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

guard let bookmarksButton = findBookmarksButton(in: initialWindow) ?? findBookmarksButton(in: appElement) else {
    fail("Bookmarks toolbar button not found. Keep the Bookmarks button visible in Chrome's toolbar and try again.")
}

guard AXUIElementPerformAction(bookmarksButton, kAXPressAction as CFString) == .success else {
    fail("Could not press Chrome's Bookmarks button")
}
