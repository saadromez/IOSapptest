import SwiftUI

extension Color {
    static let lunatechBlue = Color(red: 26 / 255, green: 115 / 255, blue: 232 / 255)
    static let lunatechBlueDark = Color(red: 21 / 255, green: 87 / 255, blue: 176 / 255)
    static let lunatechSuccess = Color(red: 19 / 255, green: 115 / 255, blue: 51 / 255)
    static let lunatechError = Color(red: 197 / 255, green: 34 / 255, blue: 31 / 255)
}

struct ContentView: View {
    @EnvironmentObject private var store: ReminderStore
    @State private var selectedTab = 0

    var body: some View {
        TabView(selection: $selectedTab) {
            SendSMSView(onScheduled: {
                selectedTab = 1
            })
            .tabItem {
                Label("Send SMS", systemImage: "paperplane.fill")
            }
            .tag(0)

            RemindersView()
                .tabItem {
                    Label("Reminders", systemImage: "calendar.badge.clock")
                }
                .badge(store.dueCount > 0 ? store.dueCount : 0)
                .tag(1)

            ContactsView()
                .tabItem {
                    Label("Contacts", systemImage: "person.2.fill")
                }
                .tag(2)

            LogsView()
                .tabItem {
                    Label("Logs", systemImage: "list.bullet.rectangle.portrait")
                }
                .tag(3)

            SettingsView()
                .tabItem {
                    Label("Settings", systemImage: "gearshape.fill")
                }
                .tag(4)
        }
        .tint(.lunatechBlue)
    }
}
