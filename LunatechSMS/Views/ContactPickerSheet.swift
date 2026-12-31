import SwiftUI

struct ContactPickerSheet: View {
    @EnvironmentObject private var store: ReminderStore
    @Environment(\.dismiss) private var dismiss

    var onSelect: ([SavedContact]) -> Void

    @State private var searchText = ""
    @State private var selectedIDs: Set<UUID> = []
    @State private var showQuickAdd = false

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
                    VStack(spacing: 14) {
                        Image(systemName: "person.badge.plus")
                            .font(.system(size: 48))
                            .foregroundColor(.lunatechBlue.opacity(0.8))
                        Text("No saved contacts yet")
                            .font(.headline)
                        Text("Add a contact now to reuse it anytime.")
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                        Button {
                            showQuickAdd = true
                        } label: {
                            Label("Add Contact", systemImage: "plus")
                                .fontWeight(.semibold)
                                .padding(.horizontal, 18)
                                .padding(.vertical, 10)
                                .background(Color.lunatechBlue)
                                .foregroundColor(.white)
                                .clipShape(RoundedRectangle(cornerRadius: 8))
                        }
                    }
                    .padding(24)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .background(Color(.systemGroupedBackground))
                } else {
                    List {
                        Section {
                            HStack {
                                Button("Select All") {
                                    selectedIDs = Set(filteredContacts.map(\.id))
                                }
                                .font(.subheadline.weight(.medium))

                                Spacer()

                                Button("Clear") {
                                    selectedIDs.removeAll()
                                }
                                .font(.subheadline.weight(.medium))
                                .foregroundColor(.secondary)
                            }
                        }

                        Section("Contacts") {
                            ForEach(filteredContacts) { contact in
                                Button {
                                    if selectedIDs.contains(contact.id) {
                                        selectedIDs.remove(contact.id)
                                    } else {
                                        selectedIDs.insert(contact.id)
                                    }
                                } label: {
                                    HStack {
                                        Image(systemName: selectedIDs.contains(contact.id)
                                              ? "checkmark.circle.fill"
                                              : "circle")
                                            .font(.title3)
                                            .foregroundColor(selectedIDs.contains(contact.id)
                                                             ? .lunatechBlue
                                                             : .secondary)

                                        VStack(alignment: .leading, spacing: 2) {
                                            Text(contact.displayLabel)
                                                .font(.body.weight(.medium))
                                                .foregroundStyle(.primary)
                                            Text(contact.normalizedPhone)
                                                .font(.caption)
                                                .foregroundStyle(.secondary)
                                        }

                                        Spacer()

                                        if !contact.note.isEmpty {
                                            Text(contact.note)
                                                .font(.caption2)
                                                .padding(.horizontal, 6)
                                                .padding(.vertical, 2)
                                                .background(Color.lunatechBlue.opacity(0.1))
                                                .foregroundColor(.lunatechBlue)
                                                .clipShape(Capsule())
                                        }
                                    }
                                }
                            }
                        }
                    }
                    .listStyle(.insetGrouped)
                    .searchable(text: $searchText, prompt: "Search contacts")
                }
            }
            .navigationTitle("Pick Contacts")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button {
                        showQuickAdd = true
                    } label: {
                        Image(systemName: "plus")
                    }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Add (\(selectedIDs.count))") {
                        let chosen = store.contacts.filter { selectedIDs.contains($0.id) }
                        onSelect(chosen)
                        dismiss()
                    }
                    .fontWeight(.semibold)
                    .disabled(selectedIDs.isEmpty)
                }
            }
            .sheet(isPresented: $showQuickAdd) {
                AddEditContactView { newContact in
                    store.addContact(newContact)
                    selectedIDs.insert(newContact.id)
                }
            }
        }
    }
}
