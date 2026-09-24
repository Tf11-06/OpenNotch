import SwiftUI
import ServiceManagement
import AppKit
import NotchCore

struct SettingsView: View {
    @ObservedObject var store: Store
    @State private var tab = 0
    @State private var loginEnabled = SMAppService.mainApp.status == .enabled
    @State private var githubToken = ""
    @State private var openAIKey = ""
    @State private var status = ""
    init(store: Store, initialTab: Int = 0) {
        self.store = store
        _tab = State(initialValue: initialTab)
    }
    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Image(systemName: "rectangle.topthird.inset.filled").font(.system(size: 29))
                VStack(alignment: .leading, spacing: 4) { Text("OpenNotch").font(.title2.bold()); Text("Your notch. Your space. No subscription.").foregroundStyle(.secondary) }
                Spacer()
                Text("0.3.0 · Preview").font(.caption).foregroundStyle(.secondary)
            }.padding(22)
            TabView(selection: $tab) {
                general.tabItem { Label("General", systemImage: "gearshape") }.tag(0)
                modules.tabItem { Label("Modules", systemImage: "square.grid.2x2") }.tag(1)
                ProfileSettingsView(store: store).tabItem { Label("Profiles", systemImage: "person.crop.rectangle.stack") }.tag(4)
                connections.tabItem { Label("Connections", systemImage: "link") }.tag(2)
                privacy.tabItem { Label("Data", systemImage: "lock") }.tag(3)
            }.padding(.horizontal, 16).padding(.bottom, 12)
            if !status.isEmpty { Text(status).font(.caption).foregroundStyle(.secondary).padding(10) }
        }.frame(minWidth: 590, minHeight: 550)
    }
    private var general: some View {
        Form {
            Section("Notch") {
                Toggle("Open when hovering", isOn: $store.state.preferences.expandOnHover)
                Toggle("Show on all displays", isOn: $store.state.preferences.allDisplays)
                Toggle("Reduce animation", isOn: $store.state.preferences.reducedMotion)
                HStack { Text("Dashboard width"); Slider(value: $store.state.preferences.width, in: 760...1080, step: 10); Text("\(Int(store.state.preferences.width)) pt").monospacedDigit() }
                Text("Other modules open narrower. Use the diagonal arrows inside the notch for more reading and editing room.").font(.caption).foregroundStyle(.secondary)
                Picker("Open at launch", selection: $store.state.preferences.defaultModule) { ForEach(store.enabled) { Text($0.title).tag($0) } }
                Toggle("Launch at login", isOn: $loginEnabled).onChange(of: loginEnabled) { _, enabled in
                    do {
                        if enabled { try SMAppService.mainApp.register() } else { try SMAppService.mainApp.unregister() }
                        if SMAppService.mainApp.status == .requiresApproval { status = "Allow OpenNotch under System Settings → General → Login Items." }
                    } catch { status = error.localizedDescription; loginEnabled = SMAppService.mainApp.status == .enabled }
                }
                Text("Control–Option–Space opens the notch. Escape closes it. Command–1 through Command–9 switch modules while the notch has keyboard focus.").font(.caption).foregroundStyle(.secondary)
            }
            Section("Focus timer") {
                Stepper("Work: \(store.state.focus.workMinutes) minutes", value: $store.state.focus.workMinutes, in: 1...120)
                Stepper("Short break: \(store.state.focus.breakMinutes) minutes", value: $store.state.focus.breakMinutes, in: 1...60)
                Stepper("Long break: \(store.state.focus.longBreakMinutes) minutes", value: $store.state.focus.longBreakMinutes, in: 1...90)
                Text("New durations apply on the next reset or phase. Every fourth work session is followed by a long break.").font(.caption).foregroundStyle(.secondary)
                Toggle("Open notch when the timer finishes", isOn: Binding(get: { store.state.preferences.revealTimerCompletion ?? true }, set: { store.state.preferences.revealTimerCompletion = $0 }))
                Picker("Completion sound", selection: Binding(get: { store.state.preferences.timerSound ?? "Glass" }, set: { store.state.preferences.timerSound = $0 })) {
                    ForEach(["None", "Glass", "Ping", "Pop", "Submarine"], id: \.self) { Text($0) }
                }
            }
            Section("Dashboard launcher") {
                ForEach(0..<4, id: \.self) { slot in
                    HStack {
                        let id = store.state.preferences.launchers[slot]
                        let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: id)
                        Text("\(slot + 1). \(url?.deletingPathExtension().lastPathComponent ?? id)").lineLimit(1)
                        Spacer()
                        Button("Choose app…") { store.chooseLauncher(slot: slot) }
                    }
                }
                Button("Restore default apps") { store.state.preferences.launcherBundleIDs = nil }
            }
            Section("Daily wellbeing goals") {
                Stepper("Water: \(store.state.preferences.dailyWaterGoal) glasses", value: Binding(get: { store.state.preferences.dailyWaterGoal }, set: { store.state.preferences.waterGoal = $0 }), in: 1...30)
                Stepper("Movement: \(store.state.preferences.dailyBreakGoal) breaks", value: Binding(get: { store.state.preferences.dailyBreakGoal }, set: { store.state.preferences.breakGoal = $0 }), in: 1...30)
                Stepper("Mindful: \(store.state.preferences.dailyMindfulGoal) minutes", value: Binding(get: { store.state.preferences.dailyMindfulGoal }, set: { store.state.preferences.mindfulGoalMinutes = $0 }), in: 1...120)
            }
        }.formStyle(.grouped)
    }
    private var modules: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Choose what belongs in your notch.").font(.headline)
            ScrollView { VStack(spacing: 4) {
                ForEach(Module.allCases) { module in
                    HStack {
                        Toggle(isOn: Binding(get: { store.enabled.contains(module) }, set: { on in
                            if on { if !store.state.preferences.modules.contains(module) { store.state.preferences.modules.append(module) } }
                            else if store.state.preferences.modules.count > 1 {
                                store.state.preferences.modules.removeAll { $0 == module }
                                if store.selected == module { store.selected = store.enabled[0] }
                                if store.state.preferences.defaultModule == module { store.state.preferences.defaultModule = store.enabled[0] }
                            }
                            store.profileName = "Custom"; store.activeProfileID = nil
                        })) { Label(module.title, systemImage: module.symbol) }.toggleStyle(.checkbox)
                        Spacer()
                        if let index = store.state.preferences.modules.firstIndex(of: module) {
                            Text("\(index + 1)").font(.caption).foregroundStyle(.secondary)
                            Button { move(module, by: -1) } label: { Image(systemName: "chevron.up") }.disabled(index == 0).help("Move earlier")
                            Button { move(module, by: 1) } label: { Image(systemName: "chevron.down") }.disabled(index == store.state.preferences.modules.count - 1).help("Move later")
                        }
                    }.padding(.vertical, 5)
                }
            } }
            Text("Use the Profiles tab to save and schedule module layouts.").font(.caption).foregroundStyle(.secondary)
        }.padding(16)
    }
    private var connections: some View {
        Form {
            Section("Music") {
                Toggle("Enable media integration", isOn: $store.state.preferences.mediaEnabled)
                Picker("Player", selection: $store.state.preferences.mediaApp) { Text("Apple Music").tag("Music"); Text("Spotify").tag("Spotify") }
                Text("macOS asks for Automation access when the selected player is running. Spotify artwork loads from the player's artwork URL.").font(.caption).foregroundStyle(.secondary)
            }
            Section("Calendar and Reminders") {
                HStack { Button("Connect Calendar") { Task { await store.calendar.requestCalendar() } }; Button("Connect Reminders") { Task { await store.calendar.requestReminders() } } }
            }
            Section("Weather") {
                TextField("City", text: $store.state.preferences.city)
                Toggle("Use Fahrenheit", isOn: $store.state.preferences.fahrenheit)
                Text("Search and select the city in Weather to fetch a forecast. City searches go to Open-Meteo.").font(.caption).foregroundStyle(.secondary)
            }
            Section("GitHub") {
                TextField("Repository", text: $store.state.preferences.repository, prompt: Text("owner/repository"))
                SecureField("New token (optional)", text: $githubToken)
                HStack { Button("Save token") { saveKey("github", value: githubToken); githubToken = "" }; Button("Remove saved token") { saveKey("github", value: "") } }
                Text("Use a fine-grained token with read-only Pull requests access to selected repositories. Tokens are stored in macOS Keychain.").font(.caption).foregroundStyle(.secondary)
            }
            Section("Translation") {
                TextField("Ollama model", text: $store.state.preferences.ollamaModel)
                SecureField("New OpenAI API key (optional)", text: $openAIKey)
                HStack { Button("Save API key") { saveKey("openai", value: openAIKey); openAIKey = "" }; Button("Remove saved API key") { saveKey("openai", value: "") } }
                Text("Ollama is local and selected by default. OpenAI is optional and billed by your API account.").font(.caption).foregroundStyle(.secondary)
            }
        }.formStyle(.grouped)
    }
    private var privacy: some View {
        Form {
            Section("On this Mac") {
                Toggle("Track active app usage locally", isOn: $store.state.preferences.usageEnabled)
                Text("Notes, local tasks, file bookmarks, timers, health counters and today's app usage are stored in Application Support/OpenNotch/state.json. No analytics, subscription, account or background cloud sync.").font(.callout)
                Button("Show local data in Finder") {
                    store.flush()
                    let directory = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0].appendingPathComponent("OpenNotch")
                    NSWorkspace.shared.open(directory)
                }
                Button("Export local backup…") { store.exportBackup() }
                Text("Backups contain local notes, tasks, preferences and file bookmarks. Credentials and native Calendar/Reminders data are excluded.").font(.caption).foregroundStyle(.secondary)
            }
            Section("Permissions") {
                Text("Calendar and Reminders need your approval. Music/Spotify use Automation. Window placement uses Accessibility. Permissions are requested when you enable or use the feature.")
                Button("Open Privacy & Security") { NSWorkspace.shared.open(URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy")!) }
            }
            Section("Screen sharing") {
                Text("Use Hide / Show Notch in the menu bar before sharing your screen. This preview does not promise capture exclusion on macOS Tahoe.")
            }
            Section("About this preview") {
                Text("OpenNotch is an independent implementation based on public other notch apps feature descriptions and screenshots. See docs/PARITY.md for the exact implemented scope and remaining differences. No other notch apps code, logo, license mechanism or bundled artwork is used.")
            }
        }.formStyle(.grouped)
    }
    private func saveKey(_ account: String, value: String) {
        do { try Keychain.set(account, value: value); status = value.isEmpty ? "Saved credential removed." : "Saved in macOS Keychain." }
        catch { status = error.localizedDescription }
    }
    private func move(_ module: Module, by offset: Int) {
        guard let index = store.state.preferences.modules.firstIndex(of: module) else { return }
        let next = index + offset
        guard store.state.preferences.modules.indices.contains(next) else { return }
        store.state.preferences.modules.swapAt(index, next)
        store.profileName = "Custom"; store.activeProfileID = nil
    }
}
