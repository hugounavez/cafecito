import CafecitoData
import SwiftUI

@main struct MyApp: App {
    @State private var dataRetention = DataRetention()
    @State private var notifier: AttentionNotifier
    @AppStorage("fontSize") private var fontSize = 13.0

    init() {
        UserDefaults.standard.removeObject(forKey: "captureMode")
        _notifier = State(initialValue: AttentionNotifier(center: SystemNotificationCenter()))
    }

    var body: some Scene {
        WindowGroup {
            ContentView(dataRetention: dataRetention, notifier: notifier)
        }
        .commands {
            CommandGroup(after: .newItem) {
                NewTabCommands()
            }
            CommandGroup(replacing: .saveItem) {
                CloseTabCommand()
            }
            CommandGroup(after: .textEditing) {
                FindCommands()
            }
            CommandGroup(after: .toolbar) {
                Button("Increase Font Size") { fontSize = min(fontSize + 1, 72) }
                    .keyboardShortcut("=", modifiers: .command)
                Button("Decrease Font Size") { fontSize = max(fontSize - 1, 6) }
                    .keyboardShortcut("-", modifiers: .command)
                Button("Reset Font Size") { fontSize = 13 }
                    .keyboardShortcut("0", modifiers: .command)
                PaneFocusCommand()
            }
        }

        Settings {
            SettingsView(retention: dataRetention, notifier: notifier)
        }
    }
}
