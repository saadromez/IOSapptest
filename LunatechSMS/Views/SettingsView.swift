import SwiftUI
import UserNotifications

struct SettingsView: View {
    @EnvironmentObject private var store: ReminderStore
    @State private var apiKeyDraft = ""
    @State private var senderMaskDraft = ""
    @State private var revealKey = false
    @State private var savedBanner = false

    @State private var githubRepoDraft = ""
    @State private var githubTokenDraft = ""
    @State private var cloudEnabledDraft = true
    @State private var revealGitHubToken = false
    @State private var cloudSavedBanner = false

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
                    Text("Your API key is stored securely in the iOS Keychain and never pushed to GitHub. Also add ESMS_API_KEY in GitHub Secrets for Cloud Auto-Send.")
                }

                Section {
                    Toggle("Enable Cloud Auto-Send", isOn: $cloudEnabledDraft)

                    TextField("GitHub Repo (owner/repo)", text: $githubRepoDraft)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                        .font(.system(.footnote, design: .monospaced))

                    HStack {
                        if revealGitHubToken {
                            TextField("GitHub Personal Access Token", text: $githubTokenDraft)
                                .textInputAutocapitalization(.never)
                                .autocorrectionDisabled()
                                .font(.system(.footnote, design: .monospaced))
                        } else {
                            SecureField("GitHub Personal Access Token", text: $githubTokenDraft)
                                .textInputAutocapitalization(.never)
                                .autocorrectionDisabled()
                        }
                        Button {
                            revealGitHubToken.toggle()
                        } label: {
                            Image(systemName: revealGitHubToken ? "eye.slash" : "eye")
                                .foregroundStyle(.secondary)
                        }
                        .buttonStyle(.plain)
                    }

                    Button {
                        store.updateCloudSettings(
                            repo: githubRepoDraft,
                            token: githubTokenDraft,
                            enabled: cloudEnabledDraft
                        )
                        cloudSavedBanner = true
                        Task {
                            if store.isCloudSyncReady {
                                await store.syncRemindersToCloud()
                            }
                            try? await Task.sleep(nanoseconds: 2_000_000_000)
                            cloudSavedBanner = false
                        }
                    } label: {
                        HStack {
                            if store.isSyncingCloud {
                                ProgressView()
                            } else {
                                Image(systemName: cloudSavedBanner ? "checkmark.circle.fill" : "icloud.and.arrow.up")
                            }
                            Text(cloudSavedBanner ? "Saved & Syncing" : "Save & Sync to Cloud")
                                .fontWeight(.semibold)
                        }
                    }
                    .disabled(store.isSyncingCloud)

                    HStack {
                        Text("Status")
                        Spacer()
                        Text(store.cloudSyncStatus)
                            .font(.caption)
                            .foregroundColor(store.isCloudSyncReady ? .lunatechSuccess : .orange)
                            .multilineTextAlignment(.trailing)
                    }
                } header: {
                    Text("Cloud Auto-Send (Works While Locked)")
                } footer: {
                    Text("Apple blocks closed iOS apps from sending SMS on exact timers. Cloud Auto-Send syncs your reminders to scheduled_reminders.json in your GitHub repo. A free GitHub Actions cron job checks every 5 minutes and sends due SMS automatically — even if you forget to check your phone or it is turned off.\n\nCreate a fine-grained GitHub token with Contents: Read & write on your repo and paste it above (stored only in iOS Keychain).")
                }

                Section("Local Alerts & App Behavior") {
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

                Section("About") {
                    HStack {
                        Text("App")
                        Spacer()
                        Text("VCARE SMS (Lunatech)")
                            .foregroundStyle(.secondary)
                    }
                    HStack {
                        Text("Version")
                        Spacer()
                        Text("1.1.0")
                            .foregroundStyle(.secondary)
                    }
                }
            }
            .navigationTitle("Settings")
            .onAppear {
                apiKeyDraft = store.apiKey
                senderMaskDraft = store.senderMask
                githubRepoDraft = store.githubRepo
                githubTokenDraft = store.githubToken
                cloudEnabledDraft = store.cloudSyncEnabled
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
