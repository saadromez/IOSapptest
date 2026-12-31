import Foundation

struct CloudRemindersPayload: Codable {
    var updatedAt: String
    var reminders: [CloudReminderItem]
}

struct CloudReminderItem: Codable {
    var id: String
    var title: String
    var recipients: [String]
    var senderMask: String
    var message: String
    var scheduledDateISO: String
    var recurrence: String
    var isEnabled: Bool
    var lastSentDateISO: String?
    var sendCount: Int
}

struct GitHubSyncService {
    static let defaultRepo = "saadromez/IOSapptest"
    static let defaultBranch = "main"
    static let filePath = "scheduled_reminders.json"

    private let session: URLSession

    init(session: URLSession = .shared) {
        self.session = session
    }

    struct SyncResult {
        let isSuccess: Bool
        let message: String
    }

    private struct GitHubContentResponse: Decodable {
        let sha: String
        let content: String?
    }

    private struct GitHubUpdateRequest: Encodable {
        let message: String
        let content: String
        let branch: String
        let sha: String?
    }

    private static func isoFormatter() -> ISO8601DateFormatter {
        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        return formatter
    }

    private static func parseISO(_ value: String?) -> Date? {
        guard let value else { return nil }
        if let date = isoFormatter().date(from: value) {
            return date
        }
        let fallback = ISO8601DateFormatter()
        fallback.formatOptions = [.withInternetDateTime]
        return fallback.date(from: value)
    }

    func pushReminders(
        reminders: [SMSReminder],
        repo: String,
        branch: String = defaultBranch,
        token: String
    ) async -> SyncResult {
        let cleanRepo = repo.trimmingCharacters(in: .whitespacesAndNewlines)
        let cleanToken = token.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !cleanRepo.isEmpty, cleanRepo.contains("/") else {
            return SyncResult(isSuccess: false, message: "Invalid repository format. Use owner/repo.")
        }
        guard !cleanToken.isEmpty else {
            return SyncResult(isSuccess: false, message: "Missing GitHub token in Settings.")
        }

        let formatter = Self.isoFormatter()
        let payload = CloudRemindersPayload(
            updatedAt: formatter.string(from: Date()),
            reminders: reminders.map { reminder in
                CloudReminderItem(
                    id: reminder.id.uuidString,
                    title: reminder.title,
                    recipients: reminder.recipients,
                    senderMask: reminder.senderMask,
                    message: reminder.message,
                    scheduledDateISO: formatter.string(from: reminder.scheduledDate),
                    recurrence: reminder.recurrence.rawValue,
                    isEnabled: reminder.isEnabled,
                    lastSentDateISO: reminder.lastSentDate.map { formatter.string(from: $0) },
                    sendCount: reminder.sendCount
                )
            }
        )

        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        guard let jsonData = try? encoder.encode(payload) else {
            return SyncResult(isSuccess: false, message: "Could not encode reminders.")
        }

        let base64Content = jsonData.base64EncodedString()
        let urlString = "https://api.github.com/repos/\(cleanRepo)/contents/\(Self.filePath)"
        guard let url = URL(string: urlString) else {
            return SyncResult(isSuccess: false, message: "Invalid GitHub URL.")
        }

        // 1. Fetch current file SHA if it exists
        var currentSHA: String?
        if let getURL = URL(string: "\(urlString)?ref=\(branch)") {
            var getRequest = URLRequest(url: getURL)
            getRequest.httpMethod = "GET"
            getRequest.setValue("Bearer \(cleanToken)", forHTTPHeaderField: "Authorization")
            getRequest.setValue("application/vnd.github+json", forHTTPHeaderField: "Accept")
            getRequest.setValue("LunatechSMS-iOS", forHTTPHeaderField: "User-Agent")
            getRequest.timeoutInterval = 20

            if let (data, response) = try? await session.data(for: getRequest),
               let http = response as? HTTPURLResponse {
                if http.statusCode == 200,
                   let contentResp = try? JSONDecoder().decode(GitHubContentResponse.self, from: data) {
                    currentSHA = contentResp.sha
                } else if http.statusCode == 401 || http.statusCode == 403 {
                    return SyncResult(isSuccess: false, message: "GitHub auth failed (HTTP \(http.statusCode)). Check token permissions.")
                }
            }
        }

        // 2. Upload updated scheduled_reminders.json
        var putRequest = URLRequest(url: url)
        putRequest.httpMethod = "PUT"
        putRequest.setValue("Bearer \(cleanToken)", forHTTPHeaderField: "Authorization")
        putRequest.setValue("application/vnd.github+json", forHTTPHeaderField: "Accept")
        putRequest.setValue("application/json", forHTTPHeaderField: "Content-Type")
        putRequest.setValue("LunatechSMS-iOS", forHTTPHeaderField: "User-Agent")
        putRequest.timeoutInterval = 25

        let body = GitHubUpdateRequest(
            message: "Sync scheduled SMS reminders from iOS app",
            content: base64Content,
            branch: branch,
            sha: currentSHA
        )
        putRequest.httpBody = try? JSONEncoder().encode(body)

        do {
            let (data, response) = try await session.data(for: putRequest)
            let statusCode = (response as? HTTPURLResponse)?.statusCode ?? 0
            if (200...201).contains(statusCode) {
                return SyncResult(isSuccess: true, message: "Synced \(reminders.count) reminder\(reminders.count == 1 ? "" : "s") to Cloud Auto-Send.")
            } else {
                let errText = String(data: data, encoding: .utf8) ?? ""
                let short = errText.count > 120 ? String(errText.prefix(120)) : errText
                return SyncResult(isSuccess: false, message: "Sync failed (HTTP \(statusCode)): \(short)")
            }
        } catch {
            return SyncResult(isSuccess: false, message: "Sync failed: \(error.localizedDescription)")
        }
    }

    func fetchRemoteReminders(
        repo: String,
        branch: String = defaultBranch,
        token: String
    ) async -> [CloudReminderItem]? {
        let cleanRepo = repo.trimmingCharacters(in: .whitespacesAndNewlines)
        let cleanToken = token.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !cleanRepo.isEmpty, !cleanToken.isEmpty else { return nil }

        guard let url = URL(string: "https://api.github.com/repos/\(cleanRepo)/contents/\(Self.filePath)?ref=\(branch)") else {
            return nil
        }

        var request = URLRequest(url: url)
        request.httpMethod = "GET"
        request.setValue("Bearer \(cleanToken)", forHTTPHeaderField: "Authorization")
        request.setValue("application/vnd.github+json", forHTTPHeaderField: "Accept")
        request.setValue("LunatechSMS-iOS", forHTTPHeaderField: "User-Agent")
        request.timeoutInterval = 20

        guard let (data, response) = try? await session.data(for: request),
              let http = response as? HTTPURLResponse,
              http.statusCode == 200,
              let resp = try? JSONDecoder().decode(GitHubContentResponse.self, from: data),
              let b64 = resp.content else {
            return nil
        }

        let cleaned = b64.replacingOccurrences(of: "\n", with: "")
        guard let decodedData = Data(base64Encoded: cleaned),
              let payload = try? JSONDecoder().decode(CloudRemindersPayload.self, from: decodedData) else {
            return nil
        }
        return payload.reminders
    }

    static func mergeRemote(_ remote: [CloudReminderItem], into local: [SMSReminder]) -> [SMSReminder] {
        var result = local
        for item in remote {
            guard let id = UUID(uuidString: item.id),
                  let idx = result.firstIndex(where: { $0.id == id }) else { continue }
            if item.sendCount > result[idx].sendCount {
                result[idx].sendCount = item.sendCount
                if let sentDate = parseISO(item.lastSentDateISO) {
                    result[idx].lastSentDate = sentDate
                }
                if let nextDate = parseISO(item.scheduledDateISO) {
                    result[idx].scheduledDate = nextDate
                }
                result[idx].isEnabled = item.isEnabled
            }
        }
        return result
    }
}
