import SwiftUI
import AppKit
import BodyKit

@main
struct BodyPadApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) var appDelegate
    @StateObject private var model = AppModel()

    var body: some Scene {
        WindowGroup("BodyPad") {
            ContentView()
                .environmentObject(model)
                .frame(minWidth: 1080, minHeight: 600)
        }
        Window("Bindings", id: "bindings") {
            BindingsEditor()
                .environmentObject(model)
                .frame(minWidth: 820, minHeight: 560)
        }
    }
}

final class AppDelegate: NSObject, NSApplicationDelegate {
    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.setActivationPolicy(.regular)
        NSApp.activate(ignoringOtherApps: true)
    }

    func applicationWillTerminate(_ notification: Notification) {
        KeyOutput.shared.releaseAll()
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { true }
}
