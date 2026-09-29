import SwiftUI
import NotchCore

// Building blocks for the sidebar Settings window: a page title, titled sections of rounded
// cards, and rows with an icon, a title, a subtitle and a trailing control.

struct SettingsPage<Content: View>: View {
    var title: String
    var subtitle: String
    @ViewBuilder var content: Content
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                VStack(alignment: .leading, spacing: 3) {
                    Text(loc(title)).font(.system(size: 28, weight: .bold)).tracking(-0.4)
                    Text(loc(subtitle)).font(.system(size: 13)).foregroundStyle(.secondary)
                }
                content
            }.padding(.horizontal, 28).padding(.top, 34).padding(.bottom, 26).frame(maxWidth: 720, alignment: .leading)
        }
    }
}

struct SettingsSection<Content: View>: View {
    var title: String
    var footer: String? = nil
    @ViewBuilder var content: Content
    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(loc(title)).font(.system(size: 12, weight: .semibold)).foregroundStyle(.secondary).padding(.horizontal, 6)
            VStack(spacing: 0) { content }
                .background(LinearGradient(colors: [.white.opacity(0.075), .white.opacity(0.04)], startPoint: .top, endPoint: .bottom), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(LinearGradient(colors: [.white.opacity(0.14), .white.opacity(0.04)], startPoint: .top, endPoint: .bottom), lineWidth: 0.6))
            if let footer { Text(loc(footer)).font(.system(size: 11)).foregroundStyle(.secondary).padding(.horizontal, 4) }
        }
    }
}

struct SettingsRow<Trailing: View>: View {
    var symbol: String
    var title: String
    var subtitle: String? = nil
    var divider = true
    @ViewBuilder var trailing: Trailing
    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 14) {
                SettingsIcon(symbol: symbol)
                VStack(alignment: .leading, spacing: 2) {
                    Text(loc(title)).font(.system(size: 13, weight: .medium))
                    if let subtitle { Text(loc(subtitle)).font(.system(size: 11)).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true) }
                }
                Spacer(minLength: 16)
                trailing
            }.padding(.horizontal, 16).padding(.vertical, 10)
            if divider { Divider().opacity(0.3).padding(.leading, 56) }
        }
    }
}

/// Segmented control with an accent pill on the selected option.
struct PillPicker<Value: Hashable>: View {
    @Binding var selection: Value
    var options: [(Value, String)]
    @Namespace private var pill
    var body: some View {
        HStack(spacing: 2) {
            ForEach(options.indices, id: \.self) { index in
                let (value, title) = options[index]
                Button { withAnimation(.snappy(duration: 0.28)) { selection = value } } label: {
                    Text(loc(title)).font(.system(size: 12, weight: .semibold)).lineLimit(1)
                        .padding(.horizontal, 14).padding(.vertical, 6).frame(minWidth: 56)
                        .foregroundStyle(selection == value ? Theme.onAccent : .white.opacity(0.75))
                        .background {
                            if selection == value { Capsule().fill(LinearGradient(colors: [Theme.accent, Theme.accent.opacity(0.82)], startPoint: .top, endPoint: .bottom)).shadow(color: Theme.accent.opacity(0.35), radius: 6, y: 1).matchedGeometryEffect(id: "pill", in: pill) }
                        }
                        .contentShape(Capsule())
                }.buttonStyle(.plain)
            }
        }.padding(3).background(.white.opacity(0.06), in: Capsule()).overlay(Capsule().strokeBorder(Theme.hairline, lineWidth: 0.5)).fixedSize()
    }
}

/// Accent-tinted switch used for every on/off row.
struct SettingsSwitch: View {
    @Binding var isOn: Bool
    var body: some View { Toggle("", isOn: $isOn).toggleStyle(.switch).tint(Theme.accent).labelsHidden() }
}

/// Small capsule action button for rows ("Export…", "Reset Defaults").
struct SettingsButton: View {
    var title: String
    var prominent = false
    var action: () -> Void
    var body: some View {
        Button(action: action) {
            Text(loc(title)).font(.system(size: 12, weight: .semibold)).lineLimit(1).fixedSize().padding(.horizontal, 12).padding(.vertical, 5)
                .foregroundStyle(prominent ? Theme.onAccent : .white.opacity(0.9))
                .background(prominent ? AnyShapeStyle(Theme.accent) : AnyShapeStyle(.white.opacity(0.1)), in: Capsule())
                .overlay(Capsule().strokeBorder(prominent ? .clear : Theme.hairline, lineWidth: 0.5))
        }.buttonStyle(.pressable)
    }
}

/// Five accent swatches plus a color-wheel swatch for any color; the chosen one carries a ring and a check.
struct AccentPicker: View {
    @Binding var accent: String?
    @Binding var custom: String?
    private var choice: AccentPalette { AccentPalette(preference: accent) }
    private var isCustom: Bool { accent == "custom" && custom != nil }
    var body: some View {
        HStack(spacing: 10) {
            ForEach(AccentPalette.allCases) { palette in
                let selected = !isCustom && choice == palette
                Button { withAnimation(.snappy(duration: 0.25)) { accent = palette == .mint ? nil : palette.rawValue } } label: {
                    Circle().fill(palette.color).frame(width: 22, height: 22)
                        .overlay { if selected { Image(systemName: "checkmark").font(.system(size: 10, weight: .bold)).foregroundStyle(palette.onColor) } }
                        .padding(3)
                        .overlay(Circle().strokeBorder(selected ? palette.color.opacity(0.6) : .clear, lineWidth: 1.5))
                }.buttonStyle(.plain).help(palette.title).accessibilityLabel(palette.title)
                    .accessibilityAddTraits(selected ? .isSelected : [])
            }
            Button { pickCustom() } label: {
                Circle().fill(AngularGradient(colors: [.red, .yellow, .green, .cyan, .blue, .purple, .red], center: .center))
                    .frame(width: 22, height: 22)
                    .overlay {
                        if isCustom, let hex = custom, let color = Theme.customAccent(hex: hex) {
                            Circle().fill(color.accent).padding(4)
                            Image(systemName: "checkmark").font(.system(size: 9, weight: .bold)).foregroundStyle(color.ink)
                        }
                    }
                    .padding(3)
                    .overlay(Circle().strokeBorder(isCustom ? Color.white.opacity(0.6) : .clear, lineWidth: 1.5))
            }.buttonStyle(.plain).help(loc("Custom color…")).accessibilityLabel(loc("Custom color…"))
                .accessibilityAddTraits(isCustom ? .isSelected : [])
        }
    }
    /// Opens the system color panel on its wheel and follows it while it stays open.
    private func pickCustom() {
        let start = custom.flatMap { UInt32($0, radix: 16) }.map { NSColor(srgbRed: CGFloat(($0 >> 16) & 0xFF) / 255, green: CGFloat(($0 >> 8) & 0xFF) / 255, blue: CGFloat($0 & 0xFF) / 255, alpha: 1) } ?? NSColor(Theme.accent)
        AccentColorPanel.shared.show(start: start) { color in
            custom = Theme.hex(color); accent = "custom"
        }
    }
}

/// The system color panel, set to its color wheel, feeding the accent. Changes are coalesced so dragging around the
/// wheel doesn't rebuild every view on each pixel.
@MainActor final class AccentColorPanel: NSObject {
    static let shared = AccentColorPanel()
    private var onChange: ((NSColor) -> Void)?
    private var pending: DispatchWorkItem?
    func show(start: NSColor, onChange: @escaping (NSColor) -> Void) {
        self.onChange = onChange
        let panel = NSColorPanel.shared
        panel.setTarget(nil); panel.setAction(nil)
        panel.mode = .wheel; panel.showsAlpha = false; panel.isContinuous = true
        panel.color = start
        panel.setTarget(self); panel.setAction(#selector(changed(_:)))
        panel.makeKeyAndOrderFront(nil)
    }
    @objc private func changed(_ panel: NSColorPanel) {
        pending?.cancel()
        let color = panel.color
        let work = DispatchWorkItem { [weak self] in MainActor.assumeIsolated { self?.onChange?(color) } }
        pending = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.12, execute: work)
    }
}

/// The colored rounded-square icon System Settings puts beside every row.
struct SettingsIcon: View {
    let symbol: String
    var tint: Color? = nil
    var size: CGFloat = 24
    var body: some View {
        Image(systemName: symbol).font(.system(size: size * 0.5, weight: .semibold)).foregroundStyle(.white)
            .frame(width: size, height: size)
            .background(LinearGradient(colors: [(tint ?? Self.color(for: symbol)).opacity(0.95), (tint ?? Self.color(for: symbol)).opacity(0.75)], startPoint: .top, endPoint: .bottom),
                        in: RoundedRectangle(cornerRadius: size * 0.26, style: .continuous))
    }
    /// A stable system color per symbol, so the same setting always wears the same color.
    static func color(for symbol: String) -> Color {
        let palette: [Color] = [.blue, .green, .orange, .red, .purple, .pink, .teal, .indigo, Color(white: 0.5)]
        return palette[symbol.unicodeScalars.reduce(0) { ($0 &* 31 &+ Int($1.value)) % 997 } % palette.count]
    }
}

/// Real macOS vibrancy behind the Settings sidebar.
struct SidebarMaterial: NSViewRepresentable {
    func makeNSView(context: Context) -> NSVisualEffectView {
        let view = NSVisualEffectView()
        view.material = .sidebar; view.blendingMode = .behindWindow; view.state = .active
        return view
    }
    func updateNSView(_ view: NSVisualEffectView, context: Context) {}
}
