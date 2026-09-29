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
            VStack(alignment: .leading, spacing: 22) {
                VStack(alignment: .leading, spacing: 3) {
                    Text(loc(title)).font(.system(size: 26, weight: .bold, design: .rounded))
                    Text(loc(subtitle)).font(.system(size: 13)).foregroundStyle(.secondary)
                }
                content
            }.padding(.horizontal, 28).padding(.vertical, 22).frame(maxWidth: 720, alignment: .leading)
        }
    }
}

struct SettingsSection<Content: View>: View {
    var title: String
    var footer: String? = nil
    @ViewBuilder var content: Content
    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(loc(title)).font(.system(size: 13, weight: .semibold))
            VStack(spacing: 0) { content }
                .background(.white.opacity(0.045), in: RoundedRectangle(cornerRadius: 14))
                .overlay(RoundedRectangle(cornerRadius: 14).strokeBorder(.white.opacity(0.06), lineWidth: 0.5))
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
                Image(systemName: symbol).font(.system(size: 14)).foregroundStyle(.secondary).frame(width: 22)
                VStack(alignment: .leading, spacing: 2) {
                    Text(loc(title)).font(.system(size: 13, weight: .medium))
                    if let subtitle { Text(loc(subtitle)).font(.system(size: 11)).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true) }
                }
                Spacer(minLength: 16)
                trailing
            }.padding(.horizontal, 16).padding(.vertical, 12)
            if divider { Divider().opacity(0.4).padding(.leading, 52) }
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
                Button { withAnimation(.spring(response: 0.25, dampingFraction: 0.85)) { selection = value } } label: {
                    Text(loc(title)).font(.system(size: 12, weight: .semibold)).lineLimit(1)
                        .padding(.horizontal, 14).padding(.vertical, 6).frame(minWidth: 56)
                        .foregroundStyle(selection == value ? Theme.onAccent : .white.opacity(0.75))
                        .background {
                            if selection == value { Capsule().fill(Theme.accent).matchedGeometryEffect(id: "pill", in: pill) }
                        }
                        .contentShape(Capsule())
                }.buttonStyle(.plain)
            }
        }.padding(3).background(.white.opacity(0.06), in: Capsule()).fixedSize()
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
        }.buttonStyle(.pressable)
    }
}

/// Five accent swatches; the chosen one carries a ring and a check in its own ink color.
struct AccentPicker: View {
    @Binding var selection: AccentPalette
    var body: some View {
        HStack(spacing: 10) {
            ForEach(AccentPalette.allCases) { palette in
                Button { withAnimation(.spring(response: 0.25, dampingFraction: 0.85)) { selection = palette } } label: {
                    Circle().fill(palette.color).frame(width: 22, height: 22)
                        .overlay { if selection == palette { Image(systemName: "checkmark").font(.system(size: 10, weight: .bold)).foregroundStyle(palette.onColor) } }
                        .padding(3)
                        .overlay(Circle().strokeBorder(selection == palette ? palette.color.opacity(0.6) : .clear, lineWidth: 1.5))
                }.buttonStyle(.plain).help(palette.title).accessibilityLabel(palette.title)
                    .accessibilityAddTraits(selection == palette ? .isSelected : [])
            }
        }
    }
}
