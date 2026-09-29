import SwiftUI
import AppKit
import NotchCore

/// One peek: what happened, in two short lines, with a symbol (or the album art for media).
struct Peek: Identifiable, Equatable {
    let id = UUID()
    var kind: PeekKind
    var title: String
    var subtitle: String
    var symbol: String
    var tint: NSColor?
    /// Tint with the chosen accent instead of `tint`.
    var accent = false
    /// A battery level to draw as a small gauge in place of the symbol (battery peeks).
    var level: Int? = nil
    /// 0...1 for the volume and brightness HUD, drawn as a slim bar.
    var hud: Double? = nil
    /// The sending app's icon (notification peeks).
    var icon: NSImage? = nil
}

/// A battery outline filled to its level, drawn from shapes so it takes any tint (on macOS 27 the
/// battery SF Symbols draw white at this size whatever the foreground style).
struct BatteryGlyph: View {
    let level: Int
    var body: some View {
        HStack(spacing: 0.5) {
            ZStack(alignment: .leading) {
                RoundedRectangle(cornerRadius: 2, style: .continuous).strokeBorder(lineWidth: 1)
                RoundedRectangle(cornerRadius: 1, style: .continuous)
                    .frame(width: max(1.5, 8 * CGFloat(min(100, max(0, level))) / 100)).padding(1.5)
            }.frame(width: 11, height: 6.5)
            RoundedRectangle(cornerRadius: 0.5).frame(width: 1, height: 2.5)
        }
    }
}

/// The single slim line that swells out below the camera for a moment: artwork or a tinted symbol, the
/// title with its detail beside it, and a small trailing cue (live bars for music, the level for charging).
/// Click to open that module.
struct PeekCard: View {
    @ObservedObject var store: Store
    @ObservedObject var media: MediaService
    @Environment(\.notchReduceMotion) private var reduceMotion
    var body: some View {
        if let peek = store.peek {
            HStack(spacing: 7) {
                leading(peek)
                // Title keeps priority; the detail gives way first when space runs out.
                Text(shown(peek.title, peek)).font(.system(size: 12, weight: .semibold)).lineLimit(1).layoutPriority(1)
                if !peek.subtitle.isEmpty {
                    Text(shown(peek.subtitle, peek)).font(.system(size: 11)).foregroundStyle(.secondary).lineLimit(1)
                }
                Spacer(minLength: 4)
                trailing(peek)
            }
            .padding(.leading, 13).padding(.trailing, 15).padding(.bottom, 3)
            .contentShape(Rectangle())
            .onTapGesture { store.openPeek() }
            .accessibilityElement(children: .combine)
            .accessibilityAddTraits(.isButton)
            .id(peek.id)
        }
    }
    /// Fixed phrases are translated; a track, device or project name is shown as it is.
    private func shown(_ text: String, _ peek: Peek) -> String { [.media, .notification].contains(peek.kind) ? text : loc(text) }
    /// Tints resolve to fixed sRGB first: some symbols (the battery family) ignore a dynamic system color.
    private func color(_ peek: Peek) -> Color {
        if peek.accent { return Theme.accent }
        guard let tint = peek.tint?.usingColorSpace(.sRGB) else { return .secondary }
        return Color(red: tint.redComponent, green: tint.greenComponent, blue: tint.blueComponent)
    }
    @ViewBuilder private func leading(_ peek: Peek) -> some View {
        if peek.kind == .notification, let icon = peek.icon {
            Image(nsImage: icon).resizable().scaledToFit().frame(width: 19, height: 19)
        } else if peek.kind == .media, let art = media.artwork {
            Image(nsImage: art).resizable().scaledToFill().frame(width: 19, height: 19)
                .clipShape(RoundedRectangle(cornerRadius: 5, style: .continuous))
        } else {
            ZStack {
                RoundedRectangle(cornerRadius: 6, style: .continuous).fill(color(peek).opacity(0.2))
                Group {
                    if let level = peek.level { BatteryGlyph(level: level) }
                    else { Image(systemName: peek.symbol).font(.system(size: 10, weight: .semibold)) }
                }.foregroundStyle(color(peek))
            }.frame(width: 19, height: 19)
        }
    }
    @ViewBuilder private func trailing(_ peek: Peek) -> some View {
        switch peek.kind {
        case .media:
            Image(systemName: "waveform").font(.system(size: 11, weight: .semibold)).foregroundStyle(color(peek))
                .symbolEffect(.variableColor.iterative, options: .repeating, isActive: media.playing && !reduceMotion)
        case .charging:
            if let level = store.system.battery { Text("\(level)%").font(Theme.numerals(12)).foregroundStyle(color(peek)).contentTransition(.numericText()) }
        case .hud:
            if let level = peek.hud {
                ZStack(alignment: .leading) {
                    Capsule().fill(.white.opacity(0.18))
                    Capsule().fill(Theme.accent).frame(width: max(4, 54 * level))
                        .notchAnimation(.snappy(duration: 0.18), value: level)
                }.frame(width: 54, height: 5)
            }
        default:
            EmptyView()
        }
    }
}
