import Foundation

enum ResponseMode: String, CaseIterable, Codable {
    case lite = "Lite"
    case max = "Max"
}

enum LauncherPresentation {
    case compact
    case expanded
}

enum ContextSourceKind: String, Codable {
    case currentWindow
    case screenshot
}

struct CapturedContext: Identifiable {
    let id = UUID()
    var source: ContextSourceKind
    var capturedAt: Date
    var appName: String
    var bundleID: String
    var windowTitle: String
    var pageURL: String?
    var axContent: String
    var screenshotURL: URL?

    var titleLine: String {
        let window = windowTitle.trimmingCharacters(in: .whitespacesAndNewlines)
        return window.isEmpty ? appName : "\(appName) - \(window)"
    }

    var subtitle: String {
        switch source {
        case .currentWindow:
            return "AXTree context ready"
        case .screenshot:
            return "Screenshot + AXTree context ready"
        }
    }
}

struct ConversationMessage: Identifiable, Equatable {
    enum Role: String {
        case user
        case assistant
    }

    let id: UUID
    let role: Role
    var content: String
    var isStreaming: Bool

    init(id: UUID = UUID(), role: Role, content: String, isStreaming: Bool = false) {
        self.id = id
        self.role = role
        self.content = content
        self.isStreaming = isStreaming
    }
}
