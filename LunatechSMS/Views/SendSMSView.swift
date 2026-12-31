import SwiftUI

struct SendSMSView: View {
    @EnvironmentObject private var store: ReminderStore
    var onScheduled: (() -> Void)?

    @State private var recipientsInput = ""
    @State private var messageInput = "Hello, this is a test from Lunatech System."
    @State private var isSending = false
    @State private var statusHeader = ""
    @State private var statusCompleted = false
    @State private var statusItems: [SMSDispatchItemResult] = []
    @State private var showValidationAlert = false
    @State private var validationMessage = ""
    @State private var showScheduleSheet = false
    @State private var showContactPicker = false
    @State private var showSaveContactSheet = false

    private var parsedCount: Int {
        SMSAPIService.parseRecipients(from: recipientsInput).count
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 16) {
                    if !store.hasAPIKey {
                        missingAPIKeyBanner
                    }

                    // Card matching SMS sender.html design & content
                    VStack(alignment: .leading, spacing: 16) {
                        VStack(alignment: .leading, spacing: 6) {
                            Text("Lunatech Bulk SMS")
                                .font(.title2.weight(.bold))
                                .foregroundColor(.lunatechBlue)
                            Divider()
                        }

                        // Sender Mask
                        VStack(alignment: .leading, spacing: 6) {
                            Text("Sender Mask:")
                                .font(.subheadline.weight(.semibold))
                                .foregroundStyle(.secondary)
                            HStack {
                                Text(store.senderMask)
                                    .font(.body)
                                    .foregroundStyle(.primary)
                                Spacer()
                                Image(systemName: "lock.fill")
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }
                            .padding(12)
                            .background(Color(.tertiarySystemFill))
                            .clipShape(RoundedRectangle(cornerRadius: 8))
                        }

                        // Recipient Numbers
                        VStack(alignment: .leading, spacing: 6) {
                            HStack {
                                Text("Recipient Numbers:")
                                    .font(.subheadline.weight(.semibold))
                                    .foregroundStyle(.secondary)
                                Spacer()
                                if parsedCount > 0 {
                                    Text("\(parsedCount) number\(parsedCount == 1 ? "" : "s")")
                                        .font(.caption.weight(.medium))
                                        .foregroundColor(.lunatechBlue)
                                }
                            }
                            TextEditor(text: $recipientsInput)
                                .frame(minHeight: 84, maxHeight: 140)
                                .padding(6)
                                .scrollContentBackground(.hidden)
                                .background(Color(.systemBackground))
                                .overlay(
                                    RoundedRectangle(cornerRadius: 8)
                                        .stroke(Color(.separator), lineWidth: 1)
                                )
                                .keyboardType(.numbersAndPunctuation)
                                .textInputAutocapitalization(.never)
                                .autocorrectionDisabled()
                            Text("Separate multiple numbers with commas (e.g. 71XXXXXXX, 77XXXXXXX).")
                                .font(.caption)
                                .foregroundStyle(.secondary)

                            HStack(spacing: 10) {
                                Button {
                                    showContactPicker = true
                                } label: {
                                    Label("Pick Contacts", systemImage: "person.2.fill")
                                        .font(.caption.weight(.semibold))
                                        .padding(.horizontal, 10)
                                        .padding(.vertical, 6)
                                        .background(Color.lunatechBlue.opacity(0.12))
                                        .foregroundColor(.lunatechBlue)
                                        .clipShape(Capsule())
                                }

                                if parsedCount == 1 {
                                    Button {
                                        showSaveContactSheet = true
                                    } label: {
                                        Label("Save Contact", systemImage: "person.badge.plus")
                                            .font(.caption.weight(.semibold))
                                            .padding(.horizontal, 10)
                                            .padding(.vertical, 6)
                                            .background(Color.green.opacity(0.14))
                                            .foregroundColor(.lunatechSuccess)
                                            .clipShape(Capsule())
                                    }
                                }
                                Spacer()
                            }
                        }

                        // Message Content
                        VStack(alignment: .leading, spacing: 6) {
                            HStack {
                                Text("Message Content:")
                                    .font(.subheadline.weight(.semibold))
                                    .foregroundStyle(.secondary)
                                Spacer()
                                Text("\(messageInput.count) chars")
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }
                            TextEditor(text: $messageInput)
                                .frame(minHeight: 108, maxHeight: 180)
                                .padding(6)
                                .scrollContentBackground(.hidden)
                                .background(Color(.systemBackground))
                                .overlay(
                                    RoundedRectangle(cornerRadius: 8)
                                        .stroke(Color(.separator), lineWidth: 1)
                                )
                        }

                        // Send All Messages button
                        Button {
                            Task { await sendNow() }
                        } label: {
                            HStack(spacing: 8) {
                                if isSending {
                                    ProgressView()
                                        .tint(.white)
                                } else {
                                    Image(systemName: "paperplane.fill")
                                }
                                Text(isSending ? "Sending..." : "Send All Messages")
                                    .fontWeight(.bold)
                            }
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 14)
                            .foregroundColor(.white)
                            .background(isSending ? Color.lunatechBlueDark : Color.lunatechBlue)
                            .clipShape(RoundedRectangle(cornerRadius: 8))
                        }
                        .disabled(isSending)

                        // Schedule as Reminder button
                        Button {
                            showScheduleSheet = true
                        } label: {
                            HStack(spacing: 8) {
                                Image(systemName: "calendar.badge.plus")
                                Text("Schedule as Auto-Reminder")
                                    .fontWeight(.semibold)
                            }
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 12)
                            .foregroundColor(.lunatechBlue)
                            .background(Color.lunatechBlue.opacity(0.1))
                            .clipShape(RoundedRectangle(cornerRadius: 8))
                        }
                        .disabled(isSending)

                        // Status Output Box
                        if !statusHeader.isEmpty {
                            statusBox
                        }
                    }
                    .padding(20)
                    .background(Color(.secondarySystemGroupedBackground))
                    .clipShape(RoundedRectangle(cornerRadius: 14))
                    .shadow(color: Color.black.opacity(0.06), radius: 8, x: 0, y: 3)
                    .frame(maxWidth: 620)
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 16)
                .frame(maxWidth: .infinity)
            }
            .background(Color(.systemGroupedBackground))
            .navigationTitle("Lunatech SMS")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItemGroup(placement: .keyboard) {
                    Spacer()
                    Button("Done") {
                        hideKeyboard()
                    }
                }
            }
            .alert("Cannot Send", isPresented: $showValidationAlert) {
                Button("OK", role: .cancel) {}
            } message: {
                Text(validationMessage)
            }
            .sheet(isPresented: $showScheduleSheet) {
                AddEditReminderView(
                    initialRecipients: recipientsInput,
                    initialMessage: messageInput,
                    initialSenderMask: store.senderMask
                ) { newReminder in
                    store.addReminder(newReminder)
                    onScheduled?()
                }
            }
            .sheet(isPresented: $showContactPicker) {
                ContactPickerSheet { selected in
                    let existing = SMSAPIService.parseRecipients(from: recipientsInput)
                    var merged = existing
                    for contact in selected where !merged.contains(contact.normalizedPhone) {
                        merged.append(contact.normalizedPhone)
                    }
                    recipientsInput = merged.joined(separator: ", ")
                }
            }
            .sheet(isPresented: $showSaveContactSheet) {
                let firstNumber = SMSAPIService.parseRecipients(from: recipientsInput).first ?? ""
                AddEditContactView(initialPhone: firstNumber) { newContact in
                    store.addContact(newContact)
                }
            }
        }
    }

    private var missingAPIKeyBanner: some View {
        HStack(spacing: 10) {
            Image(systemName: "exclamationmark.triangle.fill")
                .foregroundColor(.orange)
            Text("Add your Dialog e-SMS API Key in the Settings tab before sending.")
                .font(.footnote.weight(.medium))
                .foregroundStyle(.primary)
            Spacer()
        }
        .padding(12)
        .background(Color.orange.opacity(0.14))
        .clipShape(RoundedRectangle(cornerRadius: 10))
        .frame(maxWidth: 620)
    }

    private var statusBox: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(statusHeader)
                .font(.system(.footnote, design: .monospaced).weight(.bold))

            ForEach(statusItems) { item in
                HStack(alignment: .top, spacing: 6) {
                    Text(item.isSuccess ? "✓" : "✗")
                        .font(.system(.caption, design: .monospaced).weight(.bold))
                        .foregroundColor(item.isSuccess ? .lunatechSuccess : .lunatechError)
                    Text(item.isSuccess
                         ? "Sent to \(item.recipient)"
                         : "Failed for \(item.recipient): \(item.detail)")
                        .font(.system(.caption, design: .monospaced))
                        .foregroundColor(item.isSuccess ? .lunatechSuccess : .lunatechError)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }

            if statusCompleted {
                Text("Task Completed.")
                    .font(.system(.footnote, design: .monospaced).weight(.bold))
                    .padding(.top, 4)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(14)
        .background(statusCompleted
                    ? Color.green.opacity(0.14)
                    : Color.yellow.opacity(0.18))
        .clipShape(RoundedRectangle(cornerRadius: 8))
    }

    private func sendNow() async {
        hideKeyboard()
        let recipients = SMSAPIService.parseRecipients(from: recipientsInput)
        guard !recipients.isEmpty else {
            validationMessage = "Please enter at least one mobile number."
            showValidationAlert = true
            return
        }
        guard !messageInput.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            validationMessage = "Please enter a message."
            showValidationAlert = true
            return
        }
        guard store.hasAPIKey else {
            validationMessage = "Please enter your Dialog e-SMS API Key in Settings first."
            showValidationAlert = true
            return
        }

        isSending = true
        statusCompleted = false
        statusItems = []
        statusHeader = "Processing \(recipients.count) recipient\(recipients.count == 1 ? "" : "s")..."

        _ = await store.sendQuickBulkSMS(
            recipientsRaw: recipientsInput,
            senderMask: store.senderMask,
            message: messageInput
        ) { item in
            Task { @MainActor in
                statusItems.append(item)
            }
        }

        statusCompleted = true
        isSending = false
    }

    private func hideKeyboard() {
        UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil)
    }
}
