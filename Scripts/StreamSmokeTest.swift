import Foundation

@main
struct StreamSmokeTest {
    static func main() async throws {
        let endpoint = CommandLine.arguments.dropFirst().first ?? "http://127.0.0.1:8787/v1/chat/completions"

        var config = AppConfig()
        config.endpoint = endpoint
        config.apiKey = "test-key"
        config.systemPrompt = "Be brief."

        let context = CapturedContext(
            source: .currentWindow,
            capturedAt: Date(),
            appName: "SmokeApp",
            bundleID: "local.smoke",
            windowTitle: "Smoke Window",
            pageURL: "https://example.com",
            axContent: "First line\nSecond line",
            screenshotURL: nil
        )

        let service = AIStreamingService()
        let stream = try service.streamReply(
            config: config,
            mode: .lite,
            prompt: "What is visible?",
            context: context,
            history: []
        )

        var collected = ""
        for try await chunk in stream {
            collected += chunk
        }

        print(collected)
    }
}
