import SwiftUI
import NotchCore

/// A miniature screen for drawing a snap zone: drag out a rectangle, name it, add it. Zones snap to a 5% grid.
struct SnapZoneEditor: View {
    @ObservedObject var store: Store
    @State private var dragStart: CGPoint?
    @State private var dragNow: CGPoint?
    @State private var draft: CustomSnapZone?
    @State private var name = ""
    @State private var padSize = CGSize(width: 360, height: 225)
    private var customs: [CustomSnapZone] { store.state.preferences.customSnapZones ?? [] }
    private var full: Bool { customs.count >= CustomSnapZone.limit }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            pad
            if let draft {
                HStack(spacing: 8) {
                    TextField(loc("Zone name"), text: $name).textFieldStyle(.plain).padding(.horizontal, 12).padding(.vertical, 6)
                        .background(.white.opacity(0.08), in: Capsule()).frame(maxWidth: 220).onSubmit { add(draft) }
                    SettingsButton(title: "Add Zone", prominent: true) { add(draft) }
                    SettingsButton(title: "Discard") { self.draft = nil }
                }
            } else {
                Text(full ? loc("You can keep up to %d custom zones. Delete one to draw another.", CustomSnapZone.limit) : loc("Drag on the screen to draw a zone."))
                    .font(.system(size: 11)).foregroundStyle(.secondary)
            }
        }.padding(16)
    }

    private var pad: some View {
        GeometryReader { geo in
            let size = geo.size
            ZStack(alignment: .topLeading) {
                RoundedRectangle(cornerRadius: 10).fill(.black.opacity(0.5))
                // The menu bar, so it is clear the zones cover the usable area below it.
                RoundedRectangle(cornerRadius: 3).fill(.white.opacity(0.07)).frame(height: 8).padding(.horizontal, 6).padding(.top, 5)
                ForEach(customs.filter(\.isValid)) { zone in zoneShape(zone.rect, size: size, fill: .white.opacity(0.12), label: zone.displayName) }
                if let live = liveZone { zoneShape(live.rect, size: size, fill: Theme.accent.opacity(0.35), border: Theme.accent, label: nil) }
                else if let draft { zoneShape(draft.rect, size: size, fill: Theme.accent.opacity(0.35), border: Theme.accent, label: nil) }
            }
            .contentShape(Rectangle())
            .gesture(DragGesture(minimumDistance: 0)
                .onChanged { value in
                    guard !full else { return }
                    padSize = size
                    if dragStart == nil { dragStart = value.startLocation; draft = nil }
                    dragNow = value.location
                }
                .onEnded { value in
                    defer { dragStart = nil; dragNow = nil }
                    guard !full, let start = dragStart, let zone = zone(from: start, to: value.location, size: size) else { return }
                    draft = zone
                    if name.isEmpty { name = loc("Custom %d", customs.count + 1) }
                })
            .overlay { if customs.isEmpty && draft == nil && liveZone == nil {
                Text("Drag on the screen to draw a zone.").font(.system(size: 11)).foregroundStyle(.tertiary)
            } }
            .opacity(full ? 0.55 : 1)
        }.aspectRatio(16.0 / 10.0, contentMode: .fit).frame(maxWidth: 360)
    }
    private var liveZone: CustomSnapZone? {
        guard let dragStart, let dragNow else { return nil }
        return zone(from: dragStart, to: dragNow, size: padSize)
    }
    private func zone(from a: CGPoint, to b: CGPoint, size s: CGSize) -> CustomSnapZone? {
        return CustomSnapZone.drawn(from: (a.x / max(1, s.width), a.y / max(1, s.height)), to: (b.x / max(1, s.width), b.y / max(1, s.height)), name: name)
    }
    private func zoneShape(_ rect: CGRect, size: CGSize, fill: Color, border: Color = .white.opacity(0.35), label: String?) -> some View {
        ZStack {
            RoundedRectangle(cornerRadius: 4).fill(fill)
            RoundedRectangle(cornerRadius: 4).strokeBorder(border, lineWidth: 1)
            if let label { Text(label).font(.system(size: 9, weight: .semibold)).foregroundStyle(.secondary).lineLimit(1).padding(2) }
        }
        .frame(width: size.width * rect.width, height: size.height * rect.height)
        .offset(x: size.width * rect.minX, y: size.height * rect.minY)
    }
    private func add(_ zone: CustomSnapZone) {
        guard !full else { return }
        var named = zone; named.name = name
        let ids = Set(store.snapZones.map(\.id))
        store.state.preferences.customSnapZones = customs + [named]
        store.state.preferences.snapZoneLayouts = Array(ids) + [named.zoneID]
        draft = nil; name = ""
    }
}
