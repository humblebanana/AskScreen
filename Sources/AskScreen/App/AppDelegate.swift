import AppKit
import Carbon
import Combine
import Foundation

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    private let state = AppState.shared
    private let hotKeys = HotKeyMonitor()
    private var homeController: HomeWindowController?
    private var panelController: LauncherPanelController?
    private var statusController: StatusBarController?
    private var isPresentingLauncher = false

    func applicationDidFinishLaunching(_ notification: Notification) {
        homeController = HomeWindowController(state: state)
        panelController = LauncherPanelController(state: state)
        statusController = StatusBarController(
            onOpenHome: { [weak self] in self?.showHomeWindow() },
            onAskCurrentWindow: { [weak self] in self?.askCurrentWindow() },
            onAskScreenshot: { [weak self] in
                Task { @MainActor [weak self] in
                    await self?.askScreenshot()
                }
            },
            onQuit: { NSApplication.shared.terminate(nil) }
        )

        state.onRequestHomeWindow = { [weak self] in self?.showHomeWindow() }
        state.onRequestCurrentWindowCapture = { [weak self] in self?.askCurrentWindow() }
        state.onRequestScreenshotCapture = { [weak self] in
            Task { @MainActor [weak self] in
                await self?.askScreenshot()
            }
        }
        state.onRequestCloseLauncher = { [weak self] in self?.panelController?.hide() }
        state.onRequestShowLauncher = { [weak self] in self?.showLauncher() }
        state.onRequestImmediateConversationExpand = { [weak self] in self?.panelController?.forceExpandForConversation() }
        state.onHotKeyConfigDidChange = { [weak self] in self?.registerHotKeys() }

        registerHotKeys()
        state.refreshPermissions()
        NSApp.setActivationPolicy(.accessory)
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        if isPresentingLauncher || panelController?.isVisible == true {
            return false
        }
        showHomeWindow()
        return true
    }

    func showHomeWindow() {
        homeController?.present()
    }

    func showLauncher() {
        presentLauncherPanel()
    }

    func askCurrentWindow() {
        state.refreshPermissions()

        if !state.isStagePinned {
            state.startNewSession()
        }

        guard state.permissions.accessibilityGranted else {
            PermissionService.requestAccessibility()
            state.finishCapture()
            showLauncher()
            return
        }

        state.beginCapture()
        withAskScreenHidden(delay: 0.18) { [weak self] in
            self?.captureCurrentWindowContext()
        }
    }

    func askScreenshot() async {
        state.refreshPermissions()

        if !state.isStagePinned {
            state.startNewSession()
        }

        state.beginCapture()

        let preCaptureSnapshot: AXSnapshot? = await withCheckedContinuation { continuation in
            withAskScreenHidden(delay: 0.18) {
                guard AppState.shared.permissions.accessibilityGranted else {
                    continuation.resume(returning: nil)
                    return
                }
                continuation.resume(returning: try? AXCaptureService.captureFrontmost())
            }
        }

        do {
            let screenshotURL = try await ScreenCaptureService.captureInteractiveSelection()

            state.refreshPermissions()

            let context = CapturedContext(
                source: .screenshot,
                capturedAt: Date(),
                appName: preCaptureSnapshot?.appName ?? "Unknown App",
                bundleID: preCaptureSnapshot?.bundleID ?? "",
                windowTitle: preCaptureSnapshot?.windowTitle ?? "Screenshot selection",
                pageURL: preCaptureSnapshot?.pageURL,
                axContent: preCaptureSnapshot?.lines.joined(separator: "\n") ?? "",
                screenshotURL: screenshotURL
            )
            state.beginSession(with: context, preferredMode: .max, forceNew: true)
            presentLauncherPanel()
        } catch ScreenCaptureError.cancelled {
            state.finishCapture()
            if state.isStagePinned {
                presentLauncherPanel()
            } else {
                panelController?.hide()
            }
        } catch {
            state.finishCapture()
            showLauncher()
        }
    }

    private func captureCurrentWindowContext() {
        do {
            let snapshot = try AXCaptureService.captureFrontmost()
            let context = CapturedContext(
                source: .currentWindow,
                capturedAt: Date(),
                appName: snapshot.appName,
                bundleID: snapshot.bundleID,
                windowTitle: snapshot.windowTitle,
                pageURL: snapshot.pageURL,
                axContent: snapshot.lines.joined(separator: "\n"),
                screenshotURL: nil
            )
            state.beginSession(with: context, preferredMode: .lite, forceNew: true)
            presentLauncherPanel()
        } catch {
            state.finishCapture()
            showLauncher()
        }
    }

    private func presentLauncherPanel() {
        isPresentingLauncher = true
        homeController?.window?.orderOut(nil)
        panelController?.present()
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.6) { [weak self] in
            self?.isPresentingLauncher = false
        }
    }

    private func requestMissingPermissions() {
        state.refreshPermissions()

        if !state.permissions.accessibilityGranted {
            PermissionService.requestAccessibility()
        }

        if !state.permissions.screenRecordingGranted {
            PermissionService.requestScreenRecording()
        }
    }

    private func withAskScreenHidden(delay: TimeInterval, action: @escaping () -> Void) {
        for window in NSApp.windows where window.isVisible {
            window.orderOut(nil)
        }

        DispatchQueue.main.asyncAfter(deadline: .now() + delay) {
            action()
        }
    }

    private func registerHotKeys() {
        hotKeys.unregisterAll()

        let currentWindowHotKey = state.config.currentWindowHotKey
        let screenshotHotKey = state.config.screenshotHotKey

        let currentWindowStatus = hotKeys.register(
            id: 1,
            keyCode: currentWindowHotKey.keyCode,
            modifiers: currentWindowHotKey.modifiers
        ) { [weak self] in
            self?.askCurrentWindow()
        }

        let screenshotStatus = hotKeys.register(
            id: 2,
            keyCode: screenshotHotKey.keyCode,
            modifiers: screenshotHotKey.modifiers
        ) { [weak self] in
            Task { @MainActor [weak self] in
                await self?.askScreenshot()
            }
        }

        state.hotKeyStatuses = [
            HotKeyRegistrationStatus(
                action: .currentWindow,
                shortcutLabel: currentWindowHotKey.title,
                isRegistered: currentWindowStatus == noErr,
                detail: currentWindowStatus == noErr ? "Registered successfully." : "Registration failed (OSStatus \(currentWindowStatus)).",
                warning: currentWindowHotKey.warning
            ),
            HotKeyRegistrationStatus(
                action: .screenshot,
                shortcutLabel: screenshotHotKey.title,
                isRegistered: screenshotStatus == noErr,
                detail: screenshotStatus == noErr ? "Registered successfully." : "Registration failed (OSStatus \(screenshotStatus)).",
                warning: nil
            )
        ]
    }
}

@MainActor
final class StatusBarController: NSObject {
    private let statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
    private let onOpenHome: () -> Void
    private let onAskCurrentWindow: () -> Void
    private let onAskScreenshot: () -> Void
    private let onQuit: () -> Void

    init(
        onOpenHome: @escaping () -> Void,
        onAskCurrentWindow: @escaping () -> Void,
        onAskScreenshot: @escaping () -> Void,
        onQuit: @escaping () -> Void
    ) {
        self.onOpenHome = onOpenHome
        self.onAskCurrentWindow = onAskCurrentWindow
        self.onAskScreenshot = onAskScreenshot
        self.onQuit = onQuit
        super.init()
        configure()
    }

    private func configure() {
        if let button = statusItem.button {
            button.image = NSImage(systemSymbolName: "rectangle.and.text.magnifyingglass", accessibilityDescription: "AskScreen")
            button.imagePosition = .imageOnly
        }

        let menu = NSMenu()
        menu.addItem(withTitle: "Home", action: #selector(openHome), keyEquivalent: "")
        menu.addItem(withTitle: "Ask Current Window", action: #selector(askCurrentWindow), keyEquivalent: "")
        menu.addItem(withTitle: "Ask About Screenshot", action: #selector(askScreenshot), keyEquivalent: "")
        menu.addItem(.separator())
        menu.addItem(withTitle: "Quit AskScreen", action: #selector(quit), keyEquivalent: "q")
        statusItem.menu = menu
    }

    @objc private func openHome() { onOpenHome() }
    @objc private func askCurrentWindow() { onAskCurrentWindow() }
    @objc private func askScreenshot() { onAskScreenshot() }
    @objc private func quit() { onQuit() }
}
