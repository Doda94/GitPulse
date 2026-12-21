import AppKit
import SwiftUI

@main
enum Main {
    static func main() {
        if CommandLine.arguments.contains("--self-test") {
            Task {
                let code = await SelfTest.run()
                exit(code)
            }
            dispatchMain()
        } else {
            GitPulseApp.main()
        }
    }
}

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.setActivationPolicy(.accessory)
        if !Demo.isOn { NotificationManager.shared.configure() }
        AppStore.shared.start()
        #if DEMO
        if let path = Demo.exportIconPath { exit(Demo.exportIcon(to: path) ? 0 : 1) }
        if Demo.showcase || Demo.banner { Showcase.open(store: AppStore.shared) }
        #endif

        if CommandLine.arguments.contains("--test-notification") {
            DispatchQueue.main.asyncAfter(deadline: .now() + 2) {
                NotificationManager.shared.postTest()
            }
        }
        if CommandLine.arguments.contains("--diagnose") {
            let delay = Double(ProcessInfo.processInfo.environment["GITPULSE_DIAGNOSE_DELAY"] ?? "") ?? 8
            DispatchQueue.main.asyncAfter(deadline: .now() + delay) { Self.diagnose() }
        }
    }

    /// `--diagnose`: prints the status item's state and notification authorization, then exits.
    private static func diagnose() {
        print("bundle id:  \(Bundle.main.bundleIdentifier ?? "(none)")")
        print("activation: \(NSApp.activationPolicy() == .accessory ? "accessory (no Dock icon)" : "\(NSApp.activationPolicy().rawValue)")")
        for w in NSApp.windows where String(describing: type(of: w)).contains("StatusBar") {
            print("status item window: \(type(of: w)) frame=\(w.frame) visible=\(w.isVisible) screen=\(w.screen?.localizedName ?? "nil")")
        }
        let s = AppStore.shared
        print("store: login=\(s.login ?? "nil") inbox=\(s.notifications.count) reviews=\(s.reviewRequests.count) myPRs=\(s.myPRs.count) badge=\(s.badgeCount) error=\(s.error?.message ?? "none")")
        NotificationManager.shared.authorizationSummary { summary in
            print("notifications: \(summary)")
            exit(0)
        }
    }
}

struct GitPulseApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var delegate
    @StateObject private var store = AppStore.shared

    /// Showcase runs stay out of the menu bar so they don't sit next to a real GitPulse.
    @State private var inMenuBar = !(Demo.showcase || Demo.banner)

    var body: some Scene {
        MenuBarExtra(isInserted: $inMenuBar) {
            PopoverView()
                .environmentObject(store)
        } label: {
            MenuBarLabel(store: store)
        }
        .menuBarExtraStyle(.window)
    }
}

struct MenuBarLabel: View {
    @ObservedObject var store: AppStore

    var body: some View {
        let count = store.badgeCount
        let symbol: String = {
            if let e = store.error, e.isAuthProblem { return "bell.slash" }
            return count > 0 ? "bell.badge" : "bell"
        }()
        HStack(spacing: 2) {
            Image(systemName: symbol)
            if count > 0 { Text("\(count)") }
        }
    }
}
