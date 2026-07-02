import AppKit
import Combine
import SwiftUI

final class FloatingLauncherPanel: NSPanel {
    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { true }
}

private extension NSRect {
    func distance(to other: NSRect) -> CGFloat {
        max(
            abs(origin.x - other.origin.x),
            abs(origin.y - other.origin.y),
            abs(size.width - other.size.width),
            abs(size.height - other.size.height)
        )
    }
}

@MainActor
final class LauncherPanelController: NSWindowController, NSWindowDelegate {
    private let state: AppState
    private var cancellables: Set<AnyCancellable> = []
    private var userPreferredCompactSize: NSSize?
    private var userPreferredExpandedSize: NSSize?
    private var isProgrammaticResize = false
    private var isUserMoving = false
    private var movementEndWorkItem: DispatchWorkItem?
    private var lastPresentation: LauncherPresentation

    private let defaultCompactWidth: CGFloat = 700
    private let defaultExpandedWidth: CGFloat = 780
    private let compactHeight: CGFloat = 132
    private let minCompactSize = NSSize(width: 560, height: 124)
    private let maxCompactSize = NSSize(width: 860, height: 220)
    private let minExpandedSize = NSSize(width: 620, height: 500)
    private let maxExpandedSize = NSSize(width: 980, height: 900)
    private let defaultExpandedHeight: CGFloat = 820

    var isVisible: Bool {
        window?.isVisible == true
    }

    init(state: AppState) {
        self.state = state
        lastPresentation = state.launcherPresentation

        let window = FloatingLauncherPanel(
            contentRect: NSRect(x: 0, y: 0, width: 980, height: 154),
            styleMask: [.titled, .fullSizeContentView, .resizable],
            backing: .buffered,
            defer: false
        )
        window.isOpaque = false
        window.backgroundColor = .clear
        window.hasShadow = false
        window.titleVisibility = .hidden
        window.titlebarAppearsTransparent = true
        window.level = state.isStagePinned ? .statusBar : .floating
        window.collectionBehavior = [.moveToActiveSpace, .fullScreenAuxiliary, .transient, .ignoresCycle]
        window.isMovableByWindowBackground = true
        window.canHide = false
        window.becomesKeyOnlyIfNeeded = false
        window.hidesOnDeactivate = false
        window.minSize = minCompactSize
        window.maxSize = maxCompactSize
        window.collectionBehavior = state.isStagePinned
            ? [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary, .ignoresCycle]
            : [.moveToActiveSpace, .fullScreenAuxiliary, .transient, .ignoresCycle]
        Self.hideTrafficLights(for: window)

        let hostingView = NSHostingView(rootView: LauncherView().environmentObject(state))
        hostingView.wantsLayer = true
        hostingView.layer?.backgroundColor = NSColor.clear.cgColor
        hostingView.layer?.cornerRadius = 28
        hostingView.layer?.cornerCurve = .continuous
        hostingView.layer?.masksToBounds = false
        window.contentView = hostingView

        super.init(window: window)
        window.delegate = self
        observeState()
        syncWindowFrame(animated: false)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    func present() {
        NSApp.setActivationPolicy(.accessory)
        syncWindowFrame(animated: false)
        NSApp.activate()
        window?.orderFrontRegardless()
        window?.makeKeyAndOrderFront(nil)
        requestPromptFocus()
    }

    func hide() {
        window?.orderOut(nil)
    }

    func forceExpandForConversation() {
        lastPresentation = .expanded
        userPreferredExpandedSize = nil
        syncWindowFrame(animated: false, usePresetSize: true, bypassInteractionGuards: true)
    }

    private func observeState() {
        state.$launcherPresentation
            .removeDuplicates()
            .sink { [weak self] presentation in
                guard let self else { return }
                let shouldAnimate = !(self.lastPresentation == .compact && presentation == .expanded)
                self.lastPresentation = presentation
                self.syncWindowFrame(animated: shouldAnimate, usePresetSize: presentation == .expanded)
            }
            .store(in: &cancellables)

        state.$activeContext
            .sink { [weak self] _ in
                self?.syncWindowFrame(animated: false)
            }
            .store(in: &cancellables)

        state.$lastError
            .sink { [weak self] _ in
                self?.syncWindowFrame(animated: false)
            }
            .store(in: &cancellables)

        state.$isCapturingContext
            .sink { [weak self] _ in
                self?.syncWindowFrame(animated: false)
            }
            .store(in: &cancellables)

        state.$isStagePinned
            .sink { [weak self] _ in
                guard let self, let window = self.window else { return }
                self.syncStageMode(for: window)
            }
            .store(in: &cancellables)

        state.$messages
            .map(\.count)
            .removeDuplicates()
            .sink { [weak self] _ in
                self?.syncWindowFrame(animated: false)
            }
            .store(in: &cancellables)

        state.$promptDraft
            .map { [weak self] text in
                self?.estimatedInputLineCount(for: text) ?? 1
            }
            .removeDuplicates()
            .debounce(for: .milliseconds(80), scheduler: RunLoop.main)
            .sink { [weak self] _ in
                guard let self, self.currentUserPreferredSize == nil else { return }
                self.syncWindowFrame(animated: false)
            }
            .store(in: &cancellables)

        NSWorkspace.shared.notificationCenter.publisher(for: NSWorkspace.activeSpaceDidChangeNotification)
            .sink { [weak self] _ in
                guard let self, self.state.isStagePinned, let window = self.window else { return }
                self.syncStageMode(for: window)
            }
            .store(in: &cancellables)
    }

    private func syncWindowFrame(
        animated: Bool,
        usePresetSize: Bool = false,
        bypassInteractionGuards: Bool = false
    ) {
        guard let window,
              let screen = NSScreen.main ?? NSScreen.screens.first else { return }
        guard bypassInteractionGuards || (!isUserMoving && !window.inLiveResize) else { return }

        let minimumSize = currentMinimumSize
        let maximumSize = currentMaximumSize(for: screen)
        window.minSize = minimumSize
        window.maxSize = maximumSize

        let maxWidth = maximumSize.width
        let maxHeight = maximumSize.height
        let defaultWidth = state.launcherPresentation == .expanded ? defaultExpandedWidth : defaultCompactWidth
        let savedWidth = usePresetSize ? nil : currentUserPreferredSize?.width
        let preferredWidth: CGFloat
        if state.launcherPresentation == .compact, let savedWidth, savedWidth > defaultCompactWidth * 1.25 {
            preferredWidth = defaultCompactWidth
        } else if state.launcherPresentation == .expanded, let savedWidth, savedWidth > defaultExpandedWidth * 1.35 {
            preferredWidth = defaultExpandedWidth
        } else {
            preferredWidth = savedWidth ?? defaultWidth
        }
        let width = min(max(preferredWidth, minimumSize.width), maxWidth)
        let height: CGFloat

        if state.launcherPresentation == .compact {
            height = compactHeight + inputHeightAdjustment
        } else if !usePresetSize, let userHeight = currentUserPreferredSize?.height, userHeight > minExpandedSize.height {
            height = min(max(userHeight, minimumSize.height), maxHeight)
        } else {
            height = min(max(targetHeight, minimumSize.height), maxHeight)
        }

        let existingFrame = window.frame
        let x = window.isVisible
            ? min(max(existingFrame.midX - (width / 2), screen.visibleFrame.minX + 12), screen.visibleFrame.maxX - width - 12)
            : screen.visibleFrame.midX - (width / 2)
        let preferredTopY = window.isVisible ? existingFrame.maxY : screen.visibleFrame.maxY - 92
        let y = min(max(preferredTopY - height, screen.visibleFrame.minY + 12), screen.visibleFrame.maxY - height - 12)
        let targetFrame = NSRect(x: x, y: y, width: width, height: height)

        guard targetFrame.distance(to: existingFrame) > 0.5 else { return }

        isProgrammaticResize = true
        if animated {
            window.setFrame(targetFrame, display: true, animate: true)
        } else {
            window.setFrame(targetFrame, display: true)
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + (animated ? 0.28 : 0.02)) { [weak self] in
            self?.isProgrammaticResize = false
        }
    }

    private var currentMinimumSize: NSSize {
        state.launcherPresentation == .expanded ? minExpandedSize : minCompactSize
    }

    private var currentUserPreferredSize: NSSize? {
        state.launcherPresentation == .expanded ? userPreferredExpandedSize : userPreferredCompactSize
    }

    private func setCurrentUserPreferredSize(_ size: NSSize) {
        if state.launcherPresentation == .expanded {
            userPreferredExpandedSize = size
        } else {
            userPreferredCompactSize = size
        }
    }

    private func currentMaximumSize(for screen: NSScreen?) -> NSSize {
        let visibleFrame = screen?.visibleFrame ?? NSScreen.main?.visibleFrame ?? NSRect(x: 0, y: 0, width: 1200, height: 800)
        let configuredMaximum = state.launcherPresentation == .expanded ? maxExpandedSize : maxCompactSize
        let screenMaximum = NSSize(
            width: max(currentMinimumSize.width, visibleFrame.width - 56),
            height: max(currentMinimumSize.height, visibleFrame.height - 96)
        )

        return NSSize(
            width: min(configuredMaximum.width, screenMaximum.width),
            height: min(configuredMaximum.height, screenMaximum.height)
        )
    }

    private var targetHeight: CGFloat {
        guard state.launcherPresentation == .expanded else { return compactHeight + inputHeightAdjustment }

        if !state.messages.isEmpty {
            return defaultExpandedHeight + inputHeightAdjustment
        }

        if state.isCapturingContext {
            return 118
        }

        if state.lastError != nil && state.activeContext == nil && state.messages.isEmpty {
            return 136
        }

        if let context = state.activeContext, state.messages.isEmpty {
            return context.screenshotURL == nil ? 140 : 178
        }

        return compactHeight + inputHeightAdjustment
    }

    private var inputHeightAdjustment: CGFloat {
        CGFloat(max(0, estimatedInputLineCount - 1)) * 22
    }

    private var estimatedInputLineCount: Int {
        estimatedInputLineCount(for: state.promptDraft)
    }

    private func estimatedInputLineCount(for text: String) -> Int {
        guard !text.isEmpty else { return 1 }
        let explicitLines = text.components(separatedBy: .newlines).count
        let widthGuess = state.launcherPresentation == .expanded ? defaultExpandedWidth : defaultCompactWidth
        let charsPerLine = max(24, Int((widthGuess - 120) / 11))
        let wrappedLines = text
            .components(separatedBy: .newlines)
            .map { max(1, Int(ceil(Double($0.count) / Double(charsPerLine)))) }
            .reduce(0, +)
        return min(4, max(explicitLines, wrappedLines))
    }

    func windowDidResize(_ notification: Notification) {
        guard !isProgrammaticResize, let window else { return }
        setCurrentUserPreferredSize(window.frame.size)
    }

    func windowWillMove(_ notification: Notification) {
        movementEndWorkItem?.cancel()
        isUserMoving = true
    }

    func windowDidMove(_ notification: Notification) {
        movementEndWorkItem?.cancel()
        let item = DispatchWorkItem { [weak self] in
            self?.isUserMoving = false
        }
        movementEndWorkItem = item
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.35, execute: item)
    }

    func windowWillStartLiveResize(_ notification: Notification) {
        movementEndWorkItem?.cancel()
        isUserMoving = true
    }

    func windowDidEndLiveResize(_ notification: Notification) {
        guard let window else { return }
        isUserMoving = false
        setCurrentUserPreferredSize(window.frame.size)
    }

    func windowWillResize(_ sender: NSWindow, to frameSize: NSSize) -> NSSize {
        let minimumSize = currentMinimumSize
        let maximumSize = currentMaximumSize(for: sender.screen)

        return NSSize(
            width: min(max(frameSize.width, minimumSize.width), maximumSize.width),
            height: min(max(frameSize.height, minimumSize.height), maximumSize.height)
        )
    }

    private func syncStageMode(for window: NSWindow) {
        window.level = state.isStagePinned ? .statusBar : .floating
        window.canHide = false
        window.hidesOnDeactivate = false
        window.collectionBehavior = state.isStagePinned
            ? [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary, .ignoresCycle]
            : [.moveToActiveSpace, .fullScreenAuxiliary, .transient, .ignoresCycle]
    }

    private static func hideTrafficLights(for window: NSWindow) {
        [.closeButton, .miniaturizeButton, .zoomButton].forEach { buttonType in
            window.standardWindowButton(buttonType)?.isHidden = true
        }
    }

    private func requestPromptFocus() {
        [0.0, 0.05, 0.16, 0.32].forEach { delay in
            DispatchQueue.main.asyncAfter(deadline: .now() + delay) { [weak self] in
                guard let self else { return }
                self.window?.makeKeyAndOrderFront(nil)
                self.state.focusSeed = UUID()
            }
        }
    }
}
