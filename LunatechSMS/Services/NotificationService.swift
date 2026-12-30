import Foundation
import UserNotifications

final class NotificationService: NSObject, UNUserNotificationCenterDelegate {
    static let shared = NotificationService()
    static let categoryIdentifier = "SMS_REMINDER_CATEGORY"
    static let sendNowActionIdentifier = "SEND_SMS_NOW_ACTION"
    static let reminderIDUserInfoKey = "reminder_id"

    var onSendAction: ((UUID) -> Void)?

    private override init() {
        super.init()
    }

    func configure() {
        let center = UNUserNotificationCenter.current()
        center.delegate = self

        let sendAction = UNNotificationAction(
            identifier: Self.sendNowActionIdentifier,
            title: "Send SMS Now",
            options: [.foreground]
        )

        let category = UNNotificationCategory(
            identifier: Self.categoryIdentifier,
            actions: [sendAction],
            intentIdentifiers: [],
            options: [.customDismissAction]
        )

        center.setNotificationCategories([category])
    }

    func requestAuthorization() async -> Bool {
        do {
            return try await UNUserNotificationCenter.current()
                .requestAuthorization(options: [.alert, .sound, .badge])
        } catch {
            return false
        }
    }

    func authorizationStatus() async -> UNAuthorizationStatus {
        let settings = await UNUserNotificationCenter.current().notificationSettings()
        return settings.authorizationStatus
    }

    func scheduleNotification(for reminder: SMSReminder) {
        let center = UNUserNotificationCenter.current()
        cancelNotification(for: reminder.id)

        guard reminder.isEnabled else { return }

        let content = UNMutableNotificationContent()
        content.title = reminder.title.isEmpty ? "Scheduled SMS Due" : reminder.title
        let count = reminder.recipients.count
        let recipientSummary = count == 1 ? (reminder.recipients.first ?? "") : "\(count) recipients"
        content.body = "Tap to send to \(recipientSummary): \(reminder.message)"
        content.sound = .default
        content.categoryIdentifier = Self.categoryIdentifier
        content.userInfo = [Self.reminderIDUserInfoKey: reminder.id.uuidString]

        let calendar = Calendar.current
        let components: DateComponents
        let repeats: Bool

        switch reminder.recurrence {
        case .once:
            guard reminder.scheduledDate > Date() else { return }
            components = calendar.dateComponents([.year, .month, .day, .hour, .minute, .second], from: reminder.scheduledDate)
            repeats = false
        case .daily:
            components = calendar.dateComponents([.hour, .minute], from: reminder.scheduledDate)
            repeats = true
        case .weekly:
            components = calendar.dateComponents([.weekday, .hour, .minute], from: reminder.scheduledDate)
            repeats = true
        case .monthly:
            components = calendar.dateComponents([.day, .hour, .minute], from: reminder.scheduledDate)
            repeats = true
        case .yearly:
            components = calendar.dateComponents([.month, .day, .hour, .minute], from: reminder.scheduledDate)
            repeats = true
        }

        let trigger = UNCalendarNotificationTrigger(dateMatching: components, repeats: repeats)
        let request = UNNotificationRequest(
            identifier: reminder.id.uuidString,
            content: content,
            trigger: trigger
        )
        center.add(request)
    }

    func cancelNotification(for reminderID: UUID) {
        UNUserNotificationCenter.current()
            .removePendingNotificationRequests(withIdentifiers: [reminderID.uuidString])
    }

    func resyncAll(reminders: [SMSReminder]) {
        for reminder in reminders {
            if reminder.isEnabled {
                scheduleNotification(for: reminder)
            } else {
                cancelNotification(for: reminder.id)
            }
        }
    }

    // Show notification banner even when app is open in foreground
    func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        willPresent notification: UNNotification
    ) async -> UNNotificationPresentationOptions {
        [.banner, .sound, .list]
    }

    // Trigger send when user taps notification or "Send SMS Now" action
    func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        didReceive response: UNNotificationResponse
    ) async {
        guard let idString = response.notification.request.content.userInfo[Self.reminderIDUserInfoKey] as? String,
              let id = UUID(uuidString: idString) else {
            return
        }

        if response.actionIdentifier == Self.sendNowActionIdentifier ||
            response.actionIdentifier == UNNotificationDefaultActionIdentifier {
            await MainActor.run {
                onSendAction?(id)
            }
        }
    }
}
