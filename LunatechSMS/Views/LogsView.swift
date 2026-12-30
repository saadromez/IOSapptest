import SwiftUI

struct LogsView: View {
    @EnvironmentObject private var store: ReminderStore
    @State private var filter: LogFilter = .all

    enum LogFilter: String, CaseIterable, Identifiable {
        case all = "All"
        case sent = "Sent"
        case failed = "Failed"
        var id: String { rawValue }
    }

    private var filteredLogs: [SMSLogEntry] {
        switch filter {
        case .all: return store.logs
        case .sent: return store.logs.filter(\.isSuccess)
        case .failed: return store.logs.filter { !$0.isSuccess }
        }
    }

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                Picker("Filter", selection: $filter) {
                    ForEach(LogFilter.allCases) { item in
                        Text(item.rawValue).tag(item)
                    }
                }
                .pickerStyle(.segmented)
                .padding()

                if filteredLogs.isEmpty {
                    VStack(spacing: 12) {
                        Image(systemName: "tray")
                            .font(.system(size: 44))
                            .foregroundStyle(.secondary)
                        Text("No SMS logs yet")
                            .font(.headline)
                        Text("Sent and failed messages will appear here.")
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .background(Color(.systemGroupedBackground))
                } else {
                    List(filteredLogs) { entry in
                        VStack(alignment: .leading, spacing: 5) {
                            HStack {
                                Label(
                                    entry.recipient,
                                    systemImage: entry.isSuccess ? "checkmark.circle.fill" : "xmark.circle.fill"
                                )
                                .font(.subheadline.weight(.semibold))
                                .foregroundColor(entry.isSuccess ? .lunatechSuccess : .lunatechError)

                                Spacer()

                                Text(entry.timestamp.formatted(date: .abbreviated, time: .shortened))
                                    .font(.caption2)
                                    .foregroundStyle(.secondary)
                            }

                            if let title = entry.reminderTitle, !title.isEmpty {
                                Text("\(title) • Mask: \(entry.senderMask)")
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }

                            Text(entry.messagePreview)
                                .font(.caption)
                                .foregroundStyle(.primary)
                                .lineLimit(2)

                            Text(entry.detail)
                                .font(.system(.caption2, design: .monospaced))
                                .foregroundStyle(.secondary)
                                .lineLimit(3)
                        }
                        .padding(.vertical, 3)
                    }
                    .listStyle(.insetGrouped)
                }
            }
            .background(Color(.systemGroupedBackground))
            .navigationTitle("Delivery Logs")
            .toolbar {
                if !store.logs.isEmpty {
                    ToolbarItem(placement: .primaryAction) {
                        Button("Clear", role: .destructive) {
                            store.clearLogs()
                        }
                    }
                }
            }
        }
    }
}
