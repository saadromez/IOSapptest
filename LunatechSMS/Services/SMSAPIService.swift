import Foundation

struct SMSAPIService {
    static let baseEndpoint = "https://e-sms.dialog.lk/api/v1/message-via-url/create/url-campaign"
    static let defaultMask = "VcareINVEST"

    private let session: URLSession

    init(session: URLSession = .shared) {
        self.session = session
    }

    static func parseRecipients(from rawInput: String) -> [String] {
        rawInput
            .split(separator: ",")
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
    }

    static func buildRequestURL(apiKey: String, recipient: String, senderMask: String, message: String) -> URL? {
        var components = URLComponents(string: baseEndpoint)
        components?.queryItems = [
            URLQueryItem(name: "esmsqk", value: apiKey.trimmingCharacters(in: .whitespacesAndNewlines)),
            URLQueryItem(name: "list", value: recipient.trimmingCharacters(in: .whitespacesAndNewlines)),
            URLQueryItem(name: "source_address", value: senderMask.trimmingCharacters(in: .whitespacesAndNewlines)),
            URLQueryItem(name: "message", value: message)
        ]
        return components?.url
    }

    func sendSingleSMS(apiKey: String, recipient: String, senderMask: String, message: String) async -> SMSDispatchItemResult {
        let trimmedKey = apiKey.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedKey.isEmpty else {
            return SMSDispatchItemResult(
                recipient: recipient,
                isSuccess: false,
                detail: "API Key is missing. Open Settings to enter your Dialog e-SMS key."
            )
        }

        guard let url = Self.buildRequestURL(
            apiKey: trimmedKey,
            recipient: recipient,
            senderMask: senderMask,
            message: message
        ) else {
            return SMSDispatchItemResult(
                recipient: recipient,
                isSuccess: false,
                detail: "Invalid request URL."
            )
        }

        var request = URLRequest(url: url)
        request.httpMethod = "GET"
        request.timeoutInterval = 25

        do {
            let (data, response) = try await session.data(for: request)
            let body = String(data: data, encoding: .utf8)?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            let statusCode = (response as? HTTPURLResponse)?.statusCode ?? 0

            if (200...299).contains(statusCode) {
                let lowered = body.lowercased()
                if lowered.contains("error") || lowered.contains("fail") || lowered.contains("invalid") {
                    return SMSDispatchItemResult(
                        recipient: recipient,
                        isSuccess: false,
                        detail: body.isEmpty ? "API returned error (HTTP \(statusCode))" : body
                    )
                }
                return SMSDispatchItemResult(
                    recipient: recipient,
                    isSuccess: true,
                    detail: body.isEmpty ? "Sent (HTTP \(statusCode))" : body
                )
            } else {
                return SMSDispatchItemResult(
                    recipient: recipient,
                    isSuccess: false,
                    detail: body.isEmpty ? "HTTP \(statusCode)" : "HTTP \(statusCode): \(body)"
                )
            }
        } catch {
            return SMSDispatchItemResult(
                recipient: recipient,
                isSuccess: false,
                detail: error.localizedDescription
            )
        }
    }

    func sendBulkSMS(
        apiKey: String,
        recipients: [String],
        senderMask: String,
        message: String,
        onProgress: ((SMSDispatchItemResult) -> Void)? = nil
    ) async -> [SMSDispatchItemResult] {
        var results: [SMSDispatchItemResult] = []
        results.reserveCapacity(recipients.count)

        for recipient in recipients {
            let result = await sendSingleSMS(
                apiKey: apiKey,
                recipient: recipient,
                senderMask: senderMask,
                message: message
            )
            results.append(result)
            onProgress?(result)
        }
        return results
    }
}
