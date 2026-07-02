import SwiftUI

struct HomeView: View {
    @EnvironmentObject private var state: AppState
    @State private var selectedMode: ResponseMode = .lite
    @State private var isAdvancedExpanded = false

    var body: some View {
        HStack(spacing: 0) {
            sidebar
            Divider()
            mainContent
        }
        .frame(minWidth: 1040, minHeight: 780)
        .background(Color.white)
    }

    private var sidebar: some View {
        VStack(alignment: .leading, spacing: 22) {
            HStack(spacing: 10) {
                ZStack {
                    RoundedRectangle(cornerRadius: 11, style: .continuous)
                        .fill(Color.accentColor.opacity(0.14))
                        .frame(width: 34, height: 34)
                    Image(systemName: "sparkles.rectangle.stack.fill")
                        .font(.system(size: 16, weight: .semibold))
                        .foregroundStyle(Color.accentColor)
                }

                Text("AskScreen")
                    .font(.system(size: 24, weight: .bold))
                    .foregroundStyle(.primary)
            }
            .padding(.top, 6)

            SidebarItem(title: "Home", icon: "house", isSelected: true)

            VStack(alignment: .leading, spacing: 10) {
                Text("Current setup")
                    .font(.system(size: 12, weight: .bold))
                    .foregroundStyle(.secondary)
                    .tracking(1.2)

                SidebarStatusPill(
                    title: currentProviderTitle,
                    subtitle: "\(state.config.liteProfile.normalizedModelName) / \(state.config.maxProfile.normalizedModelName)"
                )

                SidebarStatusPill(
                    title: permissionsReady ? "Permissions ready" : "Permissions needed",
                    subtitle: permissionsReady ? "AXTree + screenshot available" : permissionSummary
                )
            }

            Spacer()
        }
        .padding(.horizontal, 18)
        .padding(.vertical, 18)
        .frame(width: 208, alignment: .topLeading)
        .background(Color.white)
    }

    private var mainContent: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 34) {
                hero
                hotkeysSection
                permissionsSection
                routeSection
            }
            .frame(maxWidth: 940, alignment: .leading)
            .padding(.horizontal, 56)
            .padding(.vertical, 42)
        }
        .background(Color.clear)
    }

    private var hero: some View {
        VStack(alignment: .leading, spacing: 18) {
            Text("askscreen")
                .font(.system(size: 44, weight: .bold))
                .foregroundStyle(.primary)

            Text("Your AI for everything on screen. Trigger a hotkey from any window and chat with the frontmost AXTree or a screenshot.")
                .font(.system(size: 18))
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)

            HStack(spacing: 12) {
                Button("Capture current window") {
                    state.requestCurrentWindowCapture()
                }
                .buttonStyle(PrimaryActionButtonStyle())

                Button("Capture screenshot") {
                    state.requestScreenshotCapture()
                }
                .buttonStyle(SecondaryActionButtonStyle())

                if let error = state.lastError, !error.isEmpty {
                    Text(error)
                        .font(.system(size: 12, weight: .medium))
                        .foregroundStyle(.orange)
                        .lineLimit(2)
                }
            }

            HStack(spacing: 26) {
                OverviewStat(title: "Context", value: "AXTree + Screenshot")
                OverviewStat(title: "Routes", value: "\(state.config.liteProfile.normalizedModelName) / \(state.config.maxProfile.normalizedModelName)")
                OverviewStat(title: "Transport", value: currentProviderTitle)
            }
            .padding(.top, 4)

            Divider()
                .padding(.top, 8)
        }
    }

    private var hotkeysSection: some View {
        SettingsSection(title: "HOTKEYS") {
            VStack(spacing: 0) {
                HotkeyRow(
                    keys: state.config.currentWindowHotKey.keyCaps,
                    title: "Chat with current window",
                    subtitle: "Reads the active window AXTree and opens the panel.",
                    status: currentWindowHotKeyStatus
                )
                Divider()
                HotkeyRow(
                    keys: state.config.screenshotHotKey.keyCaps,
                    title: "Chat with a screenshot",
                    subtitle: "Starts the native macOS screenshot flow, then adds AXTree context.",
                    status: screenshotHotKeyStatus
                )
            }

            HStack(spacing: 14) {
                HotkeyPickerCard(
                    title: "Current window",
                    selectionText: state.config.currentWindowHotKey.title
                ) {
                    Picker("Current window", selection: currentWindowHotKeyBinding) {
                        ForEach(CurrentWindowHotKeyOption.allCases) { option in
                            Text("\(option.title)  \(option.summary)").tag(option)
                        }
                    }
                    .pickerStyle(.menu)
                    .labelsHidden()
                }

                HotkeyPickerCard(
                    title: "Screenshot",
                    selectionText: state.config.screenshotHotKey.title
                ) {
                    Picker("Screenshot", selection: screenshotHotKeyBinding) {
                        ForEach(ScreenshotHotKeyOption.allCases) { option in
                            Text("\(option.title)  \(option.summary)").tag(option)
                        }
                    }
                    .pickerStyle(.menu)
                    .labelsHidden()
                }
            }
        }
    }

    private var permissionsSection: some View {
        SettingsSection(title: "PERMISSIONS") {
            VStack(spacing: 0) {
                PermissionRow(
                    title: "Accessibility",
                    subtitle: "Required to read window content from other apps.",
                    isGranted: state.permissions.accessibilityGranted,
                    onRequest: {
                        PermissionService.requestAccessibility()
                        state.refreshPermissions()
                    },
                    onSettings: {
                        PermissionService.openSystemSettings(for: .accessibility)
                    }
                )

                Divider()

                PermissionRow(
                    title: "Screen Recording",
                    subtitle: "Required to capture screenshots for AI analysis.",
                    isGranted: state.permissions.screenRecordingGranted,
                    onRequest: {
                        PermissionService.requestScreenRecording()
                        state.refreshPermissions()
                    },
                    onSettings: {
                        PermissionService.openSystemSettings(for: .screenRecording)
                    }
                )
            }
        }
    }

    private var routeSection: some View {
        SettingsSection(title: "MODEL ROUTES") {
            VStack(alignment: .leading, spacing: 16) {
                HStack(spacing: 10) {
                    RouteModeTab(title: ResponseMode.lite.rawValue, isSelected: selectedMode == .lite) {
                        selectedMode = .lite
                    }
                    RouteModeTab(title: ResponseMode.max.rawValue, isSelected: selectedMode == .max) {
                        selectedMode = .max
                    }

                    Spacer()

                    ForEach(ProviderPreset.allCases) { preset in
                        Button(preset.rawValue) {
                            state.applyProviderPreset(preset)
                        }
                        .buttonStyle(SecondaryActionButtonStyle(compact: true))
                    }
                }

                RouteSummaryCard(profile: selectedProfile)

                DisclosureGroup(isExpanded: $isAdvancedExpanded) {
                    VStack(alignment: .leading, spacing: 16) {
                        RouteEditorCard(mode: selectedMode, profile: selectedProfileBinding)
                        systemPromptSection
                    }
                    .padding(.top, 14)
                } label: {
                    HStack {
                        VStack(alignment: .leading, spacing: 4) {
                            Text("Advanced settings")
                                .font(.system(size: 15, weight: .semibold))
                            Text("Edit endpoints, API key handling, and the system prompt.")
                                .font(.system(size: 12))
                                .foregroundStyle(.secondary)
                        }

                        Spacer()
                    }
                    .padding(.horizontal, 16)
                    .padding(.vertical, 14)
                    .background(
                        RoundedRectangle(cornerRadius: 16, style: .continuous)
                            .fill(Color(nsColor: .controlBackgroundColor))
                            .overlay(
                                RoundedRectangle(cornerRadius: 16, style: .continuous)
                                    .stroke(Color.black.opacity(0.06), lineWidth: 1)
                            )
                    )
                }
            }
        }
    }

    private var systemPromptSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("System prompt")
                .font(.system(size: 15, weight: .semibold))

            TextEditor(text: $state.config.systemPrompt)
                .font(.system(size: 14))
                .frame(minHeight: 150)
                .padding(12)
                .background(
                    RoundedRectangle(cornerRadius: 14, style: .continuous)
                        .fill(Color.white)
                        .overlay(
                            RoundedRectangle(cornerRadius: 14, style: .continuous)
                                .stroke(Color.black.opacity(0.08), lineWidth: 1)
                        )
                )

            Text("API key fields stay editable in this window. AskScreen uses AXTree and optional screenshots as context, then streams the reply back into the launcher.")
                .font(.system(size: 12))
                .foregroundStyle(.secondary)
        }
    }

    private var selectedProfile: ModelProfile {
        state.config.profile(for: selectedMode)
    }

    private var selectedProfileBinding: Binding<ModelProfile> {
        Binding {
            state.config.profile(for: selectedMode)
        } set: { value in
            switch selectedMode {
            case .lite:
                state.config.liteProfile = value
            case .max:
                state.config.maxProfile = value
            }
        }
    }

    private var currentWindowHotKeyBinding: Binding<CurrentWindowHotKeyOption> {
        Binding {
            state.config.currentWindowHotKey
        } set: { value in
            state.config.currentWindowHotKey = value
        }
    }

    private var screenshotHotKeyBinding: Binding<ScreenshotHotKeyOption> {
        Binding {
            state.config.screenshotHotKey
        } set: { value in
            state.config.screenshotHotKey = value
        }
    }

    private var currentWindowHotKeyStatus: HotKeyRegistrationStatus? {
        state.hotKeyStatuses.first(where: { $0.action == .currentWindow })
    }

    private var screenshotHotKeyStatus: HotKeyRegistrationStatus? {
        state.hotKeyStatuses.first(where: { $0.action == .screenshot })
    }

    private var permissionsReady: Bool {
        state.permissions.accessibilityGranted && state.permissions.screenRecordingGranted
    }

    private var currentProviderTitle: String {
        let profiles = [state.config.liteProfile, state.config.maxProfile]
        if profiles.allSatisfy({ $0.apiStyle == .geminiNative }) {
            return "Gemini native"
        }
        if profiles.allSatisfy({ $0.apiStyle == .openAICompatible }) {
            return "OpenAI compatible"
        }
        return "Hybrid"
    }

    private var permissionSummary: String {
        switch (state.permissions.accessibilityGranted, state.permissions.screenRecordingGranted) {
        case (true, true):
            return "2 of 2 granted"
        case (true, false), (false, true):
            return "1 of 2 granted"
        case (false, false):
            return "0 of 2 granted"
        }
    }
}

private struct SettingsSection<Content: View>: View {
    let title: String
    @ViewBuilder let content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            Text(title)
                .font(.system(size: 13, weight: .bold))
                .tracking(1.8)
                .foregroundStyle(.secondary)

            content

            Divider()
                .padding(.top, 6)
        }
    }
}

private struct SidebarItem: View {
    let title: String
    let icon: String
    let isSelected: Bool

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: icon)
                .font(.system(size: 17, weight: .semibold))
            Text(title)
                .font(.system(size: 17, weight: .semibold))
        }
        .foregroundStyle(isSelected ? Color.white : Color.primary)
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .fill(isSelected ? Color.accentColor : Color.clear)
        )
    }
}

private struct SidebarStatusPill: View {
    let title: String
    let subtitle: String

    var body: some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(title)
                .font(.system(size: 13, weight: .semibold))
            Text(subtitle)
                .font(.system(size: 11))
                .foregroundStyle(.secondary)
                .lineLimit(2)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 10)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .fill(Color(nsColor: .controlBackgroundColor))
        )
    }
}

private struct OverviewStat: View {
    let title: String
    let value: String

    var body: some View {
        VStack(alignment: .leading, spacing: 5) {
            Text(title.uppercased())
                .font(.system(size: 10, weight: .bold))
                .tracking(1.2)
                .foregroundStyle(.secondary)
            Text(value)
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(.primary)
                .lineLimit(2)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

private struct HotkeyRow: View {
    let keys: [String]
    let title: String
    let subtitle: String
    let status: HotKeyRegistrationStatus?

    var body: some View {
        HStack(spacing: 26) {
            HStack(spacing: 6) {
                ForEach(keys, id: \.self) { key in
                    Text(key)
                        .font(.system(size: 13, weight: .semibold))
                        .padding(.horizontal, 10)
                        .padding(.vertical, 8)
                        .background(
                            RoundedRectangle(cornerRadius: 10, style: .continuous)
                                .fill(Color.white)
                                .overlay(
                                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                                        .stroke(Color.black.opacity(0.08), lineWidth: 1)
                                )
                        )
                }
            }
            .frame(width: 190, alignment: .leading)

            VStack(alignment: .leading, spacing: 4) {
                Text(title)
                    .font(.system(size: 18, weight: .semibold))
                Text(subtitle)
                    .font(.system(size: 13))
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }

            Spacer()

            if let status {
                Text(status.isRegistered ? "Ready" : "Failed")
                    .font(.system(size: 12, weight: .bold))
                    .foregroundStyle(status.isRegistered ? .green : .orange)
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 18)
        .background(
            RoundedRectangle(cornerRadius: 0, style: .continuous)
                .fill(Color.white)
        )
    }
}

private struct PermissionRow: View {
    let title: String
    let subtitle: String
    let isGranted: Bool
    let onRequest: () -> Void
    let onSettings: () -> Void

    var body: some View {
        HStack(spacing: 16) {
            Image(systemName: isGranted ? "checkmark.shield.fill" : "exclamationmark.shield.fill")
                .font(.system(size: 24))
                .foregroundStyle(isGranted ? .green : .orange)
                .frame(width: 34)

            VStack(alignment: .leading, spacing: 4) {
                Text(title)
                    .font(.system(size: 17, weight: .semibold))
                Text(subtitle)
                    .font(.system(size: 13))
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }

            Spacer()

            Text(isGranted ? "Granted" : "Not granted")
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(isGranted ? Color.secondary : Color.orange)

            if !isGranted {
                Button("Request", action: onRequest)
                    .buttonStyle(SecondaryActionButtonStyle(compact: true))
            }

            Button("Settings", action: onSettings)
                .buttonStyle(SecondaryActionButtonStyle(compact: true))
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 18)
        .background(
            RoundedRectangle(cornerRadius: 0, style: .continuous)
                .fill(Color.white)
        )
    }
}

private struct HotkeyPickerCard<Content: View>: View {
    let title: String
    let selectionText: String
    @ViewBuilder let content: Content

    var body: some View {
        HStack {
            VStack(alignment: .leading, spacing: 4) {
                Text(title)
                    .font(.system(size: 13, weight: .semibold))
                Text(selectionText)
                    .font(.system(size: 12))
                    .foregroundStyle(.secondary)
            }

            Spacer()
            content
        }
        .padding(14)
        .background(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .fill(Color(nsColor: .controlBackgroundColor))
                .overlay(
                    RoundedRectangle(cornerRadius: 14, style: .continuous)
                        .stroke(Color.black.opacity(0.08), lineWidth: 1)
                )
        )
    }
}

private struct RouteModeTab: View {
    let title: String
    let isSelected: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Text(title)
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(isSelected ? Color.white : Color.primary)
                .padding(.horizontal, 14)
                .padding(.vertical, 8)
                .background(
                    Capsule(style: .continuous)
                        .fill(isSelected ? Color.accentColor : Color.white)
                )
        }
        .buttonStyle(.plain)
    }
}

private struct RouteSummaryCard: View {
    let profile: ModelProfile

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                VStack(alignment: .leading, spacing: 5) {
                    Text(profile.normalizedModelName.isEmpty ? "Unset model" : profile.normalizedModelName)
                        .font(.system(size: 21, weight: .bold))
                    Text(profile.apiStyle == .geminiNative ? "Gemini native route" : "OpenAI-compatible route")
                        .font(.system(size: 13))
                        .foregroundStyle(.secondary)
                }

                Spacer()

                HStack(spacing: 8) {
                    SummaryChip(label: profile.supportsStreaming ? "Streaming" : "Non-streaming")
                    SummaryChip(label: profile.supportsImages ? "Images" : "Text only")
                }
            }

            Divider()

            KeyValueLine(label: "Base URL", value: profile.normalizedBaseURL.isEmpty ? "Not set" : profile.normalizedBaseURL)
            KeyValueLine(label: "Endpoint", value: profile.normalizedEndpoint.isEmpty ? profile.defaultEndpointPath : profile.normalizedEndpoint)
            KeyValueLine(label: "Auth", value: profile.apiKeyMode.rawValue)
            KeyValueLine(label: "Context hint", value: profile.maxContextHint.isEmpty ? "None" : profile.maxContextHint)
        }
        .padding(18)
        .background(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .fill(Color(nsColor: .controlBackgroundColor))
                .overlay(
                    RoundedRectangle(cornerRadius: 16, style: .continuous)
                        .stroke(Color.black.opacity(0.08), lineWidth: 1)
                )
        )
    }

}

private struct SummaryChip: View {
    let label: String

    var body: some View {
        Text(label)
            .font(.system(size: 11, weight: .semibold))
            .foregroundStyle(Color.accentColor)
            .padding(.horizontal, 10)
            .padding(.vertical, 6)
            .background(
                Capsule(style: .continuous)
                    .fill(Color.accentColor.opacity(0.12))
            )
    }
}

private struct KeyValueLine: View {
    let label: String
    let value: String

    var body: some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(label.uppercased())
                .font(.system(size: 10, weight: .bold))
                .tracking(1.0)
                .foregroundStyle(.secondary)
            Text(value)
                .font(.system(size: 13, weight: .medium))
                .textSelection(.enabled)
        }
    }
}

private struct RouteEditorCard: View {
    @EnvironmentObject private var state: AppState
    let mode: ResponseMode
    @Binding var profile: ModelProfile
    @State private var probeState: RouteProbeState = .idle

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                Text("Route editor")
                    .font(.system(size: 18, weight: .semibold))
                Spacer()
                RouteConnectionProbeButton(mode: mode, probeState: $probeState)
            }

            Text("Gateway settings below are shared by Lite and Max. Only the model name and context hint are mode-specific.")
                .font(.system(size: 12))
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)

            Picker("Protocol", selection: sharedAPIStyleBinding) {
                ForEach(APIStyle.allCases) { style in
                    Text(style.rawValue).tag(style)
                }
            }
            .pickerStyle(.segmented)

            Picker("API Key Mode", selection: sharedAPIKeyModeBinding) {
                ForEach(APIKeyMode.allCases) { keyMode in
                    Text(keyMode.rawValue).tag(keyMode)
                }
            }
            .pickerStyle(.menu)

            DetailTextField(title: "Model", text: $profile.modelName, prompt: mode == .lite ? "gemini-3-flash-preview" : "gemini-2.5-pro")
            DetailTextField(title: "Base URL", text: sharedBaseURLBinding, prompt: profile.apiStyle.baseURLPrompt)
            DetailTextField(title: "Endpoint path or URL", text: sharedEndpointBinding, prompt: profile.apiStyle.endpointPathPrompt)
            DetailSecureField(title: "API Key", text: sharedAPIKeyBinding, prompt: "sk-...")

            HStack(spacing: 18) {
                Toggle("Supports screenshots", isOn: $profile.supportsImages)
                Toggle("Supports streaming", isOn: $profile.supportsStreaming)
            }
            .toggleStyle(.switch)

            DetailTextField(title: "Context hint", text: $profile.maxContextHint, prompt: "How should this route be used?")

            switch probeState {
            case .idle:
                EmptyView()
            case .running:
                Label("Testing live connection...", systemImage: "bolt.horizontal.circle")
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(.secondary)
            case .success(let reply):
                Label(reply, systemImage: "checkmark.circle.fill")
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(.green)
                    .lineLimit(2)
            case .failure(let message):
                Label(message, systemImage: "xmark.circle.fill")
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(.red)
                    .lineLimit(3)
            }
        }
        .padding(18)
        .background(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .fill(Color.white)
                .overlay(
                    RoundedRectangle(cornerRadius: 16, style: .continuous)
                        .stroke(Color.black.opacity(0.08), lineWidth: 1)
                )
        )
    }

    private var sharedAPIStyleBinding: Binding<APIStyle> {
        Binding {
            state.config.liteProfile.apiStyle
        } set: { value in
            state.config.liteProfile.apiStyle = value
            state.config.maxProfile.apiStyle = value
        }
    }

    private var sharedAPIKeyModeBinding: Binding<APIKeyMode> {
        Binding {
            state.config.liteProfile.apiKeyMode
        } set: { value in
            state.config.liteProfile.apiKeyMode = value
            state.config.maxProfile.apiKeyMode = value
        }
    }

    private var sharedBaseURLBinding: Binding<String> {
        Binding {
            state.config.liteProfile.baseURL
        } set: { value in
            state.config.liteProfile.baseURL = value
            state.config.maxProfile.baseURL = value
        }
    }

    private var sharedEndpointBinding: Binding<String> {
        Binding {
            state.config.liteProfile.endpoint
        } set: { value in
            state.config.liteProfile.endpoint = value
            state.config.maxProfile.endpoint = value
        }
    }

    private var sharedAPIKeyBinding: Binding<String> {
        Binding {
            state.config.liteProfile.apiKey
        } set: { value in
            state.config.liteProfile.apiKey = value
            state.config.maxProfile.apiKey = value
        }
    }
}

private struct DetailTextField: View {
    let title: String
    @Binding var text: String
    let prompt: String

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title)
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(.secondary)

            TextField(prompt, text: $text)
                .textFieldStyle(PlainDetailFieldStyle())
        }
    }
}

private struct DetailSecureField: View {
    let title: String
    @Binding var text: String
    let prompt: String

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title)
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(.secondary)

            SecureField(prompt, text: $text)
                .textFieldStyle(PlainDetailFieldStyle())
        }
    }
}

private struct PlainDetailFieldStyle: TextFieldStyle {
    func _body(configuration: TextField<_Label>) -> some View {
        configuration
            .font(.system(size: 14))
            .padding(.horizontal, 12)
            .padding(.vertical, 10)
            .background(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .fill(Color(nsColor: .controlBackgroundColor))
                    .overlay(
                        RoundedRectangle(cornerRadius: 12, style: .continuous)
                            .stroke(Color.black.opacity(0.06), lineWidth: 1)
                    )
            )
    }
}

private struct RouteConnectionProbeButton: View {
    @EnvironmentObject private var state: AppState
    let mode: ResponseMode
    @Binding var probeState: RouteProbeState

    var body: some View {
        Button("Test connection") {
            runConnectionProbe()
        }
        .buttonStyle(SecondaryActionButtonStyle(compact: true))
        .disabled(probeState == .running)
    }

    private func runConnectionProbe() {
        probeState = .running
        Task {
            do {
                let reply = try await state.testConnection(for: mode)
                await MainActor.run {
                    probeState = .success(reply)
                }
            } catch {
                await MainActor.run {
                    probeState = .failure(error.localizedDescription)
                }
            }
        }
    }
}

private enum RouteProbeState: Equatable {
    case idle
    case running
    case success(String)
    case failure(String)
}

private struct PrimaryActionButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 14, weight: .semibold))
            .foregroundStyle(.white)
            .padding(.horizontal, 16)
            .padding(.vertical, 10)
            .background(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .fill(Color.accentColor)
            )
            .scaleEffect(configuration.isPressed ? 0.98 : 1)
    }
}

private struct SecondaryActionButtonStyle: ButtonStyle {
    var compact = false

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: compact ? 12 : 14, weight: .semibold))
            .foregroundStyle(.primary)
            .padding(.horizontal, compact ? 12 : 16)
            .padding(.vertical, compact ? 8 : 10)
            .background(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .fill(Color.white)
                    .overlay(
                        RoundedRectangle(cornerRadius: 12, style: .continuous)
                            .stroke(Color.black.opacity(0.08), lineWidth: 1)
                    )
            )
            .scaleEffect(configuration.isPressed ? 0.98 : 1)
    }
}
