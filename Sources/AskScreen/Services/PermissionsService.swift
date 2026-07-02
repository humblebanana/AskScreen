import AppKit
import ApplicationServices
import CoreGraphics
import Foundation

enum PermissionKind {
    case accessibility
    case screenRecording
}

struct PermissionStatus {
    var accessibilityGranted: Bool
    var screenRecordingGranted: Bool
}

enum PermissionService {
    static func snapshot() -> PermissionStatus {
        PermissionStatus(
            accessibilityGranted: AXIsProcessTrusted(),
            screenRecordingGranted: CGPreflightScreenCaptureAccess()
        )
    }

    static func requestAccessibility() {
        let options: NSDictionary = [
            kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String: true
        ]
        _ = AXIsProcessTrustedWithOptions(options)
    }

    static func requestScreenRecording() {
        _ = CGRequestScreenCaptureAccess()
    }

    static func openSystemSettings(for permission: PermissionKind) {
        let rawURL: String
        switch permission {
        case .accessibility:
            rawURL = "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility"
        case .screenRecording:
            rawURL = "x-apple.systempreferences:com.apple.preference.security?Privacy_ScreenCapture"
        }
        guard let url = URL(string: rawURL) else { return }
        NSWorkspace.shared.open(url)
    }
}
