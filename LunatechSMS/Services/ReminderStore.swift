import Foundation
import Combine

@MainActor
final class ReminderStore: ObservableObject {
    @Published var reminders: [SMSReminder] = []
    @Published var logs: [SMSLogEntry] = []
    @Published var senderMask: String = SMSAPIService.defaultMask
    @Published var apiKey: String = ""
    @Published var autoSendDueOnOpen: Bool = true
    @Published var isProcessingDue: Bool = false
    @Published var lastDispatchBanner: String?

    private let apiService = SMSAPIService()
    private let remindersKey = "lunatech_sms_reminders_v1"
    private let logsKey = "lunatech_sms_logs_v1"
    private let senderMaskKey = "lunatech_sms_sender_mask_v1"
    private let autoSendKey = "lunatech_sms_autosend_v1"

    init() {
        load()
        NotificationService.shared.onSendAction = { [weak self] reminderID in
            guard let self else { return }
            Task {
                await self.sendReminderNow(id: reminderID)
            }
        }
    }

    var hasAPIKey: Bool {
        !apiKey.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    var dueCount: Int {
        reminders.filter(\.isDue).count
    }

    func updateAPIKey(_ newKey: String) {
        let trimmed = newKey.trimmingCharacters(in: .whitespacesAndNewlines)
        apiKey = trimmed
        KeychainStore.saveAPIKey(trimmed)
    }

    func updateSenderMask(_ newMask: String) {
        let trimmed = newMask.trimmingCharacters(in: .whitespacesAndNewlines)
        senderMask = trimmed.isEmpty ? SMSAPIService.defaultMask : trimmed
        UserDefaults.standard.set(senderMask, forKey: senderMaskKey)
    }

    func setAutoSendDueOnOpen(_ enabled: Bool) {
        autoSendDueOnOpen = enabled
        UserDefaults.standard.set(enabled, forKey: autoSendKey)
    }

    func addReminder(_ reminder: SMSReminder) {
        reminders.insert(reminder, at: 0)
        sortReminders()
        saveReminders()
        NotificationService.shared.scheduleNotification(for: reminder)
    }

    func updateReminder(_ reminder: SMSReminder) {
        guard let idx = reminders.firstIndex(where: { $0.id == reminder.id }) else { return }
        reminders[idx] = reminder
        sortReminders()
        saveReminders()
        NotificationService.shared.scheduleNotification(for: reminder)
    }

    func toggleReminder(id: UUID) {
        guard let idx = reminders.firstIndex(where: { $0.id == id }) else { return }
        reminders[idx].isEnabled.toggle()
        let updated = reminders[idx]
        saveReminders()
        if updated.isEnabled {
            NotificationService.shared.scheduleNotification(for: updated)
        } else {
            NotificationService.shared.cancelNotification(for: updated.id)
        }
    }

    func deleteReminders(at offsets: IndexSet) {
        for index in offsets {
            let reminder = reminders[index]
            NotificationService.shared.cancelNotification(for: reminder.id)
        }
        reminders.remove(atOffsets: offsets)
        saveReminders()
    }

    func deleteReminder(id: UUID) {
        NotificationService.shared.cancelNotification(for: id)
        reminders.removeAll { $0.id == id }
        saveReminders()
    }

    func clearLogs() {
        logs.removeAll()
        saveLogs()
    }

    func sendQuickBulkSMS(
        recipientsRaw: String,
        senderMask overrideMask: String,
        message: String,
        onProgress: ((SMSDispatchItemResult) -> Void)? = nil
    ) async -> [SMSDispatchItemResult] {
        let recipients = SMSAPIService.parseRecipients(from: recipientsRaw)
        let mask = overrideMask.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            ? senderMask
            : overrideMask.trimmingCharacters(in: .whitespacesAndNewlines)

        let results = await apiService.sendBulkSMS(
            apiKey: apiKey,
            recipients: recipients,
            senderMask: mask,
            message: message,
            onProgress: onProgress
        )

        for result in results {
            appendLog(
                reminderTitle: "Quick Send",
                recipient: result.recipient,
                senderMask: mask,
                message: message,
                isSuccess: result.isSuccess,
                detail: result.detail
            )
        }
        return results
    }

    func sendReminderNow(id: UUID) async {
        guard let idx = reminders.firstIndex(where: { $0.id == id }) else { return }
        let reminder = reminders[idx]
        guard !reminder.recipients.isEmpty else { return }

        let results = await apiService.sendBulkSMS(
            apiKey: apiKey,
            recipients: reminder.recipients,
            senderMask: reminder.senderMask,
            message: reminder.message
        )

        var successCount = 0
        for result in results {
            if result.isSuccess { successCount += 1 }
            appendLog(
                reminderTitle: reminder.title,
                recipient: result.recipient,
                senderMask: reminder.senderMask,
                message: reminder.message,
                isSuccess: result.isSuccess,
                detail: result.detail
            )
        }

        if let currentIndex = reminders.firstIndex(where: { $0.id == id }) {
            var updated = reminders[currentIndex]
            if successCount > 0 {
                updated.lastSentDate = Date()
                updated.sendCount += successCount
                if let next = updated.recurrence.nextOccurrence(after: max(updated.scheduledDate, Date())) {
                    updated.scheduledDate = next
                    updated.isEnabled = true
                } else {
                    updated.isEnabled = false
                }
            }
            reminders[currentIndex] = updated
            sortReminders()
            saveReminders()
            NotificationService.shared.scheduleNotification(for: updated)
        }

        lastDispatchBanner = "\(reminder.title): sent \(successCount)/\(results.count)"
    }

    @discardableResult
    func processDueReminders() async -> Int {
        guard autoSendDueOnOpen, hasAPIKey, !isProcessingDue else { return 0 }
        let dueIDs = reminders.filter(\.isDue).map(\.id)
        guard !dueIDs.isEmpty else { return 0 }

        isProcessingDue = true
        defer { isProcessingDue = false }

        for id in dueIDs {
            await sendReminderNow(id: id)
        }
        return dueIDs.count
    }

    private func appendLog(
        reminderTitle: String?,
        recipient: String,
        senderMask: String,
        message: String,
        isSuccess: Bool,
        detail: String
    ) {
        let preview = message.count > 80 ? String(message.prefix(80)) + "…" : message
        let entry = SMSLogEntry(
            reminderTitle: reminderTitle,
            recipient: recipient,
            senderMask: senderMask,
            messagePreview: preview,
            isSuccess: isSuccess,
            detail: detail
        )
        logs.insert(entry, at: 0)
        if logs.count > 250 {
            logs = Array(logs.prefix(250))
        }
        saveLogs()
    }

    private func sortReminders() {
        reminders.sort { lhs, rhs in
            if lhs.isEnabled != rhs.isEnabled { return lhs.isEnabled && !rhs.isEnabled }
            return lhs.scheduledDate < rhs.scheduledDate
        }
    }

    private func load() {
        apiKey = KeychainStore.loadAPIKey()

        if let savedMask = UserDefaults.standard.string(forKey: senderMaskKey), !savedMask.isEmpty {
            senderMask = savedMask
        }

        if UserDefaults.standard.object(forKey: autoSendKey) != nil {
            autoSendDueOnOpen = UserDefaults.standard.bool(forKey: autoSendKey)
        }

        if let data = UserDefaults.standard.data(forKey: remindersKey),
           let decoded = try? JSONDecoder().decode([SMSReminder].self, from: data) {
            reminders = decoded
            sortReminders()
        }

        if let data = UserDefaults.standard.data(forKey: logsKey),
           let decoded = try? JSONDecoder().decode([SMSLogEntry].self, from: data) {
            logs = decoded
        }
    }

    private func saveReminders() {
        if let data = try? JSONEncoder().encode(reminders) {
            UserDefaults.standard.set(data, forKey: remindersKey)
        }
    }

    private func saveLogs() {
        if let data = try? JSONEncoder().encode(logs) {
            UserDefaults.standard.set(data, forKey: logsKey)
        }
    }
}
