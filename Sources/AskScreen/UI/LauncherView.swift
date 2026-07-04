import AppKit
import Foundation
import SwiftUI
import WebKit

struct LauncherView: View {
    @EnvironmentObject private var state: AppState

    var body: some View {
        launcherContent
            .background(panelGlass)
            .clipShape(AppTheme.panelShape)
            .overlay(AppTheme.panelShape.stroke(AppTheme.panelBorder, lineWidth: 1))
            .background(panelShadow)
        .onExitCommand {
            state.requestCloseLauncher()
        }
        .onKeyPress(.return) {
            guard hasPrompt, !state.isSending else { return .ignored }
            state.submitPrompt()
            return .handled
        }
    }

    private var launcherContent: some View {
        VStack(spacing: 0) {
            if state.launcherPresentation == .expanded {
                expandedHeader
                    .padding(.horizontal, 22)
                    .padding(.top, 18)
                    .padding(.bottom, 10)
                expandedStage
                Divider().overlay(AppTheme.hairline)
            }

            composerBar
        }
    }

    private var panelGlass: some View {
        ZStack {
            AppTheme.panelShape.fill(.ultraThinMaterial)
            AppTheme.panelShape.fill(AppTheme.glassTint)
        }
    }

    private var panelShadow: some View {
        AppTheme.panelShape
            .fill(AppTheme.shadowCaster)
            .shadow(color: .black.opacity(0.15), radius: 22, x: 0, y: 12)
    }

    @ViewBuilder
    private var composerBar: some View {
        if state.launcherPresentation == .expanded {
            expandedComposer
            .frame(height: expandedComposerHeight)
        } else {
            compactComposer
            .frame(height: compactComposerHeight)
        }
    }

    private var compactComposer: some View {
        VStack(alignment: .leading, spacing: 12) {
            contextRow

            HStack(alignment: .bottom, spacing: 14) {
                inputField
                    .layoutPriority(1)

                sendButton
                .padding(.bottom, 2)
            }
        }
        .padding(.horizontal, 24)
        .padding(.top, 22)
        .padding(.bottom, 18)
        .contentShape(Rectangle())
        .onTapGesture {
            state.focusSeed = UUID()
        }
    }

    private var expandedComposer: some View {
        VStack(alignment: .leading, spacing: 12) {
            contextRow

            HStack(alignment: .bottom, spacing: 14) {
                inputField
                    .layoutPriority(1)

                sendButton
                .padding(.bottom, 2)
            }
        }
        .padding(.horizontal, 24)
        .padding(.top, 16)
        .padding(.bottom, 16)
        .contentShape(Rectangle())
        .onTapGesture {
            state.focusSeed = UUID()
        }
    }

    private var contextRow: some View {
        HStack(spacing: 8) {
            contextPill
            cameraButton
            Spacer(minLength: 0)
        }
    }

    private var contextPill: some View {
        HStack(spacing: 7) {
            AppIconView(context: state.activeContext)

            Text(activeContextLabel)
                .font(.system(size: 13, weight: .medium))
                .foregroundStyle(.secondary)
                .lineLimit(1)
        }
        .padding(.horizontal, 12)
        .frame(height: 32)
        .background(
            RoundedRectangle(cornerRadius: 11, style: .continuous)
                .fill(AppTheme.controlBackground)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 11, style: .continuous)
                .stroke(AppTheme.hairline, lineWidth: 1)
        )
    }

    private var cameraButton: some View {
        Button {
            state.requestScreenshotCapture()
        } label: {
            Image(systemName: "camera")
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(.secondary)
                .frame(width: 34, height: 32)
        }
        .buttonStyle(.plain)
        .background(
            RoundedRectangle(cornerRadius: 11, style: .continuous)
                .fill(AppTheme.controlBackground)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 11, style: .continuous)
                .stroke(AppTheme.hairline, lineWidth: 1)
        )
        .disabled(state.isCapturingContext)
        .help("Attach screenshot context")
    }

    private var sendButton: some View {
        Button {
            state.submitPrompt()
        } label: {
            ZStack {
                Circle()
                    .fill(sendButtonColor)
                    .frame(width: 44, height: 44)

                if state.isSending {
                    Image(systemName: "stop.fill")
                        .font(.system(size: 14, weight: .bold))
                        .foregroundStyle(.white)
                } else {
                    Image(systemName: "arrow.up")
                        .font(.system(size: 18, weight: .bold))
                        .foregroundStyle(.white)
                }
            }
        }
        .buttonStyle(.plain)
        .disabled(!hasPrompt && !state.isSending)
    }

    private var inputField: some View {
        PromptTextView(
            text: $state.promptDraft,
            placeholder: promptPlaceholderString,
            fontSize: 22,
            focusSeed: state.focusSeed
        ) {
            guard hasPrompt, !state.isSending else { return }
            state.submitPrompt()
        }
        .frame(minWidth: 180, alignment: .center)
        .frame(height: inputFieldHeight, alignment: .center)
    }

    private var compactComposerHeight: CGFloat {
        132 + inputHeightAdjustment
    }

    private var expandedComposerHeight: CGFloat {
        124 + inputHeightAdjustment
    }

    private var inputFieldHeight: CGFloat {
        34 + inputHeightAdjustment
    }

    private var inputHeightAdjustment: CGFloat {
        CGFloat(max(0, estimatedInputLineCount - 1)) * 22
    }

    private var estimatedInputLineCount: Int {
        let text = state.promptDraft
        guard !text.isEmpty else { return 1 }
        let explicitLines = text.components(separatedBy: .newlines).count
        let charsPerLine = 64
        let wrappedLines = text
            .components(separatedBy: .newlines)
            .map { max(1, Int(ceil(Double($0.count) / Double(charsPerLine)))) }
            .reduce(0, +)
        return min(4, max(explicitLines, wrappedLines))
    }

    private var closeButton: some View {
        Button {
            state.requestCloseLauncher()
        } label: {
            Image(systemName: "xmark")
                .font(.system(size: 11, weight: .bold))
                .foregroundStyle(Color.secondary.opacity(0.82))
                .frame(width: 24, height: 24)
                .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .help("Close")
    }

    private var expandedStage: some View {
        ScrollViewReader { proxy in
            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: 14) {
                    if state.isCapturingContext {
                        evaluatingLine
                    } else {
                        if let error = state.lastError, !error.isEmpty {
                            errorCard(error)
                        }

                        if !state.messages.isEmpty {
                            VStack(alignment: .leading, spacing: 14) {
                                ForEach(state.messages) { message in
                                    TranscriptRow(message: message)
                                        .id(message.id)
                                }
                            }
                        }
                    }

                    Color.clear
                        .frame(height: 1)
                        .id("transcript-bottom")
                }
                .padding(.horizontal, 24)
                .padding(.top, 18)
                .padding(.bottom, 18)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .onAppear {
                scrollToLatestQuestion(using: proxy)
            }
            .onChange(of: state.messages.map(\.id)) { _, _ in
                scrollToLatestQuestion(using: proxy)
            }
        }
    }

    private var expandedHeader: some View {
        HStack(spacing: 10) {
            closeButton

            Text(lastUserQuestion ?? headerTitle)
                .font(.system(size: 14, weight: .medium))
                .foregroundStyle(.secondary)
                .lineLimit(1)

            Spacer(minLength: 12)

            stageButton
        }
    }

    private var stageButton: some View {
        Button {
            state.toggleStagePinned()
        } label: {
            Image(systemName: state.isStagePinned ? "pin.fill" : "pin")
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(state.isStagePinned ? AppTheme.accent : .secondary)
                .frame(width: 30, height: 30)
                .background(
                    Capsule(style: .continuous)
                        .fill(state.isStagePinned ? AppTheme.accent.opacity(0.12) : Color.white.opacity(0.001))
                )
        }
        .buttonStyle(.plain)
        .help("Keep this session staged above other windows")
    }

    private var lastUserQuestion: String? {
        state.messages.last(where: { $0.role == .user })?.content
    }

    private var activeContextLabel: String {
        guard let context = state.activeContext else { return "AskScreen" }
        return context.appName
    }

    private var evaluatingLine: some View {
        Text("Evaluating...")
            .font(.system(size: 15, weight: .regular))
            .foregroundStyle(.secondary)
    }

    private func scrollToLatestQuestion(using proxy: ScrollViewProxy) {
        guard let anchorID = state.messages.last(where: { $0.role == .user })?.id ?? state.messages.first?.id else {
            return
        }
        DispatchQueue.main.async {
            proxy.scrollTo(anchorID, anchor: .top)
        }
    }

    private var legacyHeader: some View {
        HStack(spacing: 10) {
            Text(headerTitle)
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(.primary)
                .lineLimit(1)

            Spacer(minLength: 12)

            if let context = state.activeContext {
                Text(context.capturedAt.formatted(date: .omitted, time: .shortened))
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(.secondary)
            }

            closeButton
        }
    }

    private func contextPreview(_ context: CapturedContext) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 8) {
                Text(context.source == .screenshot ? "Screenshot + AXTree" : "AXTree")
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundStyle(AppTheme.accent)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 4)
                    .background(Capsule(style: .continuous).fill(AppTheme.accent.opacity(0.10)))

                if let pageURL = context.pageURL, !pageURL.isEmpty {
                    Text(pageURL)
                        .font(.system(size: 11, weight: .medium))
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }

                Spacer(minLength: 0)
            }

            if let screenshotURL = context.screenshotURL {
                HStack(alignment: .top, spacing: 12) {
                    screenshotAttachment(url: screenshotURL)

                    VStack(alignment: .leading, spacing: 7) {
                        if let pageURL = context.pageURL, !pageURL.isEmpty {
                            Text(pageURL)
                                .font(.system(size: 11, weight: .medium))
                                .foregroundStyle(.secondary)
                                .lineLimit(1)
                        }

                        Text(contextSnippet(for: context))
                            .font(.system(size: 12))
                            .foregroundStyle(.secondary)
                            .lineSpacing(2)
                            .lineLimit(3)
                            .fixedSize(horizontal: false, vertical: true)

                        Button("Remove screenshot") {
                            state.clearScreenshotAttachment()
                        }
                        .buttonStyle(SecondaryCapsuleButtonStyle())
                    }

                    Spacer(minLength: 0)
                }
            } else {
                Text(contextSnippet(for: context))
                    .font(.system(size: 12))
                    .foregroundStyle(.secondary)
                    .lineSpacing(2)
                    .lineLimit(1)
                    .fixedSize(horizontal: false, vertical: true)
            }

            Divider().overlay(AppTheme.hairline)
        }
    }

    private func screenshotAttachment(url: URL) -> some View {
        ZStack {
            Group {
                if let image = NSImage(contentsOf: url) {
                    Image(nsImage: image)
                        .resizable()
                        .aspectRatio(contentMode: .fill)
                } else {
                    Rectangle()
                        .fill(Color.black.opacity(0.08))
                }
            }
            .frame(width: 124, height: 72)
            .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))

            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .stroke(AppTheme.hairline, lineWidth: 1)
                .frame(width: 124, height: 72)
        }
    }

    private var captureStatus: some View {
        HStack(spacing: 10) {
            ProgressView()
                .controlSize(.small)

            Text("Collecting current context")
                .font(.system(size: 12, weight: .medium))
                .foregroundStyle(.secondary)

            Spacer()
        }
        .padding(.bottom, 4)
    }

    private func errorCard(_ error: String) -> some View {
        HStack(alignment: .top, spacing: 10) {
            Image(systemName: "exclamationmark.triangle.fill")
                .font(.system(size: 14))
                .foregroundStyle(.orange)

            Text(error)
                .font(.system(size: 12, weight: .medium))
                .foregroundStyle(.primary)
                .fixedSize(horizontal: false, vertical: true)

            Spacer(minLength: 0)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 10)
        .background(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .fill(Color(red: 0.98, green: 0.94, blue: 0.88))
        )
    }

    private var sendButtonColor: Color {
        hasPrompt || state.isSending ? Color.black.opacity(0.86) : Color.black.opacity(0.13)
    }

    private var hasPrompt: Bool {
        !state.promptDraft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    private var promptPlaceholderString: String {
        state.isCapturingContext ? "Preparing context..." : "Ask anything..."
    }

    private var headerTitle: String {
        if state.isCapturingContext {
            return "Preparing current context"
        }
        if let context = state.activeContext {
            return context.titleLine
        }
        return "AskScreen"
    }

    private var contextIcon: String {
        if state.isCapturingContext {
            return "clock.arrow.circlepath"
        }
        if let context = state.activeContext {
            return context.source == .screenshot ? "camera.viewfinder" : "rectangle.and.text.magnifyingglass"
        }
        return "rectangle.and.text.magnifyingglass"
    }

    private func contextSnippet(for context: CapturedContext) -> String {
        let normalized = context.axContent
            .replacingOccurrences(of: "\n", with: " ")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        if normalized.isEmpty {
            return "No AXTree text was captured yet."
        }
        return String(normalized.prefix(180))
    }
}

private struct PromptTextView: NSViewRepresentable {
    @Binding var text: String

    let placeholder: String
    let fontSize: CGFloat
    let focusSeed: UUID
    let onSubmit: () -> Void

    func makeCoordinator() -> Coordinator {
        Coordinator(self)
    }

    func makeNSView(context: Context) -> PromptTextContainerView {
        let view = PromptTextContainerView()
        view.textView.delegate = context.coordinator
        view.textView.onSubmit = onSubmit
        view.apply(placeholder: placeholder, fontSize: fontSize)
        view.setText(text)
        return view
    }

    func updateNSView(_ view: PromptTextContainerView, context: Context) {
        context.coordinator.parent = self
        view.textView.delegate = context.coordinator
        view.textView.onSubmit = onSubmit
        view.apply(placeholder: placeholder, fontSize: fontSize)
        view.setText(text)
        view.focusIfNeeded(seed: focusSeed)
    }

    final class Coordinator: NSObject, NSTextViewDelegate {
        var parent: PromptTextView

        init(_ parent: PromptTextView) {
            self.parent = parent
        }

        func textDidChange(_ notification: Notification) {
            guard let textView = notification.object as? PromptNSTextView else { return }
            parent.text = textView.string
            textView.promptContainer?.syncPlaceholder()
            textView.scrollRangeToVisible(textView.selectedRange())
        }
    }
}

private final class PromptTextContainerView: NSView {
    let scrollView = NSScrollView()
    let textView = PromptNSTextView()

    private let placeholderLabel = NSTextField(labelWithString: "")
    private var appliedFocusSeed: UUID?
    private var focusRetryWorkItems: [DispatchWorkItem] = []

    override var acceptsFirstResponder: Bool { true }

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        wantsLayer = true
        layer?.backgroundColor = NSColor.clear.cgColor

        scrollView.translatesAutoresizingMaskIntoConstraints = false
        scrollView.drawsBackground = false
        scrollView.borderType = .noBorder
        scrollView.hasVerticalScroller = false
        scrollView.hasHorizontalScroller = false
        scrollView.autohidesScrollers = true

        textView.promptContainer = self
        textView.drawsBackground = false
        textView.isRichText = false
        textView.importsGraphics = false
        textView.allowsUndo = true
        textView.isHorizontallyResizable = false
        textView.isVerticallyResizable = true
        textView.autoresizingMask = [.width]
        textView.textContainerInset = NSSize(width: 0, height: 4)
        textView.textContainer?.lineFragmentPadding = 0
        textView.textContainer?.widthTracksTextView = true
        textView.textContainer?.heightTracksTextView = false
        textView.backgroundColor = .clear
        textView.insertionPointColor = .controlAccentColor
        textView.isAutomaticQuoteSubstitutionEnabled = false
        textView.isAutomaticDashSubstitutionEnabled = false
        textView.isAutomaticTextReplacementEnabled = false
        scrollView.documentView = textView

        placeholderLabel.translatesAutoresizingMaskIntoConstraints = false
        placeholderLabel.textColor = .tertiaryLabelColor
        placeholderLabel.lineBreakMode = .byTruncatingTail
        placeholderLabel.backgroundColor = .clear

        addSubview(scrollView)
        addSubview(placeholderLabel)

        NSLayoutConstraint.activate([
            scrollView.leadingAnchor.constraint(equalTo: leadingAnchor),
            scrollView.trailingAnchor.constraint(equalTo: trailingAnchor),
            scrollView.topAnchor.constraint(equalTo: topAnchor),
            scrollView.bottomAnchor.constraint(equalTo: bottomAnchor),
            placeholderLabel.leadingAnchor.constraint(equalTo: leadingAnchor),
            placeholderLabel.trailingAnchor.constraint(lessThanOrEqualTo: trailingAnchor),
            placeholderLabel.topAnchor.constraint(equalTo: topAnchor, constant: 6)
        ])
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func layout() {
        super.layout()
        let width = max(1, bounds.width)
        textView.minSize = NSSize(width: width, height: 0)
        textView.maxSize = NSSize(width: width, height: CGFloat.greatestFiniteMagnitude)
        textView.textContainer?.containerSize = NSSize(width: width, height: CGFloat.greatestFiniteMagnitude)
        textView.frame.size.width = width
    }

    override func mouseDown(with event: NSEvent) {
        window?.makeFirstResponder(textView)
        super.mouseDown(with: event)
    }

    func apply(placeholder: String, fontSize: CGFloat) {
        let font = NSFont.systemFont(ofSize: fontSize, weight: .regular)
        textView.font = font
        textView.textColor = .labelColor
        placeholderLabel.stringValue = placeholder
        placeholderLabel.font = font
        syncPlaceholder()
    }

    func setText(_ text: String) {
        guard textView.string != text else {
            syncPlaceholder()
            return
        }
        let selectedRange = textView.selectedRange()
        textView.string = text
        textView.setSelectedRange(NSRange(location: min(selectedRange.location, (text as NSString).length), length: 0))
        syncPlaceholder()
    }

    func focusIfNeeded(seed: UUID) {
        guard appliedFocusSeed != seed else { return }
        appliedFocusSeed = seed
        focusRetryWorkItems.forEach { $0.cancel() }
        focusRetryWorkItems.removeAll()

        [0.0, 0.05, 0.16].forEach { delay in
            let item = DispatchWorkItem { [weak self] in
                guard let self else { return }
                self.window?.makeFirstResponder(self.textView)
            }
            focusRetryWorkItems.append(item)
            DispatchQueue.main.asyncAfter(deadline: .now() + delay, execute: item)
        }
    }

    func syncPlaceholder() {
        placeholderLabel.isHidden = !textView.string.isEmpty
    }
}

private final class PromptNSTextView: NSTextView {
    weak var promptContainer: PromptTextContainerView?
    var onSubmit: (() -> Void)?

    override func mouseDown(with event: NSEvent) {
        window?.makeFirstResponder(self)
        super.mouseDown(with: event)
    }

    override func keyDown(with event: NSEvent) {
        if event.keyCode == 36 || event.keyCode == 76 {
            let flags = event.modifierFlags.intersection(.deviceIndependentFlagsMask)
            if flags.contains(.shift) || flags.contains(.option) {
                super.keyDown(with: event)
            } else {
                onSubmit?()
            }
            return
        }

        super.keyDown(with: event)
    }
}

private struct AppIconView: View {
    let context: CapturedContext?

    var body: some View {
        iconContent
            .frame(width: 16, height: 16)
            .clipShape(RoundedRectangle(cornerRadius: 4, style: .continuous))
    }

    @ViewBuilder
    private var iconContent: some View {
        if let image = appIcon {
            Image(nsImage: image)
                .resizable()
                .interpolation(.high)
                .aspectRatio(contentMode: .fit)
        } else {
            Image(systemName: fallbackSystemImage)
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(.secondary)
        }
    }

    private var appIcon: NSImage? {
        guard let bundleID = context?.bundleID,
              !bundleID.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
              let appURL = NSWorkspace.shared.urlForApplication(withBundleIdentifier: bundleID) else {
            return nil
        }
        return NSWorkspace.shared.icon(forFile: appURL.path)
    }

    private var fallbackSystemImage: String {
        if context?.source == .screenshot {
            return "camera.viewfinder"
        }
        return "sparkles"
    }
}

private enum AppTheme {
    static let panelRadius: CGFloat = 28
    static let panelShape = RoundedRectangle(cornerRadius: panelRadius, style: .continuous)
    static let panelBackground = Color(red: 0.90, green: 0.94, blue: 0.92)
    static let glassTint = Color(red: 0.86, green: 0.95, blue: 0.93).opacity(0.34)
    static let inputBackground = Color.white.opacity(0.10)
    static let controlBackground = Color.white.opacity(0.16)
    static let messageBubble = Color.black.opacity(0.055)
    static let hairline = Color.black.opacity(0.075)
    static let panelBorder = Color.white.opacity(0.42)
    static let accent = Color(red: 0.10, green: 0.46, blue: 0.95)
    static let shadowCaster = Color(red: 0.72, green: 0.78, blue: 0.75).opacity(0.18)
}

private struct TranscriptRow: View {
    let message: ConversationMessage

    var body: some View {
        Group {
            if message.role == .assistant {
                AssistantTranscriptRow(message: message)
            } else {
                HStack {
                    Text(message.content)
                        .font(.system(size: 15, weight: .medium))
                        .foregroundStyle(.primary)
                        .lineLimit(nil)
                        .padding(.horizontal, 16)
                        .padding(.vertical, 10)
                        .background(
                            RoundedRectangle(cornerRadius: 15, style: .continuous)
                                .fill(AppTheme.controlBackground)
                        )
                    Spacer(minLength: 80)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
        .textSelection(.enabled)
    }
}

private struct AssistantTranscriptRow: View {
    let message: ConversationMessage
    @State private var didCopy = false

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            if message.content.isEmpty && message.isStreaming {
                ThinkingShimmerView()
            } else {
                TypewriterMarkdownContentView(source: message.content, isStreaming: message.isStreaming)

                if !message.content.isEmpty {
                    Button {
                        copyToPasteboard(message.content)
                    } label: {
                        Label(didCopy ? "Copied" : "Copy", systemImage: didCopy ? "checkmark" : "doc.on.doc")
                            .labelStyle(.titleAndIcon)
                    }
                    .buttonStyle(InlineActionButtonStyle())
                    .padding(.top, 2)
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func copyToPasteboard(_ text: String) {
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(text, forType: .string)
        didCopy = true
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.2) {
            didCopy = false
        }
    }
}

private struct MarkdownContentView: View {
    let source: String

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            ForEach(Array(MarkdownRenderer.blocks(from: source).enumerated()), id: \.offset) { _, block in
                MarkdownBlockView(block: block)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

private struct TypewriterMarkdownContentView: View {
    let source: String
    let isStreaming: Bool
    @State private var renderedSource = ""
    @State private var revealTask: Task<Void, Never>?

    var body: some View {
        MarkdownContentView(source: renderedSource)
            .onAppear {
                render(source)
            }
            .onChange(of: source) { _, newValue in
                render(newValue)
            }
            .onChange(of: isStreaming) { _, streaming in
                if !streaming {
                    render(source)
                }
            }
            .onDisappear {
                revealTask?.cancel()
            }
    }

    private func render(_ target: String) {
        revealTask?.cancel()

        guard isStreaming else {
            renderedSource = target
            return
        }

        if renderedSource == target {
            return
        }

        if !target.hasPrefix(renderedSource) {
            renderedSource = ""
        }

        revealTask = Task { @MainActor in
            while renderedSource.count < target.count && !Task.isCancelled {
                let remaining = target.count - renderedSource.count
                let stride = remaining > 240 ? 4 : remaining > 80 ? 2 : 1
                let endIndex = target.index(
                    target.startIndex,
                    offsetBy: min(renderedSource.count + stride, target.count)
                )
                renderedSource = String(target[..<endIndex])
                try? await Task.sleep(nanoseconds: isStreaming ? 9_000_000 : 5_000_000)
            }
        }
    }
}

private struct ThinkingShimmerView: View {
    @State private var showSlowHint = false

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 8) {
                Text(showSlowHint ? "Still waiting for the model..." : "Thinking...")
                    .font(.system(size: 14, weight: .medium))
                    .foregroundStyle(.secondary)

                PulseDot()
            }

            VStack(alignment: .leading, spacing: 8) {
                shimmerBar(width: 220)
                shimmerBar(width: 300)
                shimmerBar(width: 180)
            }
        }
        .padding(.vertical, 4)
        .onAppear {
            showSlowHint = false
            DispatchQueue.main.asyncAfter(deadline: .now() + 2.8) {
                showSlowHint = true
            }
        }
    }

    private func shimmerBar(width: CGFloat) -> some View {
        RoundedRectangle(cornerRadius: 6, style: .continuous)
            .fill(AppTheme.messageBubble)
            .frame(width: width, height: 10)
            .overlay(ShimmerSweep().clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous)))
    }
}

private struct PulseDot: View {
    @State private var isExpanded = false

    var body: some View {
        Circle()
            .fill(Color.secondary.opacity(0.5))
            .frame(width: 6, height: 6)
            .scaleEffect(isExpanded ? 1.35 : 0.75)
            .opacity(isExpanded ? 0.35 : 0.95)
            .onAppear {
                withAnimation(.easeInOut(duration: 0.7).repeatForever(autoreverses: true)) {
                    isExpanded = true
                }
            }
    }
}

private struct ShimmerSweep: View {
    @State private var phase: CGFloat = -1

    var body: some View {
        GeometryReader { proxy in
            LinearGradient(
                colors: [
                    Color.white.opacity(0.0),
                    Color.white.opacity(0.55),
                    Color.white.opacity(0.0)
                ],
                startPoint: .leading,
                endPoint: .trailing
            )
            .frame(width: proxy.size.width * 0.45)
            .offset(x: proxy.size.width * phase)
        }
        .onAppear {
            withAnimation(.linear(duration: 1.1).repeatForever(autoreverses: false)) {
                phase = 1.4
            }
        }
    }
}

private struct MarkdownBlockView: View {
    let block: MarkdownRenderer.Block
    @State private var mermaidScale = 1.0

    var body: some View {
        switch block {
        case .heading(let level, let text):
            markdownText(text)
                .font(level == 1 ? .system(size: 20, weight: .bold) : .system(size: 17, weight: .semibold))
                .foregroundStyle(.primary)
        case .paragraph(let text):
            markdownText(text)
                .font(.system(size: 15))
                .foregroundStyle(.primary)
        case .bullet(let text):
            HStack(alignment: .top, spacing: 10) {
                Text("\u{2022}")
                    .font(.system(size: 15, weight: .bold))
                    .foregroundStyle(.secondary)
                    .padding(.top, 1)
                markdownText(text)
                    .font(.system(size: 15))
                    .foregroundStyle(.primary)
            }
        case .ordered(let index, let text):
            HStack(alignment: .top, spacing: 10) {
                Text("\(index).")
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(.secondary)
                    .padding(.top, 1)
                markdownText(text)
                    .font(.system(size: 15))
                    .foregroundStyle(.primary)
            }
        case .quote(let text):
            HStack(alignment: .top, spacing: 12) {
                Rectangle()
                    .fill(Color.black.opacity(0.18))
                    .frame(width: 3)
                    .clipShape(Capsule(style: .continuous))
                markdownText(text)
                    .font(.system(size: 15))
                    .foregroundStyle(.secondary)
            }
        case .code(_, let text):
            ScrollView(.horizontal, showsIndicators: false) {
                Text(text)
                    .font(.system(size: 13, weight: .medium, design: .monospaced))
                    .foregroundStyle(.primary)
                    .textSelection(.enabled)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(12)
            }
            .background(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .fill(AppTheme.messageBubble)
            )
        case .mermaid(let text):
            VStack(alignment: .leading, spacing: 8) {
                HStack(spacing: 8) {
                    Text("Mermaid")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(.secondary)

                    Spacer()

                    Button {
                        mermaidScale = max(0.5, mermaidScale - 0.1)
                    } label: {
                        Image(systemName: "minus.magnifyingglass")
                    }
                    .buttonStyle(MermaidZoomButtonStyle())

                    Text("\(Int(mermaidScale * 100))%")
                        .font(.system(size: 11, weight: .semibold, design: .monospaced))
                        .foregroundStyle(.secondary)
                        .frame(width: 42)

                    Button {
                        mermaidScale = min(2.0, mermaidScale + 0.1)
                    } label: {
                        Image(systemName: "plus.magnifyingglass")
                    }
                    .buttonStyle(MermaidZoomButtonStyle())

                    Button("Reset") {
                        mermaidScale = 1.0
                    }
                    .buttonStyle(MermaidZoomButtonStyle())
                }

                MermaidDiagramView(source: text, scale: mermaidScale)
                    .frame(minHeight: 240)
                    .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                    .overlay(
                        RoundedRectangle(cornerRadius: 12, style: .continuous)
                            .stroke(AppTheme.hairline, lineWidth: 1)
                    )
            }
        case .rule:
            Divider()
        }
    }

    @ViewBuilder
    private func markdownText(_ source: String) -> some View {
        if let parsed = try? AttributedString(
            markdown: source,
            options: AttributedString.MarkdownParsingOptions(
                interpretedSyntax: .full,
                failurePolicy: .returnPartiallyParsedIfPossible
            )
        ) {
            Text(parsed)
                .lineSpacing(4)
                .tint(.blue)
                .frame(maxWidth: .infinity, alignment: .leading)
        } else {
            Text(source)
                .lineSpacing(4)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
    }
}

private enum MarkdownRenderer {
    enum Block {
        case heading(Int, String)
        case paragraph(String)
        case bullet(String)
        case ordered(Int, String)
        case quote(String)
        case code(String?, String)
        case mermaid(String)
        case rule
    }

    static func blocks(from source: String) -> [Block] {
        let lines = source.replacingOccurrences(of: "\r\n", with: "\n").components(separatedBy: "\n")
        var blocks: [Block] = []
        var paragraphBuffer: [String] = []
        var inCodeBlock = false
        var codeLanguage: String?
        var codeBuffer: [String] = []

        func flushParagraph() {
            let text = paragraphBuffer
                .map { $0.trimmingCharacters(in: .whitespaces) }
                .joined(separator: " ")
                .trimmingCharacters(in: .whitespacesAndNewlines)
            if !text.isEmpty {
                blocks.append(.paragraph(text))
            }
            paragraphBuffer.removeAll()
        }

        func flushCode() {
            let text = codeBuffer.joined(separator: "\n").trimmingCharacters(in: .newlines)
            if !text.isEmpty {
                if codeLanguage?.lowercased() == "mermaid" {
                    blocks.append(.mermaid(text))
                } else {
                    blocks.append(.code(codeLanguage, text))
                }
            }
            codeLanguage = nil
            codeBuffer.removeAll()
        }

        for rawLine in lines {
            let line = rawLine.trimmingCharacters(in: .whitespaces)

            if line.hasPrefix("```") {
                flushParagraph()
                if inCodeBlock {
                    flushCode()
                    inCodeBlock = false
                } else {
                    codeLanguage = String(line.dropFirst(3)).trimmingCharacters(in: .whitespacesAndNewlines)
                    if codeLanguage?.isEmpty == true {
                        codeLanguage = nil
                    }
                    inCodeBlock = true
                }
                continue
            }

            if inCodeBlock {
                codeBuffer.append(rawLine)
                continue
            }

            if line.isEmpty {
                flushParagraph()
                continue
            }

            if line == "---" || line == "***" {
                flushParagraph()
                blocks.append(.rule)
                continue
            }

            if line.hasPrefix("#") {
                flushParagraph()
                let level = min(line.prefix { $0 == "#" }.count, 6)
                let text = String(line.dropFirst(level)).trimmingCharacters(in: .whitespaces)
                if !text.isEmpty {
                    blocks.append(.heading(level, text))
                }
                continue
            }

            if line.hasPrefix(">") {
                flushParagraph()
                let text = String(line.dropFirst()).trimmingCharacters(in: .whitespaces)
                blocks.append(.quote(text))
                continue
            }

            if let bulletText = listText(for: line) {
                flushParagraph()
                blocks.append(.bullet(bulletText))
                continue
            }

            if let ordered = orderedListItem(for: line) {
                flushParagraph()
                blocks.append(.ordered(ordered.index, ordered.text))
                continue
            }

            paragraphBuffer.append(rawLine)
        }

        flushParagraph()
        if inCodeBlock {
            flushCode()
        }

        return blocks.isEmpty ? [.paragraph(source)] : blocks
    }

    private static func listText(for line: String) -> String? {
        let prefixes = ["- ", "* ", "+ "]
        for prefix in prefixes where line.hasPrefix(prefix) {
            return String(line.dropFirst(prefix.count)).trimmingCharacters(in: .whitespaces)
        }
        return nil
    }

    private static func orderedListItem(for line: String) -> (index: Int, text: String)? {
        let parts = line.split(separator: ".", maxSplits: 1, omittingEmptySubsequences: false)
        guard parts.count == 2,
              let index = Int(parts[0]),
              !parts[1].isEmpty else { return nil }
        let text = parts[1].trimmingCharacters(in: .whitespaces)
        return text.isEmpty ? nil : (index, text)
    }
}

private struct MermaidDiagramView: NSViewRepresentable {
    let source: String
    let scale: Double

    func makeNSView(context: Context) -> WKWebView {
        let configuration = WKWebViewConfiguration()
        configuration.preferences.javaScriptCanOpenWindowsAutomatically = false

        let webView = WKWebView(frame: .zero, configuration: configuration)
        webView.setValue(false, forKey: "drawsBackground")
        webView.loadHTMLString(html, baseURL: nil)
        return webView
    }

    func updateNSView(_ webView: WKWebView, context: Context) {
        webView.loadHTMLString(html, baseURL: nil)
    }

    private static let mermaidRuntime: String = {
        guard let url = Bundle.module.url(forResource: "mermaid.min", withExtension: "js"),
              let source = try? String(contentsOf: url, encoding: .utf8) else {
            return ""
        }
        return source.replacingOccurrences(of: "</script", with: "<\\/script")
    }()

    private var html: String {
        let sourceLiteral = normalizedSource.javaScriptStringLiteral
        let scaleValue = String(format: "%.2f", scale)
        let diagramID = "diagram-\(abs(normalizedSource.hashValue))"
        return """
        <!doctype html>
        <html>
        <head>
          <meta charset="utf-8">
          <meta name="viewport" content="width=device-width, initial-scale=1">
          <style>
            html, body {
              margin: 0;
              padding: 0;
              background: transparent;
              color: #1f2328;
              font-family: -apple-system, BlinkMacSystemFont, "SF Pro Text", sans-serif;
            }
            .wrap {
              box-sizing: border-box;
              min-height: 220px;
              padding: 14px;
              overflow: auto;
              border-radius: 12px;
              background: rgba(248, 248, 244, 1.0);
            }
            .canvas {
              width: fit-content;
              min-width: 100%;
              zoom: \(scaleValue);
            }
            #\(diagramID) {
              display: flex;
              justify-content: center;
              min-width: max-content;
            }
            #\(diagramID) svg {
              max-width: none !important;
              height: auto;
            }
            .fallback {
              margin: 0;
              white-space: pre-wrap;
              font-family: "SF Mono", Menlo, monospace;
              font-size: 13px;
              color: #333;
            }
            .error {
              margin-bottom: 10px;
              font: 600 12px -apple-system, BlinkMacSystemFont, "SF Pro Text", sans-serif;
              color: #b54708;
            }
          </style>
        </head>
        <body>
          <div class="wrap">
            <div class="canvas">
              <div id="\(diagramID)"></div>
            </div>
          </div>
          <script>\(Self.mermaidRuntime)</script>
          <script>
            const source = \(sourceLiteral);
            const mount = document.getElementById("\(diagramID)");

            function showFallback(message) {
              mount.innerHTML = "";
              const error = document.createElement("div");
              error.className = "error";
              error.textContent = message;
              const pre = document.createElement("pre");
              pre.className = "fallback";
              pre.textContent = source;
              mount.appendChild(error);
              mount.appendChild(pre);
            }

            async function renderDiagram() {
              if (!window.mermaid) {
                showFallback("Mermaid runtime failed to load from app bundle.");
                return;
              }

              mermaid.initialize({
                startOnLoad: false,
                theme: "neutral",
                securityLevel: "strict",
                flowchart: { useMaxWidth: true, htmlLabels: true }
              });

              try {
                const result = await mermaid.render("\(diagramID)-svg", source);
                mount.innerHTML = result.svg;
              } catch (error) {
                showFallback("Mermaid parse error: " + (error && error.message ? error.message : String(error)));
              }
            }

            renderDiagram();
          </script>
        </body>
        </html>
        """
    }

    private var normalizedSource: String {
        let trimmed = source.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let firstLine = trimmed
            .components(separatedBy: .newlines)
            .first(where: { !$0.trimmingCharacters(in: .whitespaces).isEmpty })?
            .trimmingCharacters(in: .whitespaces)
            .lowercased() else {
            return source
        }

        let declarations = [
            "graph ",
            "flowchart ",
            "sequencediagram",
            "classdiagram",
            "statediagram",
            "erdiagram",
            "gantt",
            "pie",
            "journey",
            "gitgraph",
            "mindmap",
            "timeline",
            "zenuml",
            "requirementdiagram",
            "block-beta",
            "xychart"
        ]

        if declarations.contains(where: { firstLine.hasPrefix($0) }) {
            return source
        }

        return "flowchart TD\n\(source)"
    }
}

private extension String {
    var htmlEscaped: String {
        replacingOccurrences(of: "&", with: "&amp;")
            .replacingOccurrences(of: "<", with: "&lt;")
            .replacingOccurrences(of: ">", with: "&gt;")
            .replacingOccurrences(of: "\"", with: "&quot;")
            .replacingOccurrences(of: "'", with: "&#39;")
    }

    var javaScriptStringLiteral: String {
        guard let data = try? JSONSerialization.data(withJSONObject: self),
              let literal = String(data: data, encoding: .utf8) else {
            return "\"\""
        }
        return literal
    }
}

private struct MermaidZoomButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 11, weight: .semibold))
            .foregroundStyle(.secondary)
            .padding(.horizontal, 8)
            .padding(.vertical, 5)
            .background(
                RoundedRectangle(cornerRadius: 9, style: .continuous)
                    .fill(Color.black.opacity(configuration.isPressed ? 0.10 : 0.055))
            )
    }
}

private struct ComposerIconButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 14, weight: .semibold))
            .foregroundStyle(.secondary)
            .frame(width: 28, height: 28)
            .background(
                RoundedRectangle(cornerRadius: 9, style: .continuous)
                    .fill(Color.black.opacity(configuration.isPressed ? 0.08 : 0.045))
            )
            .scaleEffect(configuration.isPressed ? 0.96 : 1)
    }
}

private struct InlineActionButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 11, weight: .semibold))
            .foregroundStyle(.secondary)
            .padding(.horizontal, 8)
            .padding(.vertical, 5)
            .background(
                RoundedRectangle(cornerRadius: 9, style: .continuous)
                    .fill(configuration.isPressed ? AppTheme.messageBubble : AppTheme.panelBackground.opacity(0.001))
            )
    }
}

private struct ModePill: View {
    let mode: ResponseMode
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Text(mode.rawValue)
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(AppTheme.accent)
                .padding(.horizontal, 11)
                .padding(.vertical, 7)
                .background(
                    Capsule(style: .continuous)
                        .fill(AppTheme.accent.opacity(0.10))
                )
        }
        .buttonStyle(.plain)
    }
}

private struct SecondaryCapsuleButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 11, weight: .semibold))
            .foregroundStyle(.secondary)
            .padding(.horizontal, 10)
            .padding(.vertical, 7)
            .background(
                Capsule(style: .continuous)
                    .fill(Color.black.opacity(0.05))
            )
            .scaleEffect(configuration.isPressed ? 0.98 : 1)
    }
}
