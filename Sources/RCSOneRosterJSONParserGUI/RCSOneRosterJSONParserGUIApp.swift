import AppKit
import SwiftUI

final class AppDelegate: NSObject, NSApplicationDelegate {
    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApplication.shared.setActivationPolicy(.regular)
        NSApplication.shared.activate(ignoringOtherApps: true)
    }
}

@main
struct RCSOneRosterJSONParserGUIApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate
    @StateObject private var appState = AppState()

    var body: some Scene {
        WindowGroup("Canvas JSON Explorer") {
            ContentView()
                .environmentObject(appState)
                .frame(minWidth: 1080, minHeight: 700)
        }
        .defaultSize(width: 1480, height: 860)
        .commands {
            CommandGroup(replacing: .appInfo) {
                Button("About Canvas JSON Explorer") {
                    appState.showingAbout = true
                }
            }

            CommandMenu("Help") {
                Button("Canvas JSON Explorer Help") {
                    appState.showingHelp = true
                }

                Button("About Canvas JSON Explorer") {
                    appState.showingAbout = true
                }
            }
        }
    }
}
