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
                Text(peek.title).font(.system(size: 12, weight: .semibold, design: .rounded)).lineLimit(1).layoutPriority(1)
                if !peek.subtitle.isEmpty {
                    Text(peek.subtitle).font(.system(size: 11)).foregroundStyle(.secondary).lineLimit(1)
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
    private func color(_ peek: Peek) -> Color { peek.accent ? Theme.accent : peek.tint.map { Color(nsColor: $0) } ?? .secondary }
    @ViewBuilder private func leading(_ peek: Peek) -> some View {
        if peek.kind == .media, let art = media.artwork {
            Image(nsImage: art).resizable().scaledToFill().frame(width: 19, height: 19)
                .clipShape(RoundedRectangle(cornerRadius: 5, style: .continuous))
        } else {
            Image(systemName: peek.symbol).font(.system(size: 10, weight: .semibold)).foregroundStyle(color(peek))
                .frame(width: 19, height: 19).background(color(peek).opacity(0.16), in: Circle())
        }
    }
    @ViewBuilder private func trailing(_ peek: Peek) -> some View {
        switch peek.kind {
        case .media:
            Image(systemName: "waveform").font(.system(size: 11, weight: .semibold)).foregroundStyle(color(peek))
                .symbolEffect(.variableColor.iterative, options: .repeating, isActive: media.playing && !reduceMotion)
        case .charging:
            if let level = store.system.battery { Text("\(level)%").font(Theme.numerals(12)).foregroundStyle(color(peek)) }
        default:
            EmptyView()
        }
    }
}
