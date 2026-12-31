import Foundation
import Combine

@MainActor
final class ReminderStore: ObservableObject {
    @Published var reminders: [SMSReminder] = []
    @Published var contacts: [SavedContact] = []
    @Published var logs: [SMSLogEntry] = []
    @Published var senderMask: String = SMSAPIService.defaultMask
    @Published var apiKey: String = ""
    @Published var autoSendDueOnOpen: Bool = true
    @Published var isProcessingDue: Bool = false
    @Published var lastDispatchBanner: String?

    // Cloud Auto-Send (GitHub Actions Cron) settings
    @Published var githubRepo: String = GitHubSyncService.defaultRepo
    @Published var githubToken: String = ""
    @Published var cloudSyncEnabled: Bool = true
    @Published var isSyncingCloud: Bool = false
    @Published var cloudSyncStatus: String = "Not configured"
    @Published var lastCloudSyncDate: Date?

    private let apiService = SMSAPIService()
    private let syncService = GitHubSyncService()

    private let remindersKey = "lunatech_sms_reminders_v1"
    private let contactsKey = "lunatech_sms_contacts_v1"
    private let logsKey = "lunatech_sms_logs_v1"
    private let senderMaskKey = "lunatech_sms_sender_mask_v1"
    private let autoSendKey = "lunatech_sms_autosend_v1"
    private let githubRepoKey = "lunatech_sms_github_repo_v1"
    private let cloudSyncEnabledKey = "lunatech_sms_cloud_sync_enabled_v1"
    private let lastCloudSyncKey = "lunatech_sms_last_cloud_sync_v1"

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

    var hasGitHubToken: Bool {
        !githubToken.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    var isCloudSyncReady: Bool {
        cloudSyncEnabled && hasGitHubToken && githubRepo.contains("/")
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

    func updateCloudSettings(repo: String, token: String, enabled: Bool) {
        let cleanRepo = repo.trimmingCharacters(in: .whitespacesAndNewlines)
        let cleanToken = token.trimmingCharacters(in: .whitespacesAndNewlines)
        githubRepo = cleanRepo.isEmpty ? GitHubSyncService.defaultRepo : cleanRepo
        githubToken = cleanToken
        cloudSyncEnabled = enabled

        UserDefaults.standard.set(githubRepo, forKey: githubRepoKey)
        UserDefaults.standard.set(cloudSyncEnabled, forKey: cloudSyncEnabledKey)
        KeychainStore.saveGitHubToken(cleanToken)

        if !cloudSyncEnabled {
            cloudSyncStatus = "Disabled"
        } else if !hasGitHubToken {
            cloudSyncStatus = "Needs GitHub token"
        } else {
            cloudSyncStatus = "Ready to sync"
        }
    }

    // MARK: - Contacts

    func addContact(_ contact: SavedContact) {
        let cleanPhone = contact.normalizedPhone
        guard !cleanPhone.isEmpty else { return }

        if let existingIdx = contacts.firstIndex(where: { $0.normalizedPhone == cleanPhone }) {
            contacts[existingIdx].name = contact.name.trimmingCharacters(in: .whitespacesAndNewlines)
            contacts[existingIdx].note = contact.note.trimmingCharacters(in: .whitespacesAndNewlines)
        } else {
            var item = contact
            item.phoneNumber = cleanPhone
            item.name = contact.name.trimmingCharacters(in: .whitespacesAndNewlines)
            item.note = contact.note.trimmingCharacters(in: .whitespacesAndNewlines)
            contacts.append(item)
        }
        sortContacts()
        saveContacts()
    }

    func updateContact(_ contact: SavedContact) {
        guard let idx = contacts.firstIndex(where: { $0.id == contact.id }) else { return }
        var updated = contact
        updated.phoneNumber = contact.normalizedPhone
        updated.name = contact.name.trimmingCharacters(in: .whitespacesAndNewlines)
        updated.note = contact.note.trimmingCharacters(in: .whitespacesAndNewlines)
        contacts[idx] = updated
        sortContacts()
        saveContacts()
    }

    func deleteContact(id: UUID) {
        contacts.removeAll { $0.id == id }
        saveContacts()
    }

    func deleteContacts(at offsets: IndexSet) {
        contacts.remove(atOffsets: offsets)
        saveContacts()
    }

    func contactName(for phone: String) -> String? {
        let normalized = phone
            .replacingOccurrences(of: " ", with: "")
            .replacingOccurrences(of: "-", with: "")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        return contacts.first(where: { $0.normalizedPhone == normalized })?.name
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .nilIfEmpty
    }

    // MARK: - Reminders

    func addReminder(_ reminder: SMSReminder) {
        reminders.insert(reminder, at: 0)
        sortReminders()
        saveReminders()
        NotificationService.shared.scheduleNotification(for: reminder)
        autoSyncIfReady()
    }

    func updateReminder(_ reminder: SMSReminder) {
        guard let idx = reminders.firstIndex(where: { $0.id == reminder.id }) else { return }
        reminders[idx] = reminder
        sortReminders()
        saveReminders()
        NotificationService.shared.scheduleNotification(for: reminder)
        autoSyncIfReady()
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
        autoSyncIfReady()
    }

    func deleteReminders(at offsets: IndexSet) {
        for index in offsets {
            let reminder = reminders[index]
            NotificationService.shared.cancelNotification(for: reminder.id)
        }
        reminders.remove(atOffsets: offsets)
        saveReminders()
        autoSyncIfReady()
    }

    func deleteReminder(id: UUID) {
        NotificationService.shared.cancelNotification(for: id)
        reminders.removeAll { $0.id == id }
        saveReminders()
        autoSyncIfReady()
    }

    func clearLogs() {
        logs.removeAll()
        saveLogs()
    }

    // MARK: - Cloud Sync (GitHub Actions Cron)

    func syncRemindersToCloud() async {
        guard isCloudSyncReady else {
            cloudSyncStatus = hasGitHubToken ? "Disabled" : "Needs GitHub token"
            return
        }
        guard !isSyncingCloud else { return }

        isSyncingCloud = true
        cloudSyncStatus = "Syncing..."
        defer { isSyncingCloud = false }

        let result = await syncService.pushReminders(
            reminders: reminders,
            repo: githubRepo,
            token: githubToken
        )

        cloudSyncStatus = result.message
        if result.isSuccess {
            lastCloudSyncDate = Date()
            UserDefaults.standard.set(lastCloudSyncDate, forKey: lastCloudSyncKey)
        }
    }

    func refreshFromCloud() async {
        guard isCloudSyncReady else { return }
        guard let remote = await syncService.fetchRemoteReminders(
            repo: githubRepo,
            token: githubToken
        ) else { return }

        let merged = GitHubSyncService.mergeRemote(remote, into: reminders)
        if merged != reminders {
            reminders = merged
            sortReminders()
            saveReminders()
            NotificationService.shared.resyncAll(reminders: reminders)
        }
    }

    private func autoSyncIfReady() {
        guard isCloudSyncReady else { return }
        Task {
            await syncRemindersToCloud()
        }
    }

    // MARK: - Sending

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
            autoSyncIfReady()
        }

        lastDispatchBanner = "\(reminder.title): sent \(successCount)/\(results.count)"
    }

    @discardableResult
    func processDueReminders() async -> Int {
        // Pull latest send status from Cloud Auto-Send first to avoid duplicate sends
        if isCloudSyncReady {
            await refreshFromCloud()
        }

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

    private func sortContacts() {
        contacts.sort {
            $0.displayLabel.localizedCaseInsensitiveCompare($1.displayLabel) == .orderedAscending
        }
    }

    private func load() {
        apiKey = KeychainStore.loadAPIKey()
        githubToken = KeychainStore.loadGitHubToken()

        if let savedRepo = UserDefaults.standard.string(forKey: githubRepoKey), !savedRepo.isEmpty {
            githubRepo = savedRepo
        }
        if UserDefaults.standard.object(forKey: cloudSyncEnabledKey) != nil {
            cloudSyncEnabled = UserDefaults.standard.bool(forKey: cloudSyncEnabledKey)
        }
        lastCloudSyncDate = UserDefaults.standard.object(forKey: lastCloudSyncKey) as? Date

        if !cloudSyncEnabled {
            cloudSyncStatus = "Disabled"
        } else if hasGitHubToken {
            cloudSyncStatus = lastCloudSyncDate != nil ? "Cloud Auto-Send active" : "Ready to sync"
        } else {
            cloudSyncStatus = "Not configured"
        }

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

        if let data = UserDefaults.standard.data(forKey: contactsKey),
           let decoded = try? JSONDecoder().decode([SavedContact].self, from: data) {
            contacts = decoded
            sortContacts()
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

    private func saveContacts() {
        if let data = try? JSONEncoder().encode(contacts) {
            UserDefaults.standard.set(data, forKey: contactsKey)
        }
    }

    private func saveLogs() {
        if let data = try? JSONEncoder().encode(logs) {
            UserDefaults.standard.set(data, forKey: logsKey)
        }
    }
}

private extension String {
    var nilIfEmpty: String? {
        isEmpty ? nil : self
    }
}
