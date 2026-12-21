import ServiceManagement
import SwiftUI

struct SettingsView: View {
    @EnvironmentObject var store: AppStore

    @AppStorage(Prefs.pollIntervalKey) private var pollInterval = 60
    @AppStorage(Prefs.showNotificationsKey) private var showNotifications = true
    @AppStorage(Prefs.showCIKey) private var showCI = false
    @AppStorage(Prefs.layoutKey) private var layout = ListLayout.tabs.rawValue
    @AppStorage(Prefs.densityKey) private var density = RowDensity.comfortable.rawValue
    @AppStorage(Prefs.groupingKey) private var grouping = Grouping.date.rawValue
    @AppStorage(Prefs.appearanceKey) private var appearance = Appearance.system.rawValue
    @State private var launchAtLogin = SMAppService.mainApp.status == .enabled
    @State private var launchError: String?
    @State private var access: NotificationAccess?

    var body: some View {
        Form {
            Section("Notifications") {
                accessRow
                Toggle(isOn: $showNotifications) {
                    labeled("Banners for new items", "Mentions, review requests and reviews on your PRs")
                }
                LabeledContent {
                    Button("Send") { NotificationManager.shared.postTest() }
                } label: {
                    labeled("Test banner", "Check that macOS lets GitPulse notify you")
                }
            }

            Section("Inbox") {
                Picker(selection: $pollInterval) {
                    ForEach(Prefs.pollChoices, id: \.self) { s in
                        Text(s < 60 ? "\(s)s" : "\(s / 60)m").tag(s)
                    }
                } label: {
                    labeled("Check every", "GitHub may ask for longer; that wins")
                }
                .pickerStyle(.segmented)
                Toggle(isOn: $showCI) {
                    labeled("Show CI activity and subscribed", "Hidden by default to keep the inbox quiet")
                }
            }

            Section("Layout") {
                segmented("Lists", $layout, ListLayout.allCases.map { ($0.rawValue, $0.title) })
                segmented("Rows", $density, RowDensity.allCases.map { ($0.rawValue, $0.title) })
                segmented("Group by", $grouping, Grouping.allCases.map { ($0.rawValue, $0.title) })
                segmented("Appearance", $appearance, Appearance.allCases.map { ($0.rawValue, $0.title) })
            }

            Section("General") {
                Toggle("Launch at login", isOn: Binding(
                    get: { launchAtLogin },
                    set: { setLaunchAtLogin($0) }))
                if let launchError {
                    Text(launchError).font(.caption).foregroundStyle(.red)
                } else if SMAppService.mainApp.status == .requiresApproval {
                    Text("Approve GitPulse in System Settings > General > Login Items.")
                        .font(.caption).foregroundStyle(.orange)
                }
                LabeledContent {
                    Button("Quit GitPulse", role: .destructive) { store.quit() }
                } label: {
                    HStack(spacing: 10) {
                        Avatar(url: nil, name: store.login ?? "?", size: 28)
                        labeled(store.login.map { "@\($0)" } ?? "Not signed in", "Signed in with gh · token kept in memory")
                    }
                }
            }
        }
        .formStyle(.grouped)
        .scrollContentBackground(.hidden)
        .onAppear(perform: refreshAccess)
        // Coming back from System Settings makes the popover key again.
        .onReceive(NotificationCenter.default.publisher(for: NSWindow.didBecomeKeyNotification)) { _ in refreshAccess() }
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in refreshAccess() }
    }

    @ViewBuilder private var accessRow: some View {
        if let access {
            LabeledContent {
                switch access {
                case .allowed, .unavailable:
                    EmptyView()
                case .notDetermined:
                    Button("Allow…") { NotificationManager.shared.requestAccess { self.access = $0 } }
                        .buttonStyle(.borderedProminent)
                case .quiet, .bannersOff, .denied:
                    Button("Open Notification Settings") { NotificationManager.shared.openSystemSettings() }
                        .buttonStyle(.borderedProminent)
                }
            } label: {
                HStack(alignment: .top, spacing: 10) {
                    Image(systemName: access == .allowed ? "checkmark.circle.fill" : "exclamationmark.triangle.fill")
                        .font(.system(size: 16))
                        .foregroundStyle(access == .allowed ? Color.green : Color.orange)
                    labeled(access.title, access.detail)
                }
            }
        } else {
            LabeledContent("macOS permission") { ProgressView().controlSize(.small) }
        }
    }

    private func refreshAccess() {
        NotificationManager.shared.checkAccess { self.access = $0 }
    }

    private func labeled(_ title: String, _ subtitle: String) -> some View {
        VStack(alignment: .leading, spacing: 1) {
            Text(title)
            Text(subtitle).font(.system(size: 11.5)).foregroundStyle(.secondary)
        }
    }

    private func segmented(_ title: String, _ value: Binding<String>, _ options: [(String, String)]) -> some View {
        Picker(title, selection: value) {
            ForEach(options, id: \.0) { Text($0.1).tag($0.0) }
        }
        .pickerStyle(.segmented)
    }

    private func setLaunchAtLogin(_ on: Bool) {
        do {
            if on { try SMAppService.mainApp.register() } else { try SMAppService.mainApp.unregister() }
            launchError = nil
        } catch {
            launchError = "Could not change login item: \(error.localizedDescription) (install the app in ~/Applications first)."
        }
        launchAtLogin = SMAppService.mainApp.status == .enabled
    }
}
