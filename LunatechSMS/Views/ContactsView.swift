import SwiftUI

struct ContactsView: View {
    @EnvironmentObject private var store: ReminderStore
    @State private var searchText = ""
    @State private var showAddSheet = false
    @State private var editingContact: SavedContact?

    private var filteredContacts: [SavedContact] {
        let query = searchText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !query.isEmpty else { return store.contacts }
        return store.contacts.filter {
            $0.name.localizedCaseInsensitiveContains(query) ||
            $0.phoneNumber.localizedCaseInsensitiveContains(query) ||
            $0.note.localizedCaseInsensitiveContains(query)
        }
    }

    var body: some View {
        NavigationStack {
            Group {
                if store.contacts.isEmpty {
                    emptyState
                } else {
                    List {
                        Section {
                            ForEach(filteredContacts) { contact in
                                contactRow(contact)
                                    .contentShape(Rectangle())
                                    .onTapGesture {
                                        editingContact = contact
                                    }
                                    .swipeActions(edge: .trailing, allowsFullSwipe: true) {
                                        Button(role: .destructive) {
                                            store.deleteContact(id: contact.id)
                                        } label: {
                                            Label("Delete", systemImage: "trash")
                                        }
                                    }
                            }
                        } header: {
                            Text("Saved Contacts (\(filteredContacts.count))")
                        }
                    }
                    .listStyle(.insetGrouped)
                    .searchable(text: $searchText, prompt: "Search name or number")
                }
            }
            .navigationTitle("Contacts")
            .toolbar {
                ToolbarItem(placement: .primaryAction) {
                    Button {
                        showAddSheet = true
                    } label: {
                        Label("Add Contact", systemImage: "person.badge.plus")
                    }
                }
            }
            .sheet(isPresented: $showAddSheet) {
                AddEditContactView { newContact in
                    store.addContact(newContact)
                }
            }
            .sheet(item: $editingContact) { contact in
                AddEditContactView(existingContact: contact) { updated in
                    store.updateContact(updated)
                }
            }
        }
    }

    private var emptyState: some View {
        VStack(spacing: 16) {
            Image(systemName: "person.2.circle")
                .font(.system(size: 56))
                .foregroundColor(.lunatechBlue.opacity(0.8))

            Text("No Saved Contacts")
                .font(.title3.weight(.bold))

            Text("Save frequently used phone numbers with names so you can quickly pick them when sending bulk SMS or scheduling reminders.")
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .frame(maxWidth: 340)

            Button {
                showAddSheet = true
            } label: {
                Label("Add First Contact", systemImage: "person.badge.plus")
                    .fontWeight(.semibold)
                    .padding(.horizontal, 20)
                    .padding(.vertical, 12)
                    .background(Color.lunatechBlue)
                    .foregroundColor(.white)
                    .clipShape(RoundedRectangle(cornerRadius: 10))
            }
            .padding(.top, 4)
        }
        .padding(24)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Color(.systemGroupedBackground))
    }

    private func contactRow(_ contact: SavedContact) -> some View {
        HStack(spacing: 12) {
            ZStack {
                Circle()
                    .fill(Color.lunatechBlue.opacity(0.14))
                    .frame(width: 40, height: 40)
                Text(initials(for: contact.displayLabel))
                    .font(.subheadline.weight(.bold))
                    .foregroundColor(.lunatechBlue)
            }

            VStack(alignment: .leading, spacing: 2) {
                Text(contact.displayLabel)
                    .font(.headline)
                Text(contact.normalizedPhone)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                if !contact.note.isEmpty {
                    Text(contact.note)
                        .font(.caption)
                        .foregroundColor(.lunatechBlue)
                }
            }

            Spacer()

            Image(systemName: "chevron.right")
                .font(.caption)
                .foregroundStyle(.tertiary)
        }
        .padding(.vertical, 3)
    }

    private func initials(for text: String) -> String {
        let parts = text.split(separator: " ")
        if parts.count >= 2 {
            return String(parts[0].prefix(1) + parts[1].prefix(1)).uppercased()
        }
        return String(text.prefix(2)).uppercased()
    }
}

struct AddEditContactView: View {
    @Environment(\.dismiss) private var dismiss

    var existingContact: SavedContact?
    var onSave: (SavedContact) -> Void

    @State private var name: String
    @State private var phoneNumber: String
    @State private var note: String
    @State private var showError = false
    @State private var errorMessage = ""

    init(
        existingContact: SavedContact? = nil,
        initialPhone: String = "",
        onSave: @escaping (SavedContact) -> Void
    ) {
        self.existingContact = existingContact
        self.onSave = onSave
        _name = State(initialValue: existingContact?.name ?? "")
        _phoneNumber = State(initialValue: existingContact?.phoneNumber ?? initialPhone)
        _note = State(initialValue: existingContact?.note ?? "")
    }

    var body: some View {
        NavigationStack {
            Form {
                Section("Contact Information") {
                    TextField("Name (e.g. Kasun Perera)", text: $name)
                        .textContentType(.name)
                    TextField("Phone Number (e.g. 71XXXXXXX)", text: $phoneNumber)
                        .keyboardType(.phonePad)
                        .textContentType(.telephoneNumber)
                    TextField("Group / Note (optional)", text: $note)
                }
            }
            .navigationTitle(existingContact == nil ? "New Contact" : "Edit Contact")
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
        }
    }

    private func save() {
        let cleanPhone = phoneNumber
            .replacingOccurrences(of: " ", with: "")
            .replacingOccurrences(of: "-", with: "")
            .trimmingCharacters(in: .whitespacesAndNewlines)

        guard !cleanPhone.isEmpty else {
            errorMessage = "Please enter a valid phone number."
            showError = true
            return
        }

        let cleanName = name.trimmingCharacters(in: .whitespacesAndNewlines)
        let contact = SavedContact(
            id: existingContact?.id ?? UUID(),
            name: cleanName.isEmpty ? cleanPhone : cleanName,
            phoneNumber: cleanPhone,
            note: note.trimmingCharacters(in: .whitespacesAndNewlines),
            createdAt: existingContact?.createdAt ?? Date()
        )
        onSave(contact)
        dismiss()
    }
}
