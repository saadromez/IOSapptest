import SwiftUI
import BackgroundTasks

@main
struct LunatechSMSApp: App {
    @StateObject private var store = ReminderStore()
    @Environment(\.scenePhase) private var scenePhase

    static let backgroundTaskIdentifier = "com.lunatech.smssender.refresh"

    init() {
        NotificationService.shared.configure()
        registerBackgroundTask()
    }

    var body: some Scene {
        WindowGroup {
            ContentView()
                .environmentObject(store)
                .task {
                    _ = await NotificationService.shared.requestAuthorization()
                    NotificationService.shared.resyncAll(reminders: store.reminders)
                    await store.processDueReminders()
                    scheduleNextBackgroundRefresh()
                }
        }
        .onChange(of: scenePhase) { newPhase in
            switch newPhase {
            case .active:
                Task {
                    await store.processDueReminders()
                }
            case .background:
                scheduleNextBackgroundRefresh()
            default:
                break
            }
        }
    }

    private func registerBackgroundTask() {
        BGTaskScheduler.shared.register(
            forTaskWithIdentifier: Self.backgroundTaskIdentifier,
            using: nil
        ) { task in
            guard let refreshTask = task as? BGAppRefreshTask else {
                task.setTaskCompleted(success: false)
                return
            }
            handleBackgroundRefresh(task: refreshTask)
        }
    }

    private func handleBackgroundRefresh(task: BGAppRefreshTask) {
        scheduleNextBackgroundRefresh()

        let workTask = Task {
            let processed = await store.processDueReminders()
            task.setTaskCompleted(success: processed >= 0)
        }

        task.expirationHandler = {
            workTask.cancel()
        }
    }

    private func scheduleNextBackgroundRefresh() {
        let request = BGAppRefreshTaskRequest(identifier: Self.backgroundTaskIdentifier)
        request.earliestBeginDate = Date(timeIntervalSinceNow: 15 * 60)
        do {
            try BGTaskScheduler.shared.submit(request)
        } catch {
            // Simulator or disabled background refresh may reject submission; ignore silently.
        }
    }
}
