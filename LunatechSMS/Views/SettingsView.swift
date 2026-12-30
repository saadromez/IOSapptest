import SwiftUI
import UserNotifications

struct SettingsView: View {
    @EnvironmentObject private var store: ReminderStore
    @State private var apiKeyDraft = ""
    @State private var senderMaskDraft = ""
    @State private var revealKey = false
    @State private var savedBanner = false
    @State private var notificationStatus: UNAuthorizationStatus = .notDetermined

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    HStack {
                        if revealKey {
                            TextField("Dialog e-SMS esmsqk API Key", text: $apiKeyDraft)
                                .textInputAutocapitalization(.never)
                                .autocorrectionDisabled()
                                .font(.system(.footnote, design: .monospaced))
                        } else {
                            SecureField("Dialog e-SMS esmsqk API Key", text: $apiKeyDraft)
                                .textInputAutocapitalization(.never)
                                .autocorrectionDisabled()
                        }
                        Button {
                            revealKey.toggle()
                        } label: {
                            Image(systemName: revealKey ? "eye.slash" : "eye")
                                .foregroundStyle(.secondary)
                        }
                        .buttonStyle(.plain)
                    }

                    TextField("Sender Mask (e.g. VcareINVEST)", text: $senderMaskDraft)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()

                    Button {
                        store.updateAPIKey(apiKeyDraft)
                        store.updateSenderMask(senderMaskDraft)
                        savedBanner = true
                        Task {
                            try? await Task.sleep(nanoseconds: 2_000_000_000)
                            savedBanner = false
                        }
                    } label: {
                        HStack {
                            Image(systemName: savedBanner ? "checkmark.circle.fill" : "square.and.arrow.down")
                            Text(savedBanner ? "Saved to Keychain" : "Save Credentials")
                                .fontWeight(.semibold)
                        }
                    }
                } header: {
                    Text("Dialog e-SMS API")
                } footer: {
                    Text("Your API key is stored securely in the iOS Keychain and never pushed to GitHub. You can also set the ESMS_API_KEY secret in GitHub Actions to pre-fill it at build time.")
                }

                Section("Automation & Notifications") {
                    Toggle("Auto-send due SMS on open", isOn: Binding(
                        get: { store.autoSendDueOnOpen },
                        set: { store.setAutoSendDueOnOpen($0) }
                    ))

                    HStack {
                        Text("Notification Permission")
                        Spacer()
                        Text(notificationStatusLabel)
                            .foregroundColor(notificationStatus == .authorized ? .lunatechSuccess : .orange)
                            .font(.subheadline.weight(.medium))
                    }

                    if notificationStatus != .authorized {
                        Button("Request Notification Access") {
                            Task {
                                _ = await NotificationService.shared.requestAuthorization()
                                notificationStatus = await NotificationService.shared.authorizationStatus()
                            }
                        }
                    }
                }

                Section("How iOS Scheduling Works") {
                    VStack(alignment: .leading, spacing: 8) {
                        Text("Apple does not allow apps to run exact background timers silently when closed.")
                            .font(.subheadline.weight(.semibold))
                        Text("• When a scheduled reminder's time arrives, this app fires a local notification with a \"Send SMS Now\" button.\n• Tapping the notification, opening the app, or receiving an iOS background refresh automatically dispatches due SMS via Dialog e-SMS.\n• For 100% hands-free firing at an exact minute, you can also create a Time of Day automation in the built-in iOS Shortcuts app using \"Get Contents of URL\".")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                    .padding(.vertical, 4)
                }

                Section("About") {
                    HStack {
                        Text("App")
                        Spacer()
                        Text("Lunatech Bulk SMS")
                            .foregroundStyle(.secondary)
                    }
                    HStack {
                        Text("Version")
                        Spacer()
                        Text("1.0.0")
                            .foregroundStyle(.secondary)
                    }
                }
            }
            .navigationTitle("Settings")
            .onAppear {
                apiKeyDraft = store.apiKey
                senderMaskDraft = store.senderMask
            }
            .task {
                notificationStatus = await NotificationService.shared.authorizationStatus()
            }
        }
    }

    private var notificationStatusLabel: String {
        switch notificationStatus {
        case .authorized: return "Allowed"
        case .provisional: return "Provisional"
        case .denied: return "Denied"
        case .ephemeral: return "Ephemeral"
        case .notDetermined: return "Not Set"
        @unknown default: return "Unknown"
        }
    }
}
