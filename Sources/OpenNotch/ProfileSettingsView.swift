import SwiftUI
import NotchCore

struct ProfileSettingsView: View {
    @ObservedObject var store: Store
    @State private var newName = ""
    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            SettingsRow(symbol: "plus.rectangle.on.rectangle", title: "Save Current Layout", subtitle: "Name it to keep this set of modules as a profile") {
                HStack(spacing: 8) {
                    TextField("New profile name", text: $newName).textFieldStyle(.plain).onSubmit(create)
                        .padding(.horizontal, 10).padding(.vertical, 5).frame(width: 170).background(.white.opacity(0.08), in: Capsule())
                    SettingsButton(title: "Save", prominent: !trimmed.isEmpty, action: create).disabled(trimmed.isEmpty)
                }
            }
            SettingsRow(symbol: "clock", title: "Switch on a Daily Schedule", subtitle: "Scheduled profiles take over at their start hour; when hours match, the later profile wins", divider: !store.state.preferences.profiles.isEmpty) {
                SettingsSwitch(isOn: $store.state.preferences.scheduledProfiles)
            }
            ForEach(Array(store.state.preferences.profiles.enumerated()), id: \.element.id) { position, profile in
                VStack(alignment: .leading, spacing: 8) {
                    HStack(spacing: 10) {
                        Image(systemName: store.activeProfileID == profile.id ? "person.crop.circle.fill" : "person.crop.circle").font(.system(size: 16)).foregroundStyle(store.activeProfileID == profile.id ? Theme.accent : .secondary)
                        TextField("Profile name", text: name(profile.id)).textFieldStyle(.plain).font(.system(size: 13, weight: .semibold))
                            .padding(.horizontal, 10).padding(.vertical, 5).background(.white.opacity(0.08), in: Capsule())
                        Picker("", selection: hour(profile.id)) {
                            Text("Manual").tag(-1)
                            ForEach(0..<24, id: \.self) { hour in Text(String(format: "%02d:00", hour)).tag(hour) }
                        }.labelsHidden().frame(width: 100)
                        Button {
                            store.state.preferences.profiles.removeAll { $0.id == profile.id }
                            if store.activeProfileID == profile.id { store.activeProfileID = nil; store.profileName = "Custom" }
                        } label: { Image(systemName: "trash").font(.system(size: 11)).foregroundStyle(.secondary).frame(width: 24, height: 24).background(.white.opacity(0.08), in: Circle()) }
                            .buttonStyle(.pressable).help("Delete profile")
                    }
                    Text(profile.modules.map(\.title).joined(separator: " · ")).font(.system(size: 11)).foregroundStyle(.secondary).lineLimit(2)
                    HStack(spacing: 8) {
                        SettingsButton(title: "Use Profile") { store.applyProfile(profile) }
                        SettingsButton(title: "Replace with Current Modules") { if let index = index(profile.id) { store.state.preferences.profiles[index].modules = store.enabled } }
                    }
                }.padding(.horizontal, 16).padding(.vertical, 12)
                if position < store.state.preferences.profiles.count - 1 { Divider().opacity(0.3).padding(.leading, 16) }
            }
        }
    }
    private var trimmed: String { newName.trimmingCharacters(in: .whitespacesAndNewlines) }
    private func index(_ id: UUID) -> Int? { store.state.preferences.profiles.firstIndex { $0.id == id } }
    private func name(_ id: UUID) -> Binding<String> {
        Binding(get: { store.state.preferences.profiles.first { $0.id == id }?.name ?? "" }, set: { value in
            if let index = index(id) {
                store.state.preferences.profiles[index].name = value
                if store.activeProfileID == id { store.profileName = store.state.preferences.profiles[index].displayName }
            }
        })
    }
    private func hour(_ id: UUID) -> Binding<Int> {
        Binding(get: { store.state.preferences.profiles.first { $0.id == id }?.startHour ?? -1 }, set: { value in
            if let index = index(id) { store.state.preferences.profiles[index].startHour = value < 0 ? nil : value }
        })
    }
    private func create() {
        let title = newName.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !title.isEmpty else { return }
        store.state.preferences.profiles.append(Profile(name: title, modules: store.enabled)); newName = ""
    }
}
