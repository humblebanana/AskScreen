import Foundation

enum ScreenCaptureError: LocalizedError {
    case cancelled
    case missingBinary
    case processFailed(String)

    var errorDescription: String? {
        switch self {
        case .cancelled:
            return "Screenshot capture was cancelled."
        case .missingBinary:
            return "macOS screenshot tool is not available on this machine."
        case .processFailed(let message):
            return message
        }
    }
}

enum ScreenCaptureService {
    static func captureInteractiveSelection() async throws -> URL {
        let binary = "/usr/sbin/screencapture"
        guard FileManager.default.isExecutableFile(atPath: binary) else {
            throw ScreenCaptureError.missingBinary
        }

        let destination = FileManager.default.temporaryDirectory
            .appendingPathComponent("askscreen-\(UUID().uuidString).png")

        return try await withCheckedThrowingContinuation { continuation in
            let process = Process()
            process.executableURL = URL(fileURLWithPath: binary)
            process.arguments = ["-i", "-s", "-x", destination.path]

            let stderr = Pipe()
            process.standardError = stderr

            process.terminationHandler = { task in
                DispatchQueue.main.async {
                    if task.terminationStatus == 0,
                       FileManager.default.fileExists(atPath: destination.path) {
                        continuation.resume(returning: destination)
                        return
                    }

                    let errorData = stderr.fileHandleForReading.readDataToEndOfFile()
                    let errorText = String(data: errorData, encoding: .utf8)?
                        .trimmingCharacters(in: .whitespacesAndNewlines) ?? ""

                    if !FileManager.default.fileExists(atPath: destination.path) {
                        continuation.resume(throwing: ScreenCaptureError.cancelled)
                    } else {
                        continuation.resume(throwing: ScreenCaptureError.processFailed(errorText.isEmpty ? "Screenshot capture failed." : errorText))
                    }
                }
            }

            do {
                try process.run()
            } catch {
                continuation.resume(throwing: error)
            }
        }
    }
}
