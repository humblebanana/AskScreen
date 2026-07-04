import Foundation
import SwiftUI

@MainActor
final class AppState: ObservableObject {
    static let shared = AppState()

    @Published var config: AppConfig {
        didSet {
            let hotKeysChanged =
                oldValue.currentWindowHotKey != config.currentWindowHotKey ||
                oldValue.screenshotHotKey != config.screenshotHotKey
            persistAPIKeys()
            persistConfig()
            if hotKeysChanged {
                onHotKeyConfigDidChange?()
            }
        }
    }
    @Published var permissions = PermissionStatus(accessibilityGranted: false, screenRecordingGranted: false)
    @Published var activeContext: CapturedContext?
    @Published var hotKeyStatuses: [HotKeyRegistrationStatus] = []
    @Published var messages: [ConversationMessage] = []
    @Published var promptDraft = ""
    @Published var responseMode: ResponseMode = .lite
    @Published var launcherPresentation: LauncherPresentation = .compact
    @Published var isSending = false
    @Published var isCapturingContext = false
    @Published var isStagePinned = false
    @Published var lastError: String?
    @Published var focusSeed = UUID()

    var onRequestCurrentWindowCapture: (() -> Void)?
    var onRequestScreenshotCapture: (() -> Void)?
    var onRequestCloseLauncher: (() -> Void)?
    var onRequestHomeWindow: (() -> Void)?
    var onRequestShowLauncher: (() -> Void)?
    var onRequestImmediateConversationExpand: (() -> Void)?
    var onHotKeyConfigDidChange: (() -> Void)?

    private let aiService = AIStreamingService()
    private let apiKeyStore = APIKeyStore()
    private let defaultsKey = "AskScreen.Config"
    private let sessionContinuationInterval: TimeInterval = 10 * 60
    private let maxHistoryMessages = 12
    private var sendTask: Task<Void, Never>?
    private var currentSessionSignature: String?
    private var lastSessionTouchedAt: Date?
    private var pendingAssistantID: UUID?
    private var pendingPrompt: String?
    private var pendingHistory: [ConversationMessage] = []

    private init() {
        if let data = UserDefaults.standard.data(forKey: defaultsKey),
           let decoded = try? JSONDecoder().decode(AppConfig.self, from: data) {
            config = decoded
        } else {
            config = AppConfig()
        }
        if !config.hasAdoptedGeminiStarterConfig {
            config.applyPreset(.yoiGeminiNative)
        }
        migrateLegacyAPIKeysToKeychain()
        loadAPIKeysFromKeychain()
        persistConfig()
        refreshPermissions()
    }

    func refreshPermissions() {
        permissions = PermissionService.snapshot()
    }

    func requestCurrentWindowCapture() {
        onRequestCurrentWindowCapture?()
    }

    func requestScreenshotCapture() {
        onRequestScreenshotCapture?()
    }

    func requestCloseLauncher() {
        isStagePinned = false
        syncPresentation()
        onRequestCloseLauncher?()
    }

    func requestHomeWindow() {
        onRequestHomeWindow?()
    }

    func requestShowLauncher() {
        onRequestShowLauncher?()
    }

    func applyProviderPreset(_ preset: ProviderPreset) {
        config.applyPreset(preset)
    }

    func beginSession(with context: CapturedContext, preferredMode: ResponseMode, forceNew: Bool = false) {
        let signature = sessionSignature(for: context)
        let shouldStartFresh = !isStagePinned && (forceNew || shouldStartNewSession(for: signature, now: context.capturedAt))

        activeContext = context
        responseMode = preferredMode
        isCapturingContext = false

        if shouldStartFresh {
            resetInFlightRequest()
            messages.removeAll()
            promptDraft = ""
        }

        lastError = nil
        currentSessionSignature = signature
        lastSessionTouchedAt = context.capturedAt
        focusSeed = UUID()
        syncPresentation()
    }

    func beginCapture() {
        isCapturingContext = true
        lastError = nil
    }

    func finishCapture(with error: String? = nil) {
        isCapturingContext = false
        lastError = error
        syncPresentation()
    }

    func clearScreenshotAttachment() {
        guard var context = activeContext else { return }
        context.screenshotURL = nil
        context.source = .currentWindow
        activeContext = context
        syncPresentation()
    }

    func clearContext() {
        resetInFlightRequest()
        activeContext = nil
        messages.removeAll()
        promptDraft = ""
        lastError = nil
        isCapturingContext = false
        currentSessionSignature = nil
        lastSessionTouchedAt = nil
        syncPresentation()
    }

    func startNewSession() {
        resetInFlightRequest()
        activeContext = nil
        messages.removeAll()
        promptDraft = ""
        lastError = nil
        isCapturingContext = false
        isStagePinned = false
        currentSessionSignature = nil
        lastSessionTouchedAt = nil
        launcherPresentation = .compact
        focusSeed = UUID()
    }

    func toggleStagePinned() {
        isStagePinned.toggle()
    }

    func toggleResponseMode() {
        responseMode = responseMode == .lite ? .max : .lite
    }

    func submitPrompt() {
        guard !isSending else {
            cancelSending()
            return
        }

        guard preparePromptForSending() else { return }

        sendTask = Task { @MainActor [weak self] in
            await self?.streamPreparedPrompt()
            self?.sendTask = nil
        }
    }

    func cancelSending() {
        sendTask?.cancel()
        sendTask = nil
        isSending = false
        finishStreamingMessages()
    }

    private func preparePromptForSending() -> Bool {
        let trimmedPrompt = promptDraft.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedPrompt.isEmpty else { return false }
        guard !isSending else { return false }

        let userMessage = ConversationMessage(role: .user, content: trimmedPrompt)
        let assistantID = UUID()
        let requestHistory = Array(messages.suffix(maxHistoryMessages))

        promptDraft = ""
        lastError = nil
        isSending = true
        lastSessionTouchedAt = Date()
        messages.append(userMessage)
        messages.append(ConversationMessage(id: assistantID, role: .assistant, content: "", isStreaming: true))
        syncPresentation()
        onRequestImmediateConversationExpand?()
        pendingAssistantID = assistantID
        pendingPrompt = trimmedPrompt
        pendingHistory = requestHistory
        return true
    }

    private func streamPreparedPrompt() async {
        guard let assistantID = pendingAssistantID,
              let trimmedPrompt = pendingPrompt else { return }
        let requestHistory = pendingHistory

        do {
            let stream = try aiService.streamReply(
                config: config,
                mode: responseMode,
                prompt: trimmedPrompt,
                context: activeContext,
                history: requestHistory
            )

            for try await chunk in stream {
                guard !Task.isCancelled else { break }
                appendAssistantChunk(chunk, to: assistantID)
            }
            finishAssistantMessage(assistantID)
        } catch is CancellationError {
            finishAssistantMessage(assistantID)
        } catch {
            finishAssistantMessage(assistantID)
            lastError = error.localizedDescription
        }

        isSending = false
        lastSessionTouchedAt = Date()
        pendingAssistantID = nil
        pendingPrompt = nil
        pendingHistory.removeAll()
        syncPresentation()
    }

    func testConnection(for mode: ResponseMode) async throws -> String {
        try await aiService.testConnection(config: config, mode: mode)
    }

    private func appendAssistantChunk(_ chunk: String, to id: UUID) {
        guard let index = messages.firstIndex(where: { $0.id == id }) else { return }
        messages[index].content += chunk
        messages[index].isStreaming = true
    }

    private func finishAssistantMessage(_ id: UUID) {
        guard let index = messages.firstIndex(where: { $0.id == id }) else { return }
        messages[index].isStreaming = false
    }

    private func finishStreamingMessages() {
        for index in messages.indices where messages[index].role == .assistant && messages[index].isStreaming {
            messages[index].isStreaming = false
        }
    }

    private func resetInFlightRequest() {
        sendTask?.cancel()
        sendTask = nil
        isSending = false
        finishStreamingMessages()
        pendingAssistantID = nil
        pendingPrompt = nil
        pendingHistory.removeAll()
    }

    private func syncPresentation() {
        if isStagePinned || isCapturingContext || !messages.isEmpty || lastError != nil {
            launcherPresentation = .expanded
        } else {
            launcherPresentation = .compact
        }
    }

    private func shouldStartNewSession(for signature: String, now: Date) -> Bool {
        guard !messages.isEmpty || activeContext != nil else { return true }
        guard currentSessionSignature == signature else { return true }
        guard let lastSessionTouchedAt else { return false }
        return now.timeIntervalSince(lastSessionTouchedAt) > sessionContinuationInterval
    }

    private func sessionSignature(for context: CapturedContext) -> String {
        [
            context.source.rawValue,
            context.bundleID,
            context.windowTitle,
            context.pageURL ?? "",
            context.source == .screenshot ? context.screenshotURL?.absoluteString ?? "" : ""
        ]
        .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
        .joined(separator: "|")
    }

    private func persistConfig() {
        guard let data = try? JSONEncoder().encode(config) else { return }
        UserDefaults.standard.set(data, forKey: defaultsKey)
    }

    private func persistAPIKeys() {
        do {
            try apiKeyStore.save(config.liteProfile.apiKey, profileID: config.liteProfile.keychainProfileID)
            try apiKeyStore.save(config.maxProfile.apiKey, profileID: config.maxProfile.keychainProfileID)
        } catch {
            lastError = error.localizedDescription
        }
    }

    private func migrateLegacyAPIKeysToKeychain() {
        let legacyLiteKey = config.liteProfile.apiKey.trimmingCharacters(in: .whitespacesAndNewlines)
        let legacyMaxKey = config.maxProfile.apiKey.trimmingCharacters(in: .whitespacesAndNewlines)

        do {
            if !legacyLiteKey.isEmpty, try apiKeyStore.load(profileID: config.liteProfile.keychainProfileID).isEmpty {
                try apiKeyStore.save(legacyLiteKey, profileID: config.liteProfile.keychainProfileID)
            }

            if !legacyMaxKey.isEmpty, try apiKeyStore.load(profileID: config.maxProfile.keychainProfileID).isEmpty {
                try apiKeyStore.save(legacyMaxKey, profileID: config.maxProfile.keychainProfileID)
            }
        } catch {
            lastError = error.localizedDescription
        }
    }

    private func loadAPIKeysFromKeychain() {
        do {
            config.liteProfile.apiKey = try apiKeyStore.load(profileID: config.liteProfile.keychainProfileID)
            config.maxProfile.apiKey = try apiKeyStore.load(profileID: config.maxProfile.keychainProfileID)
        } catch {
            lastError = error.localizedDescription
        }
    }
}
