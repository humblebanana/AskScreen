import Carbon
import Foundation

enum CurrentWindowHotKeyOption: String, CaseIterable, Codable, Identifiable {
    case commandShiftSpace
    case commandShiftReturn
    case commandShiftA

    var id: String { rawValue }

    var keyCode: UInt32 {
        switch self {
        case .commandShiftSpace:
            return UInt32(kVK_Space)
        case .commandShiftReturn:
            return UInt32(kVK_Return)
        case .commandShiftA:
            return UInt32(kVK_ANSI_A)
        }
    }

    var modifiers: UInt32 {
        UInt32(cmdKey | shiftKey)
    }

    var keyCaps: [String] {
        switch self {
        case .commandShiftSpace:
            return ["⌘", "⇧", "Space"]
        case .commandShiftReturn:
            return ["⌘", "⇧", "Return"]
        case .commandShiftA:
            return ["⌘", "⇧", "A"]
        }
    }

    var title: String {
        keyCaps.joined(separator: " ")
    }

    var summary: String {
        switch self {
        case .commandShiftSpace:
            return "Matches the Spotlight-style trigger."
        case .commandShiftReturn:
            return "Safer fallback when Space is intercepted."
        case .commandShiftA:
            return "Easy alternative for global AXTree capture."
        }
    }

    var warning: String? {
        switch self {
        case .commandShiftSpace:
            return "macOS often reserves this for input-source switching. If it does not fire, disable that system shortcut or switch to Return / A."
        case .commandShiftReturn, .commandShiftA:
            return nil
        }
    }
}

enum ScreenshotHotKeyOption: String, CaseIterable, Codable, Identifiable {
    case commandShiftS
    case commandShiftD
    case commandShiftBackslash

    var id: String { rawValue }

    var keyCode: UInt32 {
        switch self {
        case .commandShiftS:
            return UInt32(kVK_ANSI_S)
        case .commandShiftD:
            return UInt32(kVK_ANSI_D)
        case .commandShiftBackslash:
            return UInt32(kVK_ANSI_Backslash)
        }
    }

    var modifiers: UInt32 {
        UInt32(cmdKey | shiftKey)
    }

    var keyCaps: [String] {
        switch self {
        case .commandShiftS:
            return ["⌘", "⇧", "S"]
        case .commandShiftD:
            return ["⌘", "⇧", "D"]
        case .commandShiftBackslash:
            return ["⌘", "⇧", "\\"]
        }
    }

    var title: String {
        keyCaps.joined(separator: " ")
    }

    var summary: String {
        switch self {
        case .commandShiftS:
            return "Default screenshot capture shortcut."
        case .commandShiftD:
            return "Useful when S is already used elsewhere."
        case .commandShiftBackslash:
            return "Lower-collision fallback for screenshot capture."
        }
    }
}

enum HotKeyAction: String, Identifiable {
    case currentWindow
    case screenshot

    var id: String { rawValue }

    var title: String {
        switch self {
        case .currentWindow:
            return "Current window"
        case .screenshot:
            return "Screenshot"
        }
    }

    var summary: String {
        switch self {
        case .currentWindow:
            return "Capture the frontmost AXTree and open chat."
        case .screenshot:
            return "Start native screenshot capture and attach it to chat."
        }
    }
}

struct HotKeyRegistrationStatus: Identifiable, Equatable {
    let action: HotKeyAction
    let shortcutLabel: String
    let isRegistered: Bool
    let detail: String
    let warning: String?

    var id: String { action.rawValue }
}
