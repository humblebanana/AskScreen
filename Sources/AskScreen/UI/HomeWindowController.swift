import AppKit
import SwiftUI

@MainActor
final class HomeWindowController: NSWindowController {
    private let minimumFrameSize = NSSize(width: 1120, height: 820)

    init(state: AppState) {
        let window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 1180, height: 840),
            styleMask: [.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView],
            backing: .buffered,
            defer: false
        )
        window.title = "AskScreen"
        window.titleVisibility = .hidden
        window.titlebarAppearsTransparent = true
        window.isReleasedWhenClosed = false
        window.minSize = minimumFrameSize
        window.center()
        window.setFrameAutosaveName("AskScreen.HomeWindow")
        window.contentView = NSHostingView(rootView: HomeView().environmentObject(state))

        super.init(window: window)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    func present() {
        NSApp.setActivationPolicy(.regular)
        ensureWindowIsOnScreen()
        NSApp.activate(ignoringOtherApps: true)
        window?.orderFrontRegardless()
        window?.makeKeyAndOrderFront(nil)
    }

    private func ensureWindowIsOnScreen() {
        guard let window else { return }
        var frame = window.frame

        if frame.width < minimumFrameSize.width || frame.height < minimumFrameSize.height {
            frame.size.width = max(frame.width, minimumFrameSize.width)
            frame.size.height = max(frame.height, minimumFrameSize.height)
            window.setFrame(frame, display: false)
        }

        let isOnScreen = NSScreen.screens.contains { screen in
            screen.visibleFrame.intersects(frame)
        }

        if !isOnScreen {
            window.center()
        }
    }
}
