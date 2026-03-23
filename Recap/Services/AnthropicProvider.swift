import Foundation

/// Anthropic API backend. Streaming via SSE POST /v1/messages, content_block_delta events.
final class AnthropicProvider: LLMService {
    let backendName = "anthropic"

    private let model: String
    private let baseURL: URL

    init(model: String = "claude-sonnet-4-20250514", baseURL: URL = URL(string: "https://api.anthropic.com")!) {
        self.model = model
        self.baseURL = baseURL
    }

    private var apiKey: String? {
        KeychainService.get(forService: "anthropic")
    }

    var isAvailable: Bool {
        get async { apiKey != nil }
    }

    func generate(prompt: String, stream: @escaping LLMStreamCallback) async throws -> LLMGenerationResult {
        guard let apiKey else { throw LLMError.apiKeyMissing }

        let url = baseURL.appendingPathComponent("v1/messages")
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue(apiKey, forHTTPHeaderField: "x-api-key")
        request.setValue("2023-06-01", forHTTPHeaderField: "anthropic-version")
        request.timeoutInterval = 300

        let body: [String: Any] = [
            "model": model,
            "max_tokens": 4096,
            "messages": [["role": "user", "content": prompt]],
            "stream": true,
        ]
        request.httpBody = try JSONSerialization.data(withJSONObject: body)

        let startTime = Date()
        var fullContent = ""
        var retryCount = 0

        while retryCount <= 2 {
            do {
                let (bytes, response) = try await URLSession.shared.bytes(for: request)
                guard let httpResponse = response as? HTTPURLResponse else {
                    throw LLMError.connectionFailed("Invalid response")
                }

                if httpResponse.statusCode == 429 {
                    retryCount += 1
                    if retryCount > 2 { throw LLMError.rateLimited }
                    try await Task.sleep(for: .seconds(Double(retryCount) * 2))
                    continue
                }

                guard httpResponse.statusCode == 200 else {
                    throw LLMError.connectionFailed("HTTP \(httpResponse.statusCode)")
                }

                for try await line in bytes.lines {
                    guard line.hasPrefix("data: ") else { continue }
                    let jsonStr = String(line.dropFirst(6))

                    guard let data = jsonStr.data(using: .utf8),
                          let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
                          let type = json["type"] as? String else {
                        continue
                    }

                    if type == "content_block_delta",
                       let delta = json["delta"] as? [String: Any],
                       let text = delta["text"] as? String {
                        fullContent += text
                        stream(text)
                    }

                    if type == "message_stop" { break }

                    // Detect refusals
                    if type == "content_block_start",
                       let contentBlock = json["content_block"] as? [String: Any],
                       let blockType = contentBlock["type"] as? String,
                       blockType == "tool_use" {
                        throw LLMError.modelRefusal
                    }
                }
                break
            } catch let error as LLMError {
                throw error
            } catch {
                retryCount += 1
                if retryCount > 2 { throw LLMError.connectionFailed(error.localizedDescription) }
                try await Task.sleep(for: .seconds(Double(retryCount) * 2))
            }
        }

        guard !fullContent.isEmpty else { throw LLMError.emptyResponse }

        return LLMGenerationResult(
            content: fullContent,
            backend: backendName,
            modelName: model,
            durationSeconds: Date().timeIntervalSince(startTime)
        )
    }
}
