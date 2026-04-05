import SwiftUI
import OneNoteCore

@main
struct OneNoteApp: App {
    @StateObject private var appState = AppState()

    var body: some Scene {
        WindowGroup {
            ContentView()
                .environmentObject(appState)
                .injectHostingWindow()
        }
        .commands {
            CommandGroup(replacing: .appInfo) {
                Button("About OneNote to Obsidian") {
                    NSApp.orderFrontStandardAboutPanel(nil)
                }
            }
            CommandGroup(after: .newItem) {
                Button("Sign Out") {
                    Task { await appState.signOut() }
                }
                .keyboardShortcut("s", modifiers: [.command, .shift])
            }
        }
        .windowStyle(.titleBar)
        .windowToolbarStyle(.unified)
        .defaultSize(width: 800, height: 560)

        Settings {
            SettingsView()
                .environmentObject(appState)
        }
    }
}
