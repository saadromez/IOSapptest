import Foundation

enum RecurrenceRule: String, Codable, CaseIterable, Identifiable {
    case once
    case daily
    case weekly
    case monthly
    case yearly

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .once: return "Once"
        case .daily: return "Every Day"
        case .weekly: return "Every Week"
        case .monthly: return "Every Month"
        case .yearly: return "Every Year"
        }
    }

    var shortLabel: String {
        switch self {
        case .once: return "Once"
        case .daily: return "Daily"
        case .weekly: return "Weekly"
        case .monthly: return "Monthly"
        case .yearly: return "Yearly"
        }
    }

    var systemImage: String {
        switch self {
        case .once: return "calendar.badge.clock"
        case .daily: return "sun.max"
        case .weekly: return "calendar.day.timeline.left"
        case .monthly: return "calendar"
        case .yearly: return "repeat.circle"
        }
    }

    func nextOccurrence(after date: Date, calendar: Calendar = .current) -> Date? {
        switch self {
        case .once:
            return nil
        case .daily:
            return calendar.date(byAdding: .day, value: 1, to: date)
        case .weekly:
            return calendar.date(byAdding: .weekOfYear, value: 1, to: date)
        case .monthly:
            return calendar.date(byAdding: .month, value: 1, to: date)
        case .yearly:
            return calendar.date(byAdding: .year, value: 1, to: date)
        }
    }
}

struct SMSReminder: Identifiable, Codable, Equatable {
    var id: UUID = UUID()
    var title: String
    var recipientsRaw: String
    var senderMask: String
    var message: String
    var scheduledDate: Date
    var recurrence: RecurrenceRule
    var isEnabled: Bool = true
    var lastSentDate: Date?
    var sendCount: Int = 0
    var createdAt: Date = Date()

    var recipients: [String] {
        recipientsRaw
            .split(separator: ",")
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
    }

    var isDue: Bool {
        isEnabled && scheduledDate <= Date()
    }
}

struct SMSLogEntry: Identifiable, Codable, Equatable {
    var id: UUID = UUID()
    var timestamp: Date = Date()
    var reminderTitle: String?
    var recipient: String
    var senderMask: String
    var messagePreview: String
    var isSuccess: Bool
    var detail: String
}

struct SMSDispatchItemResult: Identifiable {
    let id = UUID()
    let recipient: String
    let isSuccess: Bool
    let detail: String
}
