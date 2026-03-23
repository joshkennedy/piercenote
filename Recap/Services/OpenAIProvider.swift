import Foundation

/// OpenAI API backend. Streaming via SSE POST /chat/completions.
final class OpenAIProvider: LLMService {
    let backendName = "openai"

    private let model: String
    private let baseURL: URL

    init(model: String = "gpt-4o", baseURL: URL = URL(string: "https://api.openai.com/v1")!) {
        self.model = model
        self.baseURL = baseURL
    }

    private var apiKey: String? {
        KeychainService.get(forService: "openai")
    }

    var isAvailable: Bool {
        get async { apiKey != nil }
    }

    func generate(prompt: String, stream: @escaping LLMStreamCallback) async throws -> LLMGenerationResult {
        guard let apiKey else { throw LLMError.apiKeyMissing }

        let url = baseURL.appendingPathComponent("chat/completions")
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue("Bearer \(apiKey)", forHTTPHeaderField: "Authorization")
        request.timeoutInterval = 300

        let body: [String: Any] = [
            "model": model,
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
                    if jsonStr == "[DONE]" { break }

                    guard let data = jsonStr.data(using: .utf8),
                          let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
                          let choices = json["choices"] as? [[String: Any]],
                          let delta = choices.first?["delta"] as? [String: Any],
                          let content = delta["content"] as? String else {
                        continue
                    }
                    fullContent += content
                    stream(content)
                }
                break // Success — exit retry loop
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
