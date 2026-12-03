import AppKit
import ServiceManagement
import SwiftUI

@main
enum MyTabsEntryPoint {
    @MainActor
    static func main() {
        let args = CommandLine.arguments.dropFirst()
        if args.first == AppUpdateInstaller.helperArgument {
            exit(AppUpdateInstaller.runHelper(Array(args.dropFirst())))
        }
        if args.first == "--version" {
            print(Bundle.main.infoDictionary?["CFBundleShortVersionString"] ?? "development")
            return
        }
        TabHopApp.main()
    }
}

@MainActor
private enum AppServices {
    static let updater = AppUpdater()
    static let loginItem = LoginItem()
}

struct TabHopApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) var appDelegate

    var body: some Scene {
        MenuBarExtra("myTabs", systemImage: "arrow.up.arrow.down.square") {
            MenuContent()
        }
    }
}

@MainActor
struct MenuContent: View {
    @ObservedObject var queue = QueueWatcher.shared
    @ObservedObject private var updater = AppServices.updater
    @ObservedObject private var loginItem = AppServices.loginItem

    var body: some View {
        Section {
            if queue.paused {
                Button("Resume myTabs") { queue.paused = false }
            } else {
                Button("Pause myTabs") { queue.paused = true }
            }
            Button("Check Inbox Now") { queue.checkNow() }
                .disabled(queue.paused)
            if let status = queue.statusMessage {
                Text(status)
            }
            Button("Open \(queue.recent.count) recent link\(queue.recent.count == 1 ? "" : "s") again") {
                queue.reopenRecent()
            }
            .disabled(queue.recent.isEmpty)
        }
        Section("Last 5 sent") {
            if queue.recent.isEmpty {
                Text("Nothing sent yet").font(.caption)
            } else {
                ForEach(queue.recent.prefix(5), id: \.id) { link in
                    Button(link.display) {
                        NSWorkspace.shared.open(link.url)
                    }
                }
            }
        }
        Section {
            if loginItem.status == .requiresApproval {
                Button("Approve Launch at Login…") { loginItem.approve() }
            } else {
                Toggle("Launch at Login", isOn: Binding(
                    get: { loginItem.status == .enabled },
                    set: { loginItem.setEnabled($0) }
                ))
                .disabled(!loginItem.canRegister)
            }
            if let message = loginItem.message { Text(message) }
            Menu(updater.available == nil ? "Software Update" : "Update Available") {
                Toggle("Automatically Check for Updates", isOn: $updater.automaticallyChecks)
                if let available = updater.available {
                    Button("Update to \(available.version) & Relaunch") {
                        Task { await updater.install() }
                    }
                    .disabled(updater.isBusy)
                } else {
                    Button("Check for Updates…") { Task { await updater.check() } }
                        .disabled(updater.isBusy || updater.currentVersion == nil)
                }
                if let message = updater.message { Text(message) }
                SwiftUI.Link("GitHub Releases", destination: AppUpdateRelease.releasesPage)
            }
            Button("Show queue file") { queue.revealQueue() }
            Button("Quit myTabs") { NSApp.terminate(nil) }
        }
    }
}

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    func applicationDidFinishLaunching(_ notification: Notification) {
        QueueWatcher.shared.start()
        AppServices.loginItem.registerByDefault()
        AppServices.updater.start()
    }

    func applicationDidBecomeActive(_ notification: Notification) {
        AppServices.loginItem.refresh()
    }

    func applicationWillTerminate(_ notification: Notification) {
        QueueWatcher.shared.stop()
    }
}
