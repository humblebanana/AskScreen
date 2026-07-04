import AppKit
import Foundation

enum AIStreamingError: LocalizedError {
    case missingAPIKey
    case invalidEndpoint
    case invalidResponse
    case requestFailed(String)

    var errorDescription: String? {
        switch self {
        case .missingAPIKey:
            return "Enter an API key in the Home window before sending a prompt."
        case .invalidEndpoint:
            return "The configured streaming endpoint is not a valid URL."
        case .invalidResponse:
            return "The AI endpoint returned an invalid response."
        case .requestFailed(let message):
            return message
        }
    }
}

struct AIStreamingService {
    func testConnection(config: AppConfig, mode: ResponseMode) async throws -> String {
        let probeContext = CapturedContext(
            source: .currentWindow,
            capturedAt: Date(),
            appName: "AskScreen",
            bundleID: "local.askscreen",
            windowTitle: "Connection Test",
            pageURL: nil,
            axContent: "Connection test context.",
            screenshotURL: nil
        )
        let stream = try streamReply(
            config: config,
            mode: mode,
            prompt: "Reply with exactly: connection-ok",
            context: probeContext,
            history: []
        )

        var reply = ""
        for try await chunk in stream {
            reply += chunk
        }

        let trimmed = reply.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else {
            throw AIStreamingError.invalidResponse
        }
        return trimmed
    }

    func streamReply(
        config: AppConfig,
        mode: ResponseMode,
        prompt: String,
        context: CapturedContext?,
        history: [ConversationMessage]
    ) throws -> AsyncThrowingStream<String, Error> {
        let profile = config.profile(for: mode)

        guard let endpoint = makeStreamingEndpoint(from: profile) else {
            throw AIStreamingError.invalidEndpoint
        }

        if endpoint.scheme == "mock" {
            return mockReplyStream(prompt: prompt, context: context)
        }

        guard profile.supportsStreaming else {
            throw AIStreamingError.requestFailed("\(profile.displayName) model is marked as non-streaming. Enable streaming or pick another model profile.")
        }

        let apiKey = profile.apiKey.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !apiKey.isEmpty else {
            throw AIStreamingError.missingAPIKey
        }

        var request = URLRequest(url: endpoint)
        request.httpMethod = "POST"
        request.timeoutInterval = 45
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request = try applyAuthentication(to: request, apiKey: apiKey, mode: profile.apiKeyMode)
        request.httpBody = try JSONSerialization.data(
            withJSONObject: makePayload(config: config, profile: profile, prompt: prompt, context: context, history: history)
        )
        let builtRequest = request

        return AsyncThrowingStream { continuation in
            let task = Task {
                do {
                    let (bytes, response) = try await URLSession.shared.bytes(for: builtRequest)
                    guard let httpResponse = response as? HTTPURLResponse else {
                        throw AIStreamingError.invalidResponse
                    }

                    guard (200...299).contains(httpResponse.statusCode) else {
                        var body = ""
                        for try await line in bytes.lines {
                            body += line + "\n"
                        }
                        let message = body.isEmpty ? "Request failed with HTTP \(httpResponse.statusCode)." : body
                        throw AIStreamingError.requestFailed(Self.sanitizedErrorMessage(message))
                    }

                    for try await line in bytes.lines {
                        guard line.hasPrefix("data: ") else { continue }
                        let payload = String(line.dropFirst(6))

                        if payload == "[DONE]" {
                            break
                        }

                        if let text = Self.extractTextChunk(from: payload), !text.isEmpty {
                            continuation.yield(text)
                        }
                    }

                    continuation.finish()
                } catch {
                    continuation.finish(throwing: error)
                }
            }

            continuation.onTermination = { _ in
                task.cancel()
            }
        }
    }

    private func makeStreamingEndpoint(from profile: ModelProfile) -> URL? {
        guard let endpoint = makeEndpointURL(from: profile) else { return nil }
        guard profile.apiStyle == .geminiNative else { return endpoint }

        guard var components = URLComponents(url: endpoint, resolvingAgainstBaseURL: false) else {
            return endpoint
        }

        if components.path.contains(":generateContent") {
            components.path = components.path.replacingOccurrences(of: ":generateContent", with: ":streamGenerateContent")
        }

        var queryItems = components.queryItems ?? []
        if !queryItems.contains(where: { $0.name == "alt" }) {
            queryItems.append(URLQueryItem(name: "alt", value: "sse"))
        }
        components.queryItems = queryItems
        return components.url
    }

    private func makeEndpointURL(from profile: ModelProfile) -> URL? {
        let rawEndpoint = profile.normalizedEndpoint.isEmpty ? profile.defaultEndpointPath : profile.normalizedEndpoint

        if let absolute = URL(string: rawEndpoint), absolute.scheme != nil {
            return absolute
        }

        let baseURLString = profile.normalizedBaseURL
        guard !baseURLString.isEmpty else { return nil }

        let normalizedBase = baseURLString.hasSuffix("/") ? baseURLString : baseURLString + "/"
        let normalizedEndpoint = rawEndpoint.hasPrefix("/") ? String(rawEndpoint.dropFirst()) : rawEndpoint
        guard let baseURL = URL(string: normalizedBase) else { return nil }
        return URL(string: normalizedEndpoint, relativeTo: baseURL)?.absoluteURL
    }

    private func applyAuthentication(to request: URLRequest, apiKey: String, mode: APIKeyMode) throws -> URLRequest {
        var request = request
        switch mode {
        case .bearerAuthorization:
            request.setValue("Bearer \(apiKey)", forHTTPHeaderField: "Authorization")
        case .xAPIKeyHeader:
            request.setValue(apiKey, forHTTPHeaderField: "x-goog-api-key")
        case .queryParameter:
            guard let url = request.url,
                  var components = URLComponents(url: url, resolvingAgainstBaseURL: false) else {
                throw AIStreamingError.invalidEndpoint
            }
            var items = components.queryItems ?? []
            items.removeAll { $0.name == "key" }
            items.append(URLQueryItem(name: "key", value: apiKey))
            components.queryItems = items
            request.url = components.url
        }
        return request
    }

    private func mockReplyStream(prompt: String, context: CapturedContext?) -> AsyncThrowingStream<String, Error> {
        let summary = [
            "Mock streaming mode enabled. ",
            "Source: \(context?.source.rawValue ?? "none"). ",
            "App: \(context?.appName ?? "N/A"). ",
            "Window: \(context?.windowTitle ?? "N/A"). ",
            "Question: \(prompt)"
        ]

        return AsyncThrowingStream { continuation in
            let task = Task {
                for chunk in summary {
                    try? await Task.sleep(nanoseconds: 120_000_000)
                    continuation.yield(chunk)
                }
                continuation.finish()
            }

            continuation.onTermination = { _ in
                task.cancel()
            }
        }
    }

    private func makePayload(
        config: AppConfig,
        profile: ModelProfile,
        prompt: String,
        context: CapturedContext?,
        history: [ConversationMessage]
    ) throws -> [String: Any] {
        switch profile.apiStyle {
        case .openAICompatible:
            return try makeOpenAIPayload(config: config, profile: profile, prompt: prompt, context: context, history: history)
        case .geminiNative:
            return try makeGeminiPayload(config: config, profile: profile, prompt: prompt, context: context, history: history)
        }
    }

    private func makeOpenAIPayload(
        config: AppConfig,
        profile: ModelProfile,
        prompt: String,
        context: CapturedContext?,
        history: [ConversationMessage]
    ) throws -> [String: Any] {
        var messages: [[String: Any]] = []

        messages.append([
            "role": "system",
            "content": config.systemPrompt
        ])

        for message in history {
            messages.append([
                "role": message.role.rawValue,
                "content": message.content
            ])
        }

        var userContent: [[String: Any]] = [[
            "type": "text",
            "text": promptWithContext(prompt: prompt, context: context)
        ]]

        if profile.supportsImages,
           let screenshotURL = context?.screenshotURL,
           let imageData = try? Data(contentsOf: screenshotURL) {
            userContent.append([
                "type": "image_url",
                "image_url": [
                    "url": "data:image/png;base64,\(imageData.base64EncodedString())"
                ]
            ])
        }

        messages.append([
            "role": "user",
            "content": userContent
        ])

        return [
            "model": profile.normalizedModelName.isEmpty ? ModelProfile.liteDefault.modelName : profile.normalizedModelName,
            "stream": true,
            "temperature": 0.2,
            "messages": messages
        ]
    }

    private func makeGeminiPayload(
        config: AppConfig,
        profile: ModelProfile,
        prompt: String,
        context: CapturedContext?,
        history: [ConversationMessage]
    ) throws -> [String: Any] {
        var contents: [[String: Any]] = []

        for message in history {
            contents.append([
                "role": message.role == .assistant ? "model" : "user",
                "parts": [
                    [
                        "text": message.content
                    ]
                ]
            ])
        }

        var userParts: [[String: Any]] = [[
            "text": promptWithContext(prompt: prompt, context: context)
        ]]

        if profile.supportsImages,
           let screenshotURL = context?.screenshotURL,
           let imageData = try? Data(contentsOf: screenshotURL) {
            userParts.append([
                "inline_data": [
                    "mime_type": "image/png",
                    "data": imageData.base64EncodedString()
                ]
            ])
        }

        contents.append([
            "role": "user",
            "parts": userParts
        ])

        return [
            "systemInstruction": [
                "parts": [
                    [
                        "text": config.systemPrompt
                    ]
                ]
            ],
            "contents": contents,
            "generationConfig": [
                "temperature": 0.2
            ]
        ]
    }

    private func promptWithContext(prompt: String, context: CapturedContext?) -> String {
        guard let context else {
            return """
            User question:
            \(prompt)

            Current screen context: not captured for this turn.
            """
        }

        let trimmedAX = context.axContent.count > 14000 ? String(context.axContent.prefix(14000)) : context.axContent
        let pageURL = context.pageURL ?? "N/A"

        return """
        User question:
        \(prompt)

        Current context source: \(context.source.rawValue)
        App: \(context.appName)
        Window: \(context.windowTitle)
        URL: \(pageURL)

        Accessibility tree text:
        \(trimmedAX)
        """
    }

    private static func extractTextChunk(from payload: String) -> String? {
        guard let data = payload.data(using: .utf8),
              let object = try? JSONSerialization.jsonObject(with: data) else {
            return nil
        }

        if let json = object as? [String: Any] {
            if let choices = json["choices"] as? [[String: Any]],
               let delta = choices.first?["delta"] as? [String: Any] {
                if let text = delta["content"] as? String {
                    return text
                }

                if let array = delta["content"] as? [[String: Any]] {
                    return array.compactMap { $0["text"] as? String }.joined()
                }
            }

            return geminiText(from: json)
        }

        if let array = object as? [[String: Any]] {
            return array.compactMap(geminiText(from:)).joined()
        }

        return nil
    }

    private static func geminiText(from json: [String: Any]) -> String? {
        guard let candidates = json["candidates"] as? [[String: Any]] else { return nil }
        let texts = candidates.compactMap { candidate -> String? in
            guard let content = candidate["content"] as? [String: Any],
                  let parts = content["parts"] as? [[String: Any]] else {
                return nil
            }
            return parts.compactMap { $0["text"] as? String }.joined()
        }
        let combined = texts.joined()
        return combined.isEmpty ? nil : combined
    }

    private static func sanitizedErrorMessage(_ message: String) -> String {
        let rules = [
            (pattern: #"(?i)(key=)[^&\s"]+"#, replacement: "$1[redacted]"),
            (pattern: #"(?i)(authorization:\s*bearer\s+)[^\s"]+"#, replacement: "$1[redacted]"),
            (pattern: #"sk-[A-Za-z0-9_-]{12,}"#, replacement: "[redacted]")
        ]

        return rules.reduce(message) { result, rule in
            guard let regex = try? NSRegularExpression(pattern: rule.pattern) else {
                return result
            }
            let range = NSRange(result.startIndex..<result.endIndex, in: result)
            return regex.stringByReplacingMatches(
                in: result,
                options: [],
                range: range,
                withTemplate: rule.replacement
            )
        }
        .trimmingCharacters(in: .whitespacesAndNewlines)
    }
}
