import Foundation

struct SavedContact: Identifiable, Codable, Equatable, Hashable {
    var id: UUID = UUID()
    var name: String
    var phoneNumber: String
    var note: String = ""
    var createdAt: Date = Date()

    var normalizedPhone: String {
        phoneNumber
            .replacingOccurrences(of: " ", with: "")
            .replacingOccurrences(of: "-", with: "")
            .trimmingCharacters(in: .whitespacesAndNewlines)
    }

    var displayLabel: String {
        let trimmedName = name.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmedName.isEmpty ? normalizedPhone : trimmedName
    }
}
