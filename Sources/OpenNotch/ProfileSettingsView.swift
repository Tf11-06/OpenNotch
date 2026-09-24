import SwiftUI
import NotchCore

struct ProfileSettingsView: View {
    @ObservedObject var store: Store
    @State private var newName = ""
    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Save a module layout for each part of your day.").font(.headline)
            HStack {
                TextField("New profile name", text: $newName).textFieldStyle(.roundedBorder).onSubmit(create)
                Button("Save current layout", action: create).disabled(newName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            }
            Toggle("Switch profiles on a daily schedule", isOn: $store.state.preferences.scheduledProfiles)
            Text("Manual profiles appear in the notch menu. Scheduled profiles take over at the chosen hour; when hours match, the later profile wins.").font(.caption).foregroundStyle(.secondary)
            ScrollView {
                VStack(spacing: 10) {
                    ForEach(store.state.preferences.profiles) { profile in
                        VStack(alignment: .leading, spacing: 9) {
                            HStack {
                                TextField("Profile name", text: name(profile.id)).textFieldStyle(.roundedBorder)
                                Picker("Start", selection: hour(profile.id)) {
                                    Text("Manual").tag(-1)
                                    ForEach(0..<24, id: \.self) { hour in Text(String(format: "%02d:00", hour)).tag(hour) }
                                }.frame(width: 150)
                            }
                            Text(profile.modules.map(\.title).joined(separator: " · ")).font(.caption).foregroundStyle(.secondary).lineLimit(2)
                            HStack {
                                Button("Use profile") { store.applyProfile(profile) }
                                Button("Replace with current modules") {
                                    if let index = index(profile.id) { store.state.preferences.profiles[index].modules = store.enabled }
                                }
                                Spacer()
                                Button {
                                    store.state.preferences.profiles.removeAll { $0.id == profile.id }
                                    if store.activeProfileID == profile.id { store.activeProfileID = nil; store.profileName = "Custom" }
                                } label: { Image(systemName: "trash") }.help("Delete profile")
                            }
                        }.padding(12).background(.quaternary, in: RoundedRectangle(cornerRadius: 10))
                    }
                }
            }
        }.padding(16)
    }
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
