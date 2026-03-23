import Foundation

/// Ollama local LLM backend. Streaming via POST /api/generate, newline-delimited JSON.
final class OllamaProvider: LLMService {
    let backendName = "ollama"

    private let baseURL: URL
    private let model: String

    init(baseURL: URL = URL(string: "http://localhost:11434")!, model: String = "llama3.2") {
        self.baseURL = baseURL
        self.model = model
    }

    var isAvailable: Bool {
        get async {
            let url = baseURL.appendingPathComponent("api/tags")
            var request = URLRequest(url: url)
            request.timeoutInterval = 3
            do {
                let (_, response) = try await URLSession.shared.data(for: request)
                return (response as? HTTPURLResponse)?.statusCode == 200
            } catch {
                return false
            }
        }
    }

    func generate(prompt: String, stream: @escaping LLMStreamCallback) async throws -> LLMGenerationResult {
        let url = baseURL.appendingPathComponent("api/generate")
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.timeoutInterval = 300

        let body: [String: Any] = [
            "model": model,
            "prompt": prompt,
            "stream": true,
        ]
        request.httpBody = try JSONSerialization.data(withJSONObject: body)

        let startTime = Date()
        var fullContent = ""

        let (bytes, response) = try await URLSession.shared.bytes(for: request)
        guard let httpResponse = response as? HTTPURLResponse else {
            throw LLMError.connectionFailed("Invalid response")
        }
        guard httpResponse.statusCode == 200 else {
            throw LLMError.connectionFailed("HTTP \(httpResponse.statusCode)")
        }

        for try await line in bytes.lines {
            guard let data = line.data(using: .utf8),
                  let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
                  let token = json["response"] as? String else {
                continue
            }
            fullContent += token
            stream(token)

            if let done = json["done"] as? Bool, done {
                break
            }
        }

        guard !fullContent.isEmpty else {
            throw LLMError.emptyResponse
        }

        return LLMGenerationResult(
            content: fullContent,
            backend: backendName,
            modelName: model,
            durationSeconds: Date().timeIntervalSince(startTime)
        )
    }
}
