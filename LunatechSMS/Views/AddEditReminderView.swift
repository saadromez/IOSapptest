import SwiftUI

struct AddEditReminderView: View {
    @Environment(\.dismiss) private var dismiss

    var existingReminder: SMSReminder?
    var onSave: (SMSReminder) -> Void

    @State private var title: String
    @State private var senderMask: String
    @State private var recipientsRaw: String
    @State private var message: String
    @State private var scheduledDate: Date
    @State private var recurrence: RecurrenceRule
    @State private var isEnabled: Bool
    @State private var showError = false
    @State private var errorMessage = ""
    @State private var showContactPicker = false

    init(
        existingReminder: SMSReminder? = nil,
        initialRecipients: String = "",
        initialMessage: String = "Hello, this is a reminder from Lunatech System.",
        initialSenderMask: String = SMSAPIService.defaultMask,
        onSave: @escaping (SMSReminder) -> Void
    ) {
        self.existingReminder = existingReminder
        self.onSave = onSave

        if let reminder = existingReminder {
            _title = State(initialValue: reminder.title)
            _senderMask = State(initialValue: reminder.senderMask)
            _recipientsRaw = State(initialValue: reminder.recipientsRaw)
            _message = State(initialValue: reminder.message)
            _scheduledDate = State(initialValue: reminder.scheduledDate)
            _recurrence = State(initialValue: reminder.recurrence)
            _isEnabled = State(initialValue: reminder.isEnabled)
        } else {
            _title = State(initialValue: "")
            _senderMask = State(initialValue: initialSenderMask)
            _recipientsRaw = State(initialValue: initialRecipients)
            _message = State(initialValue: initialMessage)
            _scheduledDate = State(initialValue: Date().addingTimeInterval(3600))
            _recurrence = State(initialValue: .monthly)
            _isEnabled = State(initialValue: true)
        }
    }

    private var recipientCount: Int {
        SMSAPIService.parseRecipients(from: recipientsRaw).count
    }

    var body: some View {
        NavigationStack {
            Form {
                Section("Reminder Details") {
                    TextField("Label (e.g. Monthly Payment Reminder)", text: $title)
                    TextField("Sender Mask", text: $senderMask)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                    Toggle("Enabled", isOn: $isEnabled)
                }

                Section {
                    TextEditor(text: $recipientsRaw)
                        .frame(minHeight: 72)
                        .keyboardType(.numbersAndPunctuation)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                } header: {
                    HStack {
                        Text("Recipient Numbers")
                        Spacer()
                        Button {
                            showContactPicker = true
                        } label: {
                            Label("Contacts", systemImage: "person.2.fill")
                                .font(.caption.weight(.semibold))
                                .textCase(nil)
                        }
                        if recipientCount > 0 {
                            Text("• \(recipientCount)")
                                .font(.caption)
                                .foregroundColor(.lunatechBlue)
                        }
                    }
                } footer: {
                    Text("Separate multiple phone numbers with commas (e.g. 71XXXXXXX, 77XXXXXXX).")
                }

                Section {
                    TextEditor(text: $message)
                        .frame(minHeight: 96)
                } header: {
                    HStack {
                        Text("Message Content")
                        Spacer()
                        Text("\(message.count) chars")
                            .font(.caption)
                    }
                }

                Section("Schedule") {
                    DatePicker(
                        "Date & Time",
                        selection: $scheduledDate,
                        displayedComponents: [.date, .hourAndMinute]
                    )

                    Picker("Repeat", selection: $recurrence) {
                        ForEach(RecurrenceRule.allCases) { rule in
                            Label(rule.displayName, systemImage: rule.systemImage)
                                .tag(rule)
                        }
                    }
                }

                Section {
                    HStack(alignment: .top, spacing: 10) {
                        Image(systemName: "icloud.and.arrow.up.fill")
                            .foregroundColor(.lunatechBlue)
                        Text("For automatic hands-free sending even when your iPhone is locked or turned off, enable Cloud Auto-Send in Settings. Reminders automatically sync to GitHub Actions, which runs every 5 minutes and sends due SMS via Dialog e-SMS.")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }
            }
            .navigationTitle(existingReminder == nil ? "New SMS Reminder" : "Edit Reminder")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") { save() }
                        .fontWeight(.semibold)
                }
            }
            .alert("Missing Information", isPresented: $showError) {
                Button("OK", role: .cancel) {}
            } message: {
                Text(errorMessage)
            }
            .sheet(isPresented: $showContactPicker) {
                ContactPickerSheet { selected in
                    let existing = SMSAPIService.parseRecipients(from: recipientsRaw)
                    var merged = existing
                    for contact in selected where !merged.contains(contact.normalizedPhone) {
                        merged.append(contact.normalizedPhone)
                    }
                    recipientsRaw = merged.joined(separator: ", ")
                }
            }
        }
    }

    private func save() {
        let parsed = SMSAPIService.parseRecipients(from: recipientsRaw)
        guard !parsed.isEmpty else {
            errorMessage = "Please enter at least one phone number."
            showError = true
            return
        }
        guard !message.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            errorMessage = "Please enter a message to send."
            showError = true
            return
        }

        let cleanTitle = title.trimmingCharacters(in: .whitespacesAndNewlines)
        let cleanMask = senderMask.trimmingCharacters(in: .whitespacesAndNewlines)

        let reminder = SMSReminder(
            id: existingReminder?.id ?? UUID(),
            title: cleanTitle.isEmpty ? "SMS to \(parsed.first ?? "Recipient")" : cleanTitle,
            recipientsRaw: parsed.joined(separator: ", "),
            senderMask: cleanMask.isEmpty ? SMSAPIService.defaultMask : cleanMask,
            message: message,
            scheduledDate: scheduledDate,
            recurrence: recurrence,
            isEnabled: isEnabled,
            lastSentDate: existingReminder?.lastSentDate,
            sendCount: existingReminder?.sendCount ?? 0,
            createdAt: existingReminder?.createdAt ?? Date()
        )

        onSave(reminder)
        dismiss()
    }
}
