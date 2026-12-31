import SwiftUI

struct RemindersView: View {
    @EnvironmentObject private var store: ReminderStore
    @State private var showAddSheet = false
    @State private var editingReminder: SMSReminder?
    @State private var sendingID: UUID?

    var body: some View {
        NavigationStack {
            Group {
                if store.reminders.isEmpty {
                    emptyState
                } else {
                    List {
                        Section {
                            HStack(spacing: 10) {
                                Image(systemName: store.isCloudSyncReady
                                      ? "icloud.fill"
                                      : "icloud.slash")
                                    .foregroundColor(store.isCloudSyncReady ? .lunatechSuccess : .orange)
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(store.isCloudSyncReady
                                         ? "Cloud Auto-Send Active"
                                         : "Cloud Auto-Send Off")
                                        .font(.caption.weight(.bold))
                                    Text(store.isCloudSyncReady
                                         ? store.cloudSyncStatus
                                         : "Configure GitHub Token in Settings to auto-send while phone is locked.")
                                        .font(.caption2)
                                        .foregroundStyle(.secondary)
                                }
                                Spacer()
                                if store.isCloudSyncReady {
                                    Button {
                                        Task { await store.syncRemindersToCloud() }
                                    } label: {
                                        if store.isSyncingCloud {
                                            ProgressView().scaleEffect(0.8)
                                        } else {
                                            Image(systemName: "arrow.triangle.2.circlepath")
                                                .font(.subheadline.weight(.semibold))
                                        }
                                    }
                                    .buttonStyle(.plain)
                                    .disabled(store.isSyncingCloud)
                                }
                            }
                        }

                        if let banner = store.lastDispatchBanner {
                            Section {
                                HStack {
                                    Image(systemName: "checkmark.circle.fill")
                                        .foregroundColor(.lunatechSuccess)
                                    Text(banner)
                                        .font(.subheadline.weight(.medium))
                                    Spacer()
                                    Button {
                                        store.lastDispatchBanner = nil
                                    } label: {
                                        Image(systemName: "xmark.circle.fill")
                                            .foregroundStyle(.secondary)
                                    }
                                    .buttonStyle(.plain)
                                }
                            }
                        }

                        if store.dueCount > 0 {
                            Section {
                                Button {
                                    Task {
                                        await store.processDueReminders()
                                    }
                                } label: {
                                    HStack {
                                        if store.isProcessingDue {
                                            ProgressView()
                                        } else {
                                            Image(systemName: "paperplane.circle.fill")
                                                .foregroundColor(.orange)
                                        }
                                        Text(store.isProcessingDue
                                             ? "Sending due reminders..."
                                             : "Send \(store.dueCount) Due Reminder\(store.dueCount == 1 ? "" : "s") Now")
                                            .fontWeight(.semibold)
                                            .foregroundStyle(.primary)
                                        Spacer()
                                    }
                                }
                                .disabled(store.isProcessingDue || !store.hasAPIKey)
                            }
                        }

                        Section {
                            ForEach(store.reminders) { reminder in
                                reminderRow(reminder)
                                    .contentShape(Rectangle())
                                    .onTapGesture {
                                        editingReminder = reminder
                                    }
                                    .swipeActions(edge: .trailing, allowsFullSwipe: true) {
                                        Button(role: .destructive) {
                                            store.deleteReminder(id: reminder.id)
                                        } label: {
                                            Label("Delete", systemImage: "trash")
                                        }
                                    }
                                    .swipeActions(edge: .leading, allowsFullSwipe: false) {
                                        Button {
                                            Task {
                                                sendingID = reminder.id
                                                await store.sendReminderNow(id: reminder.id)
                                                sendingID = nil
                                            }
                                        } label: {
                                            Label("Send Now", systemImage: "paperplane")
                                        }
                                        .tint(.lunatechBlue)
                                    }
                            }
                        } header: {
                            Text("Scheduled Reminders (\(store.reminders.count))")
                        }
                    }
                    .listStyle(.insetGrouped)
                }
            }
            .navigationTitle("Reminders")
            .toolbar {
                ToolbarItem(placement: .primaryAction) {
                    Button {
                        showAddSheet = true
                    } label: {
                        Label("Add", systemImage: "plus.circle.fill")
                    }
                }
            }
            .sheet(isPresented: $showAddSheet) {
                AddEditReminderView(initialSenderMask: store.senderMask) { newReminder in
                    store.addReminder(newReminder)
                }
            }
            .sheet(item: $editingReminder) { reminder in
                AddEditReminderView(existingReminder: reminder) { updated in
                    store.updateReminder(updated)
                }
            }
        }
    }

    private var emptyState: some View {
        VStack(spacing: 16) {
            Image(systemName: "calendar.badge.clock")
                .font(.system(size: 56))
                .foregroundColor(.lunatechBlue.opacity(0.8))

            Text("No Scheduled SMS")
                .font(.title3.weight(.bold))

            Text("Create a one-time, daily, weekly, monthly, or yearly SMS reminder. When the time arrives, your phone alerts you and sends it via Dialog e-SMS.")
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .frame(maxWidth: 340)

            Button {
                showAddSheet = true
            } label: {
                Label("Add First Reminder", systemImage: "plus")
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

    private func reminderRow(_ reminder: SMSReminder) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .top) {
                VStack(alignment: .leading, spacing: 3) {
                    HStack(spacing: 6) {
                        Text(reminder.title.isEmpty ? "Untitled SMS" : reminder.title)
                            .font(.headline)
                            .foregroundStyle(reminder.isEnabled ? .primary : .secondary)

                        if reminder.isDue {
                            Text("DUE")
                                .font(.caption2.weight(.bold))
                                .padding(.horizontal, 6)
                                .padding(.vertical, 2)
                                .background(Color.orange.opacity(0.2))
                                .foregroundColor(.orange)
                                .clipShape(Capsule())
                        }
                    }

                    Text("\(reminder.recipients.count) recipient\(reminder.recipients.count == 1 ? "" : "s") • \(reminder.senderMask)")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }

                Spacer()

                Toggle("", isOn: Binding(
                    get: { reminder.isEnabled },
                    set: { _ in store.toggleReminder(id: reminder.id) }
                ))
                .labelsHidden()
            }

            Text(reminder.message)
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .lineLimit(2)

            HStack(spacing: 10) {
                Label(
                    reminder.scheduledDate.formatted(date: .abbreviated, time: .shortened),
                    systemImage: "clock"
                )
                .font(.caption.weight(.medium))
                .foregroundColor(reminder.isDue ? .orange : .lunatechBlue)

                Label(reminder.recurrence.shortLabel, systemImage: reminder.recurrence.systemImage)
                    .font(.caption.weight(.medium))
                    .padding(.horizontal, 8)
                    .padding(.vertical, 3)
                    .background(Color.lunatechBlue.opacity(0.1))
                    .foregroundColor(.lunatechBlue)
                    .clipShape(Capsule())

                Spacer()

                if sendingID == reminder.id {
                    ProgressView()
                        .scaleEffect(0.8)
                } else {
                    Button {
                        Task {
                            sendingID = reminder.id
                            await store.sendReminderNow(id: reminder.id)
                            sendingID = nil
                        }
                    } label: {
                        Image(systemName: "paperplane.fill")
                            .font(.caption)
                            .padding(6)
                            .background(Color.lunatechBlue.opacity(0.12))
                            .foregroundColor(.lunatechBlue)
                            .clipShape(Circle())
                    }
                    .buttonStyle(.plain)
                    .disabled(!store.hasAPIKey)
                }
            }
        }
        .padding(.vertical, 4)
    }
}
