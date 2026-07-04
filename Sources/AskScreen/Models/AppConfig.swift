import Foundation

private enum AskScreenDefaults {
    static let gatewayBaseURL = "http://104.194.8.254:13000"
    static let liteGeminiModel = "gemini-3-flash-preview"
    static let maxGeminiModel = "gemini-2.5-pro"
}

enum APIStyle: String, CaseIterable, Codable, Identifiable {
    case openAICompatible = "OpenAI Compatible"
    case geminiNative = "Gemini Native"

    var id: String { rawValue }

    var endpointPrompt: String {
        switch self {
        case .openAICompatible:
            return "https://api.openai.com/v1/chat/completions"
        case .geminiNative:
            return "https://generativelanguage.googleapis.com/v1beta/models/gemini-2.5-flash:generateContent"
        }
    }

    var baseURLPrompt: String {
        switch self {
        case .openAICompatible:
            return "https://api.openai.com"
        case .geminiNative:
            return "https://generativelanguage.googleapis.com"
        }
    }

    var endpointPathPrompt: String {
        switch self {
        case .openAICompatible:
            return "/v1/chat/completions"
        case .geminiNative:
            return "/v1beta/models/<model>:generateContent"
        }
    }

    var endpointHelp: String {
        switch self {
        case .openAICompatible:
            return "Use this when your provider exposes an OpenAI-style /v1/chat/completions endpoint."
        case .geminiNative:
            return "Use this when your provider exposes a Gemini /models/...:generateContent endpoint. AskScreen will upgrade it to the streaming variant automatically."
        }
    }
}

enum APIKeyMode: String, CaseIterable, Codable, Identifiable {
    case bearerAuthorization = "Authorization Bearer"
    case xAPIKeyHeader = "x-goog-api-key Header"
    case queryParameter = "URL Query (?key=)"

    var id: String { rawValue }
}

enum ProviderPreset: String, CaseIterable, Identifiable {
    case yoiGeminiNative = "YOI Gemini Native"
    case yoiOpenAICompatible = "YOI OpenAI Compatible"
    case defaults = "Reset Defaults"

    var id: String { rawValue }

    var summary: String {
        switch self {
        case .yoiGeminiNative:
            return "Uses the YOI gateway with Gemini native endpoints and query-string API keys."
        case .yoiOpenAICompatible:
            return "Uses the YOI gateway through the OpenAI-compatible /v1/chat/completions interface."
        case .defaults:
            return "Restores the stock AskScreen profiles."
        }
    }
}

struct ModelProfile: Codable, Equatable {
    var displayName: String
    var apiStyle: APIStyle
    var apiKeyMode: APIKeyMode
    var baseURL: String
    var endpoint: String
    var apiKey: String
    var modelName: String
    var supportsImages: Bool
    var supportsStreaming: Bool
    var maxContextHint: String

    enum CodingKeys: String, CodingKey {
        case displayName
        case apiStyle
        case apiKeyMode
        case baseURL
        case endpoint
        case apiKey
        case modelName
        case supportsImages
        case supportsStreaming
        case maxContextHint
    }

    init(
        displayName: String,
        apiStyle: APIStyle,
        apiKeyMode: APIKeyMode,
        baseURL: String = "",
        endpoint: String,
        apiKey: String = "",
        modelName: String,
        supportsImages: Bool = true,
        supportsStreaming: Bool = true,
        maxContextHint: String = ""
    ) {
        self.displayName = displayName
        self.apiStyle = apiStyle
        self.apiKeyMode = apiKeyMode
        self.baseURL = baseURL
        self.endpoint = endpoint
        self.apiKey = apiKey
        self.modelName = modelName
        self.supportsImages = supportsImages
        self.supportsStreaming = supportsStreaming
        self.maxContextHint = maxContextHint
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        displayName = try container.decode(String.self, forKey: .displayName)
        apiStyle = try container.decode(APIStyle.self, forKey: .apiStyle)
        apiKeyMode = try container.decode(APIKeyMode.self, forKey: .apiKeyMode)
        baseURL = try container.decodeIfPresent(String.self, forKey: .baseURL) ?? ""
        endpoint = try container.decode(String.self, forKey: .endpoint)
        apiKey = try container.decodeIfPresent(String.self, forKey: .apiKey) ?? ""
        modelName = try container.decode(String.self, forKey: .modelName)
        supportsImages = try container.decode(Bool.self, forKey: .supportsImages)
        supportsStreaming = try container.decode(Bool.self, forKey: .supportsStreaming)
        maxContextHint = try container.decode(String.self, forKey: .maxContextHint)
    }

    func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(displayName, forKey: .displayName)
        try container.encode(apiStyle, forKey: .apiStyle)
        try container.encode(apiKeyMode, forKey: .apiKeyMode)
        try container.encode(baseURL, forKey: .baseURL)
        try container.encode(endpoint, forKey: .endpoint)
        try container.encode(modelName, forKey: .modelName)
        try container.encode(supportsImages, forKey: .supportsImages)
        try container.encode(supportsStreaming, forKey: .supportsStreaming)
        try container.encode(maxContextHint, forKey: .maxContextHint)
    }

    static let liteDefault = ModelProfile(
        displayName: "Lite",
        apiStyle: .geminiNative,
        apiKeyMode: .queryParameter,
        baseURL: AskScreenDefaults.gatewayBaseURL,
        endpoint: "",
        modelName: AskScreenDefaults.liteGeminiModel,
        supportsImages: true,
        supportsStreaming: true,
        maxContextHint: "Fast Gemini replies through the YOI gateway."
    )

    static let maxDefault = ModelProfile(
        displayName: "Max",
        apiStyle: .geminiNative,
        apiKeyMode: .queryParameter,
        baseURL: AskScreenDefaults.gatewayBaseURL,
        endpoint: "",
        modelName: AskScreenDefaults.maxGeminiModel,
        supportsImages: true,
        supportsStreaming: true,
        maxContextHint: "Deeper screenshot reasoning through the YOI gateway."
    )

    var normalizedModelName: String {
        modelName.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    var normalizedBaseURL: String {
        baseURL.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    var normalizedEndpoint: String {
        endpoint.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    var keychainProfileID: String {
        switch displayName {
        case "Lite":
            return "lite"
        case "Max":
            return "max"
        default:
            return displayName
                .trimmingCharacters(in: .whitespacesAndNewlines)
                .lowercased()
        }
    }

    var defaultEndpointPath: String {
        switch apiStyle {
        case .openAICompatible:
            return "/v1/chat/completions"
        case .geminiNative:
            let fallbackModel = displayName == "Lite" ? AskScreenDefaults.liteGeminiModel : AskScreenDefaults.maxGeminiModel
            let model = normalizedModelName.isEmpty ? fallbackModel : normalizedModelName
            return "/v1beta/models/\(model):generateContent"
        }
    }
}

struct AppConfig: Codable, Equatable {
    var liteProfile: ModelProfile = .liteDefault
    var maxProfile: ModelProfile = .maxDefault
    var hasAdoptedGeminiStarterConfig = true
    var currentWindowHotKey: CurrentWindowHotKeyOption = .commandShiftSpace
    var screenshotHotKey: ScreenshotHotKeyOption = .commandShiftS
    var systemPrompt = """
    You are AskScreen, a concise desktop AI assistant. Use the provided accessibility-tree context and screenshot data to answer questions about what the user is currently looking at. Be explicit when the context is incomplete.
    """

    enum CodingKeys: String, CodingKey {
        case liteProfile
        case maxProfile
        case hasAdoptedGeminiStarterConfig
        case currentWindowHotKey
        case screenshotHotKey
        case systemPrompt
        case apiStyle
        case apiKeyMode
        case endpoint
        case apiKey
        case liteModel
        case maxModel
    }

    init() {}

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)

        if let liteProfile = try container.decodeIfPresent(ModelProfile.self, forKey: .liteProfile),
           let maxProfile = try container.decodeIfPresent(ModelProfile.self, forKey: .maxProfile) {
            self.liteProfile = liteProfile
            self.maxProfile = maxProfile
            self.hasAdoptedGeminiStarterConfig = try container.decodeIfPresent(Bool.self, forKey: .hasAdoptedGeminiStarterConfig) ?? false
            self.currentWindowHotKey = try container.decodeIfPresent(CurrentWindowHotKeyOption.self, forKey: .currentWindowHotKey) ?? .commandShiftSpace
            self.screenshotHotKey = try container.decodeIfPresent(ScreenshotHotKeyOption.self, forKey: .screenshotHotKey) ?? .commandShiftS
            self.systemPrompt = try container.decodeIfPresent(String.self, forKey: .systemPrompt) ?? Self().systemPrompt
            return
        }

        let apiStyle = try container.decodeIfPresent(APIStyle.self, forKey: .apiStyle) ?? .openAICompatible
        let apiKeyMode = try container.decodeIfPresent(APIKeyMode.self, forKey: .apiKeyMode) ?? .bearerAuthorization
        let endpoint = try container.decodeIfPresent(String.self, forKey: .endpoint) ?? APIStyle.openAICompatible.endpointPrompt
        let apiKey = try container.decodeIfPresent(String.self, forKey: .apiKey) ?? ""
        let liteModel = try container.decodeIfPresent(String.self, forKey: .liteModel) ?? ModelProfile.liteDefault.modelName
        let maxModel = try container.decodeIfPresent(String.self, forKey: .maxModel) ?? ModelProfile.maxDefault.modelName

        self.liteProfile = ModelProfile(
            displayName: "Lite",
            apiStyle: apiStyle,
            apiKeyMode: apiKeyMode,
            baseURL: "",
            endpoint: endpoint,
            apiKey: apiKey,
            modelName: liteModel,
            supportsImages: true,
            supportsStreaming: true,
            maxContextHint: ModelProfile.liteDefault.maxContextHint
        )
        self.maxProfile = ModelProfile(
            displayName: "Max",
            apiStyle: apiStyle,
            apiKeyMode: apiKeyMode,
            baseURL: "",
            endpoint: endpoint,
            apiKey: apiKey,
            modelName: maxModel,
            supportsImages: true,
            supportsStreaming: true,
            maxContextHint: ModelProfile.maxDefault.maxContextHint
        )
        self.hasAdoptedGeminiStarterConfig = false
        self.currentWindowHotKey = try container.decodeIfPresent(CurrentWindowHotKeyOption.self, forKey: .currentWindowHotKey) ?? .commandShiftSpace
        self.screenshotHotKey = try container.decodeIfPresent(ScreenshotHotKeyOption.self, forKey: .screenshotHotKey) ?? .commandShiftS
        self.systemPrompt = try container.decodeIfPresent(String.self, forKey: .systemPrompt) ?? Self().systemPrompt
    }

    func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(liteProfile, forKey: .liteProfile)
        try container.encode(maxProfile, forKey: .maxProfile)
        try container.encode(hasAdoptedGeminiStarterConfig, forKey: .hasAdoptedGeminiStarterConfig)
        try container.encode(currentWindowHotKey, forKey: .currentWindowHotKey)
        try container.encode(screenshotHotKey, forKey: .screenshotHotKey)
        try container.encode(systemPrompt, forKey: .systemPrompt)
    }

    func profile(for mode: ResponseMode) -> ModelProfile {
        switch mode {
        case .lite:
            return liteProfile
        case .max:
            return maxProfile
        }
    }

    mutating func applyPreset(_ preset: ProviderPreset) {
        switch preset {
        case .yoiGeminiNative:
            let liteKey = liteProfile.apiKey
            let maxKey = maxProfile.apiKey
            liteProfile = ModelProfile(
                displayName: "Lite",
                apiStyle: .geminiNative,
                apiKeyMode: .queryParameter,
                baseURL: AskScreenDefaults.gatewayBaseURL,
                endpoint: "",
                apiKey: liteKey,
                modelName: AskScreenDefaults.liteGeminiModel,
                supportsImages: true,
                supportsStreaming: true,
                maxContextHint: "Fast Gemini replies through the YOI gateway."
            )
            maxProfile = ModelProfile(
                displayName: "Max",
                apiStyle: .geminiNative,
                apiKeyMode: .queryParameter,
                baseURL: AskScreenDefaults.gatewayBaseURL,
                endpoint: "",
                apiKey: maxKey,
                modelName: AskScreenDefaults.maxGeminiModel,
                supportsImages: true,
                supportsStreaming: true,
                maxContextHint: "Deeper screenshot reasoning through the YOI gateway."
            )
        case .yoiOpenAICompatible:
            let liteKey = liteProfile.apiKey
            let maxKey = maxProfile.apiKey
            liteProfile = ModelProfile(
                displayName: "Lite",
                apiStyle: .openAICompatible,
                apiKeyMode: .bearerAuthorization,
                baseURL: AskScreenDefaults.gatewayBaseURL,
                endpoint: "/v1/chat/completions",
                apiKey: liteKey,
                modelName: AskScreenDefaults.liteGeminiModel,
                supportsImages: true,
                supportsStreaming: true,
                maxContextHint: "Fast Gemini replies through the OpenAI-compatible YOI endpoint."
            )
            maxProfile = ModelProfile(
                displayName: "Max",
                apiStyle: .openAICompatible,
                apiKeyMode: .bearerAuthorization,
                baseURL: AskScreenDefaults.gatewayBaseURL,
                endpoint: "/v1/chat/completions",
                apiKey: maxKey,
                modelName: AskScreenDefaults.maxGeminiModel,
                supportsImages: true,
                supportsStreaming: true,
                maxContextHint: "Higher-quality screenshot reasoning through the OpenAI-compatible YOI endpoint."
            )
        case .defaults:
            let liteKey = liteProfile.apiKey
            let maxKey = maxProfile.apiKey
            liteProfile = .liteDefault
            maxProfile = .maxDefault
            liteProfile.apiKey = liteKey
            maxProfile.apiKey = maxKey
        }
        hasAdoptedGeminiStarterConfig = true
    }
}
