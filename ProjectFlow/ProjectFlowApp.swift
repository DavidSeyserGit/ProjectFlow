import SwiftUI
import UserNotifications

@main
struct ProjectFlowApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) var appDelegate
    let persistenceController = PersistenceController.shared

    @State private var showQuickCapture = false

    var body: some Scene {
        WindowGroup {
            ContentView()
                .environment(\.managedObjectContext, persistenceController.container.viewContext)
        }
        .commands {
            CommandGroup(replacing: .newItem) {
                Button("New Task") {
                    NotificationCenter.default.post(name: .newTask, object: nil)
                }
                .keyboardShortcut("n", modifiers: .command)

                Button("New Project") {
                    NotificationCenter.default.post(name: .newProject, object: nil)
                }
                .keyboardShortcut("n", modifiers: [.command, .shift])

                Divider()

                Button("Quick Capture") {
                    NotificationCenter.default.post(name: .showQuickCapture, object: nil)
                }
                .keyboardShortcut(" ", modifiers: [.command, .shift])
            }
        }

        // Menu bar widget
        MenuBarExtra {
            MenuBarView()
                .environment(\.managedObjectContext, persistenceController.container.viewContext)
        } label: {
            MenuBarLabel()
                .environment(\.managedObjectContext, persistenceController.container.viewContext)
        }
        .menuBarExtraStyle(.window)

        // Quick capture panel
        Window("Quick Capture", id: "quick-capture") {
            QuickCaptureView()
                .environment(\.managedObjectContext, persistenceController.container.viewContext)
        }
        .windowStyle(.hiddenTitleBar)
        .windowResizability(.contentSize)
        .defaultPosition(.center)
    }
}

// MARK: - App Delegate
class AppDelegate: NSObject, NSApplicationDelegate, UNUserNotificationCenterDelegate {
    func applicationDidFinishLaunching(_ notification: Notification) {
        // Request notification permission
        UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound, .badge]) { granted, _ in
            if granted {
                self.scheduleMorningDigest()
            }
        }
        UNUserNotificationCenter.current().delegate = self

        // Register global hotkey
        registerGlobalHotkey()
    }

    func registerGlobalHotkey() {
        NSEvent.addGlobalMonitorForEvents(matching: .keyDown) { event in
            // ⌘⇧Space for quick capture
            if event.modifierFlags.contains([.command, .shift]) && event.keyCode == 49 {
                NotificationCenter.default.post(name: .showQuickCapture, object: nil)
            }
        }
    }

    func scheduleMorningDigest() {
        let center = UNUserNotificationCenter.current()
        center.removePendingNotificationRequests(withIdentifiers: ["morning-digest"])

        var dateComponents = DateComponents()
        dateComponents.hour = 8
        dateComponents.minute = 0

        let trigger = UNCalendarNotificationTrigger(dateMatching: dateComponents, repeats: true)

        let content = UNMutableNotificationContent()
        content.title = "Good morning!"
        content.body = getMorningDigestBody()
        content.sound = .default

        let request = UNNotificationRequest(identifier: "morning-digest", content: content, trigger: trigger)
        center.add(request)
    }

    func getMorningDigestBody() -> String {
        let context = PersistenceController.shared.container.viewContext
        let request = Task.fetchRequest()
        request.predicate = NSPredicate(format: "status != %@", "done")

        let count = (try? context.count(for: request)) ?? 0

        // Count tasks due today
        let calendar = Calendar.current
        let startOfDay = calendar.startOfDay(for: Date())
        let endOfDay = calendar.date(byAdding: .day, value: 1, to: startOfDay)!

        let todayRequest = Task.fetchRequest()
        todayRequest.predicate = NSPredicate(format: "dueDate >= %@ AND dueDate < %@ AND status != %@", startOfDay as NSDate, endOfDay as NSDate, "done")
        let todayCount = (try? context.count(for: todayRequest)) ?? 0

        if todayCount > 0 {
            return "You have \(todayCount) task\(todayCount == 1 ? "" : "s") due today. \(count) total open."
        } else {
            return "You have \(count) open task\(count == 1 ? "" : "s"). No deadlines today."
        }
    }

    // Handle notification tap
    func userNotificationCenter(_ center: UNUserNotificationCenter, didReceive response: UNNotificationResponse) async {
        NSApp.activate(ignoringOtherApps: true)
    }
}

extension Notification.Name {
    static let newTask = Notification.Name("newTask")
    static let newProject = Notification.Name("newProject")
    static let showQuickCapture = Notification.Name("showQuickCapture")
}
