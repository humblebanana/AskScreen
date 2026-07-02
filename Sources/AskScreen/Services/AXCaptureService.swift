import AppKit
import ApplicationServices
import Foundation

struct AXSnapshot {
    let appName: String
    let bundleID: String
    let pid: Int
    let windowTitle: String
    let pageURL: String?
    let lines: [String]
    let timedOut: Bool
}

enum AXCaptureError: LocalizedError {
    case permissionDenied
    case missingFrontmostApplication
    case missingWindow
    case skippedSelf

    var errorDescription: String? {
        switch self {
        case .permissionDenied:
            return "Accessibility permission is required before AskScreen can read the active window."
        case .missingFrontmostApplication:
            return "AskScreen could not determine the frontmost application."
        case .missingWindow:
            return "AskScreen could not find a readable frontmost window."
        case .skippedSelf:
            return "AskScreen ignores its own window. Switch to another app and try again."
        }
    }
}

private func axValue(_ element: AXUIElement, _ attribute: String) -> CFTypeRef? {
    var value: CFTypeRef?
    return AXUIElementCopyAttributeValue(element, attribute as CFString, &value) == .success ? value : nil
}

private func axChildren(_ element: AXUIElement) -> [AXUIElement] {
    (axValue(element, kAXChildrenAttribute) as? [AXUIElement]) ?? []
}

private func axString(_ element: AXUIElement, _ attribute: String) -> String? {
    axValue(element, attribute) as? String
}

private func axRole(_ element: AXUIElement) -> String {
    axString(element, kAXRoleAttribute) ?? ""
}

private struct TextNode {
    let title: String?
    let value: String?
    let description: String?

    var bestText: String? {
        [value, title, description]
            .compactMap { $0?.trimmingCharacters(in: .whitespacesAndNewlines) }
            .first { !$0.isEmpty }
    }
}

private final class AXTreeExtractor {
    private static let skipRoles: Set<String> = [
        "AXMenuBar", "AXMenuBarItem", "AXMenu", "AXMenuItem",
        "AXDockItem", "AXScrollBar", "AXSplitter", "AXUnknown"
    ]

    private static let leafRoles: Set<String> = [
        "AXStaticText", "AXTextField", "AXTextArea", "AXComboBox", "AXSearchField"
    ]

    private let deadline: Date
    private var visited: [AXUIElement] = []
    private(set) var timedOut = false

    init(timeout: TimeInterval) {
        deadline = Date(timeIntervalSinceNow: timeout)
    }

    func extract(from root: AXUIElement) -> [TextNode] {
        var result: [TextNode] = []
        var queue: [(AXUIElement, Int)] = [(root, 0)]

        while !queue.isEmpty {
            if Date() > deadline {
                timedOut = true
                break
            }

            let (element, _) = queue.removeFirst()
            if visited.contains(where: { CFEqual($0, element) }) { continue }
            visited.append(element)

            let role = axRole(element)
            if Self.skipRoles.contains(role) { continue }

            let node = TextNode(
                title: axString(element, kAXTitleAttribute),
                value: axString(element, kAXValueAttribute),
                description: axString(element, kAXDescriptionAttribute)
            )

            if node.bestText != nil {
                result.append(node)
            }

            if Self.leafRoles.contains(role) { continue }
            for child in axChildren(element) {
                queue.append((child, 0))
            }
        }

        return result
    }
}

private enum BrowserURLExtractor {
    private static let supportedBundles: Set<String> = [
        "com.google.Chrome", "com.google.Chrome.canary",
        "com.apple.Safari", "org.mozilla.firefox",
        "com.brave.Browser", "com.microsoft.edgemac",
        "com.vivaldi.Vivaldi", "company.thebrowser.Browser"
    ]

    static func pageURL(bundleID: String, window: AXUIElement) -> String? {
        guard supportedBundles.contains(bundleID) else { return nil }
        if let url = axString(window, "AXDocument"), url.hasPrefix("http") {
            return url
        }
        return search(window, depth: 0)
    }

    private static func search(_ element: AXUIElement, depth: Int) -> String? {
        if depth > 8 { return nil }

        let role = axRole(element)
        if role == "AXTextField" || role == "AXComboBox" || role == "AXSearchField" {
            if let value = axString(element, kAXValueAttribute),
               value.hasPrefix("http") || value.contains(".com") || value.contains(".org") {
                return value
            }
        }

        if role == "AXWebArea",
           let document = axString(element, "AXURL") ?? axString(element, "AXDocument"),
           document.hasPrefix("http") {
            return document
        }

        for child in axChildren(element) {
            if let url = search(child, depth: depth + 1) {
                return url
            }
        }

        return nil
    }
}

enum AXCaptureService {
    static func captureFrontmost() throws -> AXSnapshot {
        guard AXIsProcessTrusted() else {
            throw AXCaptureError.permissionDenied
        }

        guard let app = NSWorkspace.shared.frontmostApplication else {
            throw AXCaptureError.missingFrontmostApplication
        }

        let bundleID = app.bundleIdentifier ?? ""
        let appName = app.localizedName ?? "Unknown App"
        if bundleID == "com.local.AskScreen" || appName == "AskScreen" {
            throw AXCaptureError.skippedSelf
        }

        let appElement = AXUIElementCreateApplication(app.processIdentifier)
        AXUIElementSetAttributeValue(appElement, "AXEnhancedUserInterface" as CFString, true as CFTypeRef)

        let window: AXUIElement
        let windowTitle: String

        if let focusedWindowRef = axValue(appElement, kAXFocusedWindowAttribute) {
            let focusedWindow = unsafeBitCast(focusedWindowRef, to: AXUIElement.self)
            window = focusedWindow
            windowTitle = axString(focusedWindow, kAXTitleAttribute) ?? appName
        } else if let windows = axValue(appElement, kAXWindowsAttribute) as? [AXUIElement],
                  let firstWindow = windows.first {
            window = firstWindow
            windowTitle = axString(firstWindow, kAXTitleAttribute) ?? appName
        } else {
            throw AXCaptureError.missingWindow
        }

        let extractor = AXTreeExtractor(timeout: 10)
        let nodes = extractor.extract(from: window)

        var seen = Set<String>()
        let lines = nodes.compactMap { node -> String? in
            guard let text = node.bestText, seen.insert(text).inserted else { return nil }
            return text
        }

        return AXSnapshot(
            appName: appName,
            bundleID: bundleID,
            pid: Int(app.processIdentifier),
            windowTitle: windowTitle,
            pageURL: BrowserURLExtractor.pageURL(bundleID: bundleID, window: window),
            lines: lines,
            timedOut: extractor.timedOut
        )
    }
}
