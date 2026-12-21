import AppKit
import SwiftUI

// MARK: - Liquid Glass with a material fallback before macOS 26

extension View {
    @ViewBuilder
    func glassCapsule(interactive: Bool = false) -> some View {
        if #available(macOS 26, *) {
            self.glassEffect(interactive ? .regular.interactive() : .regular, in: .capsule)
        } else {
            self.background(.regularMaterial, in: Capsule())
                .overlay(Capsule().strokeBorder(Color.primary.opacity(0.08), lineWidth: 0.5))
        }
    }

    @ViewBuilder
    func glassCircle(interactive: Bool = true) -> some View {
        if #available(macOS 26, *) {
            self.glassEffect(interactive ? .regular.interactive() : .regular, in: .circle)
        } else {
            self.background(.regularMaterial, in: Circle())
                .overlay(Circle().strokeBorder(Color.primary.opacity(0.08), lineWidth: 0.5))
        }
    }

    @ViewBuilder
    func glassRounded(_ radius: CGFloat, tint: Color? = nil) -> some View {
        if #available(macOS 26, *) {
            self.glassEffect(tint.map { .regular.tint($0.opacity(0.25)) } ?? .regular,
                             in: .rect(cornerRadius: radius))
        } else {
            self.background((tint ?? .clear).opacity(0.15), in: RoundedRectangle(cornerRadius: radius))
                .background(.regularMaterial, in: RoundedRectangle(cornerRadius: radius))
        }
    }
}

/// Round glass icon button used in the header.
struct GlassIconButton: View {
    let systemImage: String
    let help: String
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: systemImage)
                .font(.system(size: 13, weight: .semibold))
                .frame(width: 30, height: 30)
                .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .glassCircle()
        .help(help)
        .accessibilityLabel(help)
    }
}

// MARK: - Avatars and chips

struct Avatar: View {
    let url: URL?
    let name: String
    var size: CGFloat = 32
    /// Organizations and repos get rounded squares, people get circles (as on GitHub).
    var square = false

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: square ? size * 0.26 : size / 2, style: .continuous)
        AsyncImage(url: url.map(sized)) { phase in
            if let image = phase.image {
                image.resizable().scaledToFill()
            } else {
                ZStack {
                    Self.color(for: name)
                    Text(initials).font(.system(size: size * 0.38, weight: .semibold)).foregroundStyle(.white)
                }
            }
        }
        .frame(width: size, height: size)
        .clipShape(shape)
        .overlay(shape.strokeBorder(Color.primary.opacity(0.1), lineWidth: 0.5))
    }

    private var initials: String {
        let parts = name.split(whereSeparator: { $0 == "-" || $0 == "_" || $0 == " " || $0 == "." })
        let letters = parts.count >= 2 ? [parts[0].first, parts[1].first] : [name.first, name.dropFirst().first]
        return String(letters.compactMap { $0 }).uppercased()
    }

    private func sized(_ u: URL) -> URL {
        guard var c = URLComponents(url: u, resolvingAgainstBaseURL: false) else { return u }
        c.queryItems = (c.queryItems ?? []).filter { $0.name != "s" } + [URLQueryItem(name: "s", value: "\(Int(size * 2))")]
        return c.url ?? u
    }

    static func color(for name: String) -> Color {
        let palette: [Color] = [.red, .orange, .green, .teal, .indigo, .pink, .purple, .blue]
        let sum = name.unicodeScalars.reduce(0) { $0 + Int($1.value) }
        return palette[sum % palette.count]
    }
}

/// Small coloured circle with a symbol, pinned to an avatar's corner.
struct CornerBadge: View {
    let systemImage: String
    let color: Color
    var size: CGFloat = 16

    var body: some View {
        Image(systemName: systemImage)
            .font(.system(size: size * 0.52, weight: .bold))
            .foregroundStyle(.white)
            .frame(width: size, height: size)
            .background(color, in: Circle())
            .overlay(Circle().stroke(Color(nsColor: .windowBackgroundColor), lineWidth: 1.5))
    }
}

struct Chip: View {
    let text: String
    let color: Color
    var systemImage: String?
    var spinning = false

    var body: some View {
        HStack(spacing: 3) {
            if spinning {
                ProgressView().controlSize(.mini).scaleEffect(0.65).frame(width: 10, height: 10)
            } else if let systemImage {
                Image(systemName: systemImage)
            }
            Text(text)
        }
        .font(.system(size: 11.5, weight: .semibold))
        .lineLimit(1)
        .padding(.horizontal, 7)
        .padding(.vertical, 2)
        .foregroundStyle(color)
        .background(color.opacity(0.14), in: Capsule())
    }
}

struct CountPill: View {
    let count: Int
    var highlighted = false

    var body: some View {
        Text("\(count)")
            .font(.system(size: 11, weight: .bold))
            .monospacedDigit()
            .padding(.horizontal, 5)
            .frame(minWidth: 19, minHeight: 18)
            .foregroundStyle(highlighted ? Color.white : Color.secondary)
            .background(Capsule().fill(highlighted ? Color.accentColor : Color.primary.opacity(0.1)))
    }
}

// MARK: - Rows

/// Row container: hover and selection highlight, click action, and glass quick actions on hover.
struct HoverRow<Content: View, Actions: View>: View {
    @AppStorage(Prefs.densityKey) private var density = RowDensity.comfortable.rawValue
    let isSelected: Bool
    var isNew = false
    let action: () -> Void
    @ViewBuilder let content: () -> Content
    @ViewBuilder let actions: () -> Actions
    @State private var hovering = false

    var body: some View {
        let compact = density == RowDensity.compact.rawValue
        Button(action: action) {
            content()
                .padding(.leading, 12)
                .padding(.trailing, 12)
                .padding(.vertical, compact ? 6 : 9)
                .frame(maxWidth: .infinity, alignment: .leading)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .background(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .fill(isSelected ? Color.accentColor.opacity(0.16) : hovering ? Color.primary.opacity(0.06) : .clear)
        )
        .overlay(alignment: .leading) {
            if isNew {
                Circle().fill(Color.accentColor).frame(width: 7, height: 7)
                    .padding(.leading, 2)
                    .padding(.top, compact ? 0 : 14)
                    .frame(maxHeight: .infinity, alignment: compact ? .center : .top)
                    .accessibilityLabel("New")
            }
        }
        .overlay(alignment: .trailing) {
            if hovering || isSelected {
                HStack(spacing: 0) { actions() }
                    .buttonStyle(QuickActionStyle())
                    .labelStyle(.iconOnly)
                    .padding(2)
                    .glassCapsule()
                    .padding(.trailing, 8)
                    .transition(.scale(scale: 0.9).combined(with: .opacity))
            }
        }
        .padding(.horizontal, 6)
        .onHover { h in
            guard !Demo.showcase else { return } // the pointer shouldn't light up rows in screenshots
            withAnimation(.easeOut(duration: 0.12)) { hovering = h }
        }
    }
}

struct QuickAction: View {
    let title: String
    let systemImage: String
    var help: String?
    let action: () -> Void

    var body: some View {
        Button(action: action) { Label(title, systemImage: systemImage) }
            .help(help ?? title)
            .accessibilityLabel(title)
    }
}

struct QuickActionStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        QuickActionBody(configuration: configuration)
    }

    private struct QuickActionBody: View {
        let configuration: ButtonStyleConfiguration
        @State private var hovering = false

        var body: some View {
            configuration.label
                .font(.system(size: 12.5, weight: .semibold))
                .frame(width: 28, height: 28)
                .foregroundStyle(hovering ? Color.accentColor : Color.primary)
                .background(Circle().fill(Color.primary.opacity(hovering ? 0.08 : 0)))
                .contentShape(Circle())
                .scaleEffect(configuration.isPressed ? 0.92 : 1)
                .onHover { hovering = $0 }
        }
    }
}

/// Title line shared by all rows: title on the left, relative time on the right.
struct RowTitle: View {
    @AppStorage(Prefs.densityKey) private var density = RowDensity.comfortable.rawValue
    let title: String
    let date: Date

    var body: some View {
        let compact = density == RowDensity.compact.rawValue
        HStack(alignment: .firstTextBaseline, spacing: 10) {
            Text(title)
                .font(.system(size: compact ? 13.5 : 14, weight: compact ? .medium : .semibold))
                .lineLimit(compact ? 1 : 2)
                .multilineTextAlignment(.leading)
                .frame(maxWidth: .infinity, alignment: .leading)
            Text(date.shortAgo)
                .font(.system(size: 12))
                .monospacedDigit()
                .foregroundStyle(.tertiary)
        }
    }
}

struct RowMeta: View {
    @AppStorage(Prefs.densityKey) private var density = RowDensity.comfortable.rawValue
    let text: Text

    var body: some View {
        text
            .font(.system(size: density == RowDensity.compact.rawValue ? 12 : 12.5))
            .foregroundStyle(.secondary)
            .lineLimit(1)
    }
}

// MARK: - Headers, empty state, toast

struct GroupHeader<Trailing: View>: View {
    let title: String
    @ViewBuilder var trailing: () -> Trailing

    var body: some View {
        HStack {
            Text(title).font(.system(size: 12.5, weight: .semibold)).foregroundStyle(.secondary)
            Spacer()
            trailing()
        }
        .padding(.leading, 20)
        .padding(.trailing, 12)
        .padding(.top, 10)
        .padding(.bottom, 2)
        .frame(minHeight: 30)
    }
}

extension GroupHeader where Trailing == EmptyView {
    init(title: String) {
        self.init(title: title) { EmptyView() }
    }
}

/// Two-step "Mark all read": the PUT marks every unread thread read on GitHub (hidden CI/subscribed
/// ones too) and can't be undone, so one stray click must not do it.
struct MarkAllReadButton: View {
    @EnvironmentObject var store: AppStore
    @State private var confirm = false

    var body: some View {
        Button {
            if confirm {
                confirm = false
                store.markAllRead()
            } else {
                confirm = true
            }
        } label: {
            Text(confirm ? "Mark \(store.allUnreadCount) read on GitHub?" : "Mark all read")
                .font(.system(size: 12.5, weight: .semibold))
                .foregroundStyle(confirm ? Color.white : Color.accentColor)
                .padding(.horizontal, 9)
                .padding(.vertical, 3)
                .background(Capsule().fill(confirm ? Color.red : Color.clear))
                .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .disabled(store.allUnreadCount == 0)
        .help("Marks every unread thread read on GitHub, including hidden CI/subscribed ones")
        .task(id: confirm) {
            guard confirm else { return }
            try? await Task.sleep(nanoseconds: 4_000_000_000)
            confirm = false
        }
    }
}

struct EmptyState: View {
    let icon: String
    let title: String
    var subtitle: String?
    var actionTitle: String?
    var action: (() -> Void)?

    var body: some View {
        VStack(spacing: 6) {
            Image(systemName: icon)
                .font(.system(size: 36, weight: .light))
                .foregroundStyle(.tertiary)
                .padding(.bottom, 6)
            Text(title).font(.system(size: 15, weight: .semibold))
            if let subtitle {
                Text(subtitle).font(.system(size: 12.5)).foregroundStyle(.secondary).multilineTextAlignment(.center)
            }
            if let actionTitle, let action {
                Button(actionTitle, action: action).buttonStyle(.borderedProminent).controlSize(.small).padding(.top, 6)
            }
        }
        .padding(.horizontal, 28)
        .padding(.vertical, 60)
        .frame(maxWidth: .infinity)
    }
}

struct ToastView: View {
    @EnvironmentObject var store: AppStore
    let toast: Toast

    var body: some View {
        HStack(spacing: 10) {
            Text(toast.message).font(.system(size: 12.5, weight: .medium)).lineLimit(1)
            if toast.undo != nil {
                Button("Undo") { withAnimation { store.runUndo() } }
                    .buttonStyle(.plain)
                    .font(.system(size: 12.5, weight: .semibold))
                    .foregroundStyle(Color.accentColor)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 4)
                    .background(Capsule().fill(Color.primary.opacity(0.08)))
            }
        }
        .padding(.leading, 14)
        .padding(.trailing, toast.undo == nil ? 14 : 5)
        .padding(.vertical, 5)
        .frame(minHeight: 32)
        .glassCapsule()
    }
}

// MARK: - Keyboard

/// Local key monitor for the popover window. `onKeyPress` needs macOS 14 and skips keys a focused
/// text field already handles, so the list navigation goes through NSEvent instead.
final class KeyMonitor: ObservableObject {
    private var token: Any?

    func start(_ handler: @escaping (NSEvent) -> Bool) {
        stop()
        token = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { event in
            handler(event) ? nil : event
        }
    }

    func stop() {
        if let token { NSEvent.removeMonitor(token) }
        token = nil
    }

    deinit { stop() }
}

// MARK: - Notification type styling

extension GHNotification {
    var typeColor: Color {
        switch subject.type {
        case "PullRequest", "Issue": return .green
        case "Discussion": return .blue
        case "CheckSuite": return .orange
        case "RepositoryVulnerabilityAlert", "RepositoryDependabotAlertsThread": return .red
        default: return .gray
        }
    }

    var ownerName: String { String(repository.fullName.split(separator: "/").first ?? "") }
}
