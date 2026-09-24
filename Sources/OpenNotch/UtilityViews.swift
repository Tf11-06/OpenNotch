import SwiftUI
import AppKit
import NotchCore
import UniformTypeIdentifiers

struct WeatherView: View {
    @ObservedObject var service: WeatherService
    @ObservedObject var store: Store
    var body: some View {
        VStack(spacing: 9) {
            HStack {
                TextField("City", text: $store.state.preferences.city).textFieldStyle(.roundedBorder).onSubmit(search)
                Button("Find city", action: search).buttonStyle(.bordered).disabled(service.loading)
                if let place = store.state.preferences.weatherPlace {
                    Button { Task { await service.load(place, fahrenheit: store.state.preferences.fahrenheit) } } label: { Image(systemName: "arrow.clockwise") }.disabled(service.loading).help("Refresh saved location")
                }
                Text((service.temperature == nil ? store.state.preferences.fahrenheit : service.displayedFahrenheit) ? "°F" : "°C").foregroundStyle(.secondary)
            }
            if service.loading { ProgressView().frame(maxHeight: .infinity) }
            else if !service.matches.isEmpty {
                ScrollView { VStack(alignment: .leading, spacing: 8) { ForEach(service.matches) { place in Button(place.name) {
                    store.state.preferences.weatherPlace = place
                    Task { await service.load(place, fahrenheit: store.state.preferences.fahrenheit) }
                }.padding(5) } }.frame(maxWidth: .infinity, alignment: .leading) }
            } else if let temperature = service.temperature {
                HStack(spacing: 22) {
                    VStack(alignment: .leading, spacing: 6) {
                        Text(service.location).lineLimit(1).foregroundStyle(.secondary)
                        HStack { Image(systemName: WeatherService.condition(service.code).1).symbolRenderingMode(.multicolor).font(.system(size: 31)); Text("\(Int(temperature.rounded()))°").font(.system(size: 45, weight: .light, design: .rounded)) }
                        Text(WeatherService.condition(service.code).0)
                        Text("Feels like \(Int(service.feelsLike))° · Humidity \(Int(service.humidity))%\nWind \(Int(service.wind)) km/h").font(.system(size: 10)).foregroundStyle(.secondary)
                    }.frame(width: 250, alignment: .leading)
                    Divider()
                    HStack(spacing: 12) {
                        ForEach(service.forecast) { day in
                            VStack(spacing: 12) { Text(String(day.id.suffix(5))).font(.system(size: 9)); Image(systemName: WeatherService.condition(day.code).1).symbolRenderingMode(.multicolor).font(.system(size: 20)); Text("\(Int(day.high))°"); Text("\(Int(day.low))°").foregroundStyle(.secondary) }.frame(maxWidth: .infinity)
                        }
                    }
                }.frame(maxHeight: .infinity)
            } else { EmptyState(symbol: "cloud.sun", title: "A glance at the sky", detail: "Search a city, then choose a location. No account or API key required.") }
            HStack {
                if let error = service.error { Text(error).foregroundStyle(.orange).lineLimit(2) }
                else if let date = service.updatedAt { Text("Updated \(date.formatted(date: .omitted, time: .shortened))").foregroundStyle(.secondary) }
                Spacer()
                Link("Weather data by Open-Meteo", destination: URL(string: "https://open-meteo.com/")!).foregroundStyle(.secondary)
            }.font(.system(size: 9))
        }.onAppear {
            guard !store.isPreview else { return }
            if let place = store.state.preferences.weatherPlace,
               service.updatedAt == nil || Date().timeIntervalSince(service.updatedAt ?? .distantPast) > 900 || service.displayedFahrenheit != store.state.preferences.fahrenheit {
                Task { await service.load(place, fahrenheit: store.state.preferences.fahrenheit) }
            }
        }.onChange(of: store.state.preferences.fahrenheit) { _, unit in
            guard !store.isPreview else { return }
            if let place = store.state.preferences.weatherPlace { Task { await service.load(place, fahrenheit: unit) } }
        }
    }
    private func search() { Task { await service.search(store.state.preferences.city) } }
}

struct ShelfView: View {
    @ObservedObject var store: Store
    private var busy: Bool { store.shelfBusy }
    var body: some View {
        VStack(alignment: .leading, spacing: 11) {
            HStack {
                Text("\(store.state.shelf.count) files").foregroundStyle(.secondary)
                Spacer()
                if busy { ProgressView().controlSize(.small) }
                Button { store.chooseFiles() } label: { Label("Add files", systemImage: "plus") }.buttonStyle(.bordered)
            }
            if store.state.shelf.isEmpty {
                VStack(spacing: 5) {
                    Image(systemName: "tray.and.arrow.down").font(.system(size: 22)).foregroundStyle(.secondary)
                    Text("Drop files here").font(.system(size: 12, weight: .semibold))
                    Text("Drag back to Finder whenever you’re ready. Originals stay in place.").font(.system(size: 10)).foregroundStyle(.secondary)
                }.padding(.vertical, 10).frame(maxWidth: .infinity, maxHeight: .infinity)
                    .overlay(RoundedRectangle(cornerRadius: 13).strokeBorder(.white.opacity(0.2), style: StrokeStyle(lineWidth: 1, dash: [4])))
            } else {
                ScrollView(.horizontal) {
                    HStack(spacing: 12) {
                        ForEach(store.state.shelf) { item in
                            let url = store.resolve(item)
                            VStack(spacing: 9) {
                                if let url { Image(nsImage: NSWorkspace.shared.icon(forFile: url.path)).resizable().scaledToFit().frame(width: 40, height: 40) }
                                else { Image(systemName: "questionmark.folder").font(.system(size: 40)).foregroundStyle(.orange) }
                                Text(url?.lastPathComponent ?? item.name).lineLimit(2).multilineTextAlignment(.center).frame(height: 28)
                                Menu("Actions") {
                                    if let url {
                                        Button("Open") { NSWorkspace.shared.open(url) }
                                        Button("Reveal in Finder") { NSWorkspace.shared.activateFileViewerSelecting([url]) }
                                        Button("AirDrop…") { NSSharingService(named: .sendViaAirDrop)?.perform(withItems: [url]) }
                                        Divider()
                                        Button("Copy to folder…") { transfer(url, move: false) }
                                        Button("Move to folder…") { transfer(url, move: true) }
                                        Button("Compress to ZIP…") { compress(url) }
                                        Menu("Convert image") {
                                            Button("PNG…") { convert(url, type: .png) }
                                            Button("JPEG…") { convert(url, type: .jpeg) }
                                            Button("TIFF…") { convert(url, type: .tiff) }
                                        }
                                        Button("Open with…") { openWith(url) }
                                    }
                                    Divider()
                                    Button("Remove from shelf") { store.state.shelf.removeAll { $0.id == item.id } }
                                }.menuStyle(.borderlessButton).fixedSize().disabled(busy)
                            }.padding(10).frame(width: 125).background(.white.opacity(0.055), in: RoundedRectangle(cornerRadius: 13))
                                .onDrag {
                                    if let url, let provider = NSItemProvider(contentsOf: url) { return provider }
                                    return NSItemProvider()
                                }
                        }
                    }.padding(.vertical, 5)
                }
                Text("Drag out to Finder · Actions include AirDrop, ZIP, image conversion and folders").font(.system(size: 9)).foregroundStyle(.secondary)
            }
        }
    }
    private func transfer(_ url: URL, move: Bool) {
        let picker = NSOpenPanel(); picker.canChooseFiles = false; picker.canChooseDirectories = true; picker.prompt = move ? "Move here" : "Copy here"
        guard picker.runModal() == .OK, let directory = picker.url else { return }
        let target = directory.appendingPathComponent(url.lastPathComponent)
        let sourcePath = url.resolvingSymlinksInPath().standardizedFileURL.path
        let targetPath = target.resolvingSymlinksInPath().standardizedFileURL.path
        guard targetPath != sourcePath, !targetPath.hasPrefix(sourcePath + "/") else {
            store.tell("Choose a destination outside the source folder."); return
        }
        guard !FileManager.default.fileExists(atPath: target.path) else { store.tell("A file with that name already exists. Choose another folder."); return }
        let shelfID = store.state.shelf.first(where: { store.resolve($0)?.standardizedFileURL == url.standardizedFileURL })?.id
        store.shelfBusy = true
        Task {
            do {
                try await Task.detached(priority: .utility) {
                    if move { try FileManager.default.moveItem(at: url, to: target) }
                    else { try FileManager.default.copyItem(at: url, to: target) }
                }.value
                if move {
                    if let index = store.state.shelf.firstIndex(where: { $0.id == shelfID }) {
                        store.state.shelf[index].bookmark = try target.bookmarkData(options: [], includingResourceValuesForKeys: nil, relativeTo: nil)
                    }
                }
                store.tell(move ? "File moved" : "File copied")
            } catch { store.tell(error.localizedDescription) }
            store.shelfBusy = false
        }
    }
    private func compress(_ url: URL) {
        let panel = NSSavePanel(); panel.allowedContentTypes = [.zip]; panel.nameFieldStringValue = url.deletingPathExtension().lastPathComponent + ".zip"
        guard panel.runModal() == .OK, let target = panel.url else { return }
        let canonicalSource = url.resolvingSymlinksInPath().standardizedFileURL
        let canonicalTarget = target.resolvingSymlinksInPath().standardizedFileURL
        guard canonicalTarget != canonicalSource,
              !canonicalTarget.path.hasPrefix(canonicalSource.path + "/") else { store.tell("Save the archive outside the source folder."); return }
        let temporary = target.deletingLastPathComponent().appendingPathComponent(".OpenNotch-\(UUID().uuidString).zip")
        store.shelfBusy = true
        Task {
            do {
                _ = try await Command.run("/usr/bin/ditto", ["-c", "-k", "--sequesterRsrc", "--keepParent", url.path, temporary.path], timeout: 300)
                if FileManager.default.fileExists(atPath: target.path) {
                    _ = try FileManager.default.replaceItemAt(target, withItemAt: temporary)
                } else { try FileManager.default.moveItem(at: temporary, to: target) }
                store.addFiles([target]); store.tell("ZIP created")
            } catch { try? FileManager.default.removeItem(at: temporary); store.tell(error.localizedDescription) }
            store.shelfBusy = false
        }
    }
    private func convert(_ url: URL, type: NSBitmapImageRep.FileType) {
        let ext = type == .png ? "png" : (type == .jpeg ? "jpg" : "tiff")
        let panel = NSSavePanel(); panel.nameFieldStringValue = url.deletingPathExtension().lastPathComponent + "." + ext
        panel.allowedContentTypes = [type == .png ? .png : (type == .jpeg ? .jpeg : .tiff)]
        guard panel.runModal() == .OK, let target = panel.url else { return }
        guard target.resolvingSymlinksInPath().standardizedFileURL != url.resolvingSymlinksInPath().standardizedFileURL else { store.tell("Choose a new filename to preserve the original."); return }
        store.shelfBusy = true
        Task {
            defer { store.shelfBusy = false }
            do {
                try await Task.detached(priority: .utility) {
                    guard let representation = NSBitmapImageRep(contentsOf: url), let data = representation.representation(using: type, properties: [.compressionFactor: 0.92]) else { throw RunError.failed("This file is not a supported bitmap image.") }
                    try data.write(to: target, options: .atomic)
                }.value
                store.addFiles([target]); store.tell("Image converted")
            } catch { store.tell(error.localizedDescription) }
        }
    }
    private func openWith(_ url: URL) {
        let picker = NSOpenPanel(); picker.allowedContentTypes = [.applicationBundle]; picker.directoryURL = URL(fileURLWithPath: "/Applications"); picker.prompt = "Open with"
        if picker.runModal() == .OK, let app = picker.url { NSWorkspace.shared.open([url], withApplicationAt: app, configuration: .init()) }
    }
}

struct SnapView: View {
    @ObservedObject var store: Store
    @ObservedObject var service: SnapService
    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                Text("Arrange your last active window").font(.system(size: 15, weight: .semibold))
                Spacer()
                Button("Undo last placement") {
                    do { try service.undo(); store.tell("Previous window position restored") }
                    catch { store.tell(error.localizedDescription) }
                }.disabled(!service.canUndo).buttonStyle(.bordered)
            }
            LazyVGrid(columns: Array(repeating: GridItem(.flexible()), count: 5), spacing: 10) {
                ForEach(SnapLayout.allCases) { layout in
                    Button {
                        do { try service.apply(layout); store.tell("Window moved to \(layout.title.lowercased())") }
                        catch { store.tell(error.localizedDescription) }
                    } label: {
                        VStack(spacing: 7) {
                            GeometryReader { geo in
                                let r = layout.normalized
                                ZStack(alignment: .topLeading) {
                                    RoundedRectangle(cornerRadius: 4).strokeBorder(.white.opacity(0.3), lineWidth: 1)
                                    RoundedRectangle(cornerRadius: 2).fill(.blue.opacity(0.7)).frame(width: (geo.size.width - 4) * r.width, height: (geo.size.height - 4) * r.height).offset(x: 2 + (geo.size.width - 4) * r.minX, y: 2 + (geo.size.height - 4) * r.minY)
                                }
                            }.frame(width: 58, height: 34)
                            Text(layout.title).font(.system(size: 9))
                        }.frame(maxWidth: .infinity).padding(8).background(.white.opacity(0.045), in: RoundedRectangle(cornerRadius: 8))
                    }
                }
            }
            Text("Select a window, open the notch, then choose a layout. Accessibility access is required.").font(.system(size: 10)).foregroundStyle(.secondary)
        }
    }
}

struct BluetoothView: View {
    @ObservedObject var service: BluetoothService
    var preview = false
    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack { Text("Your devices").font(.system(size: 15, weight: .semibold)); Spacer(); Button("Refresh") { service.refresh() }.buttonStyle(.bordered); Button("Bluetooth Settings") { NSWorkspace.shared.open(URL(string: "x-apple.systempreferences:com.apple.BluetoothSettings")!) }.buttonStyle(.bordered) }
            if service.devices.isEmpty { EmptyState(symbol: "headphones", title: "No paired devices found", detail: "Pair a device in Bluetooth Settings, then refresh.") }
            else { ScrollView { LazyVStack(spacing: 7) { ForEach(service.devices) { device in
                HStack { Image(systemName: "wave.3.right").foregroundStyle(.blue); Text(device.name); Spacer(); Circle().fill(device.connected ? .green : .gray).frame(width: 5, height: 5); Text(device.connected ? "Connected" : "Not connected").foregroundStyle(.secondary) }.padding(10).background(.white.opacity(0.045), in: RoundedRectangle(cornerRadius: 8))
            } } } }
            Text("Battery readings vary by device and are not available in this build.").font(.system(size: 9)).foregroundStyle(.secondary)
        }.onAppear { if !preview { service.refresh() } }
    }
}

struct SystemView: View {
    @ObservedObject var service: SystemService
    var preview = false
    var body: some View {
        HStack(spacing: 13) {
            metric("CPU", symbol: "cpu", value: service.cpu, color: .blue, detail: "Processor activity")
            metric("Memory", symbol: "memorychip", value: service.memory, color: .purple, detail: "Active + wired + compressed")
            metric("Storage", symbol: "internaldrive", value: service.storage, color: .orange, detail: "Home volume · purgeable excluded")
            metric("Battery", symbol: service.charging ? "battery.100percent.bolt" : "battery.100percent", value: Double(service.battery ?? 0) / 100, color: .green, detail: service.battery == nil ? "No battery detected" : (service.charging ? "Charging" : "Battery level"))
        }.onAppear { if !preview { service.refresh() } }
    }
    private func metric(_ title: String, symbol: String, value: Double, color: Color, detail: String) -> some View {
        Widget(title: title, symbol: symbol) {
            VStack(alignment: .leading, spacing: 17) {
                Text("\(Int(value * 100))%").font(.system(size: 31, weight: .light, design: .rounded)).monospacedDigit()
                ProgressView(value: max(0, min(1, value))).tint(color)
                Text(detail).font(.system(size: 9)).foregroundStyle(.secondary)
            }.padding(.top, 10)
        }
    }
}

struct TranslationView: View {
    @ObservedObject var service: TranslationService
    @ObservedObject var store: Store
    private var language: String { store.translationLanguage }
    private var cloud: Bool { store.translationCloud }
    private var cloudModel: String { store.translationCloudModel }
    var body: some View {
        VStack(spacing: 9) {
            HStack {
                Picker("Provider", selection: $store.translationCloud) { Text("Ollama · local").tag(false); Text("OpenAI · cloud").tag(true) }.frame(width: 200)
                Text("→")
                Picker("Language", selection: $store.translationLanguage) { ForEach(["English", "Spanish", "French", "German", "Italian", "Portuguese", "Japanese", "Korean", "Chinese", "Polish", "Dutch"], id: \.self) { Text($0) } }.labelsHidden().frame(width: 120)
                TextField("Model", text: cloud ? $store.translationCloudModel : $store.state.preferences.ollamaModel).textFieldStyle(.roundedBorder)
                Button(service.loading ? "Translating…" : "Translate") { Task { await service.translate(store.translationDraft, language: language, model: cloud ? cloudModel : store.state.preferences.ollamaModel, cloud: cloud) } }.buttonStyle(.borderedProminent).disabled(service.loading || store.translationDraft.isEmpty)
            }
            HStack(spacing: 12) {
                TextEditor(text: $store.translationDraft).scrollContentBackground(.hidden).padding(6).background(.white.opacity(0.05), in: RoundedRectangle(cornerRadius: 8))
                VStack(alignment: .trailing) {
                    ScrollView { Text(service.output.isEmpty ? "Your translation appears here." : service.output).textSelection(.enabled).frame(maxWidth: .infinity, alignment: .leading).foregroundStyle(service.output.isEmpty ? .secondary : .primary) }
                    Button { NSPasteboard.general.clearContents(); NSPasteboard.general.setString(service.output, forType: .string) } label: { Label("Copy", systemImage: "doc.on.doc") }.disabled(service.output.isEmpty)
                }.padding(8).frame(maxWidth: .infinity, maxHeight: .infinity).background(.white.opacity(0.05), in: RoundedRectangle(cornerRadius: 8))
            }
            Text(service.error ?? (cloud ? "Translate sends this text to OpenAI using your API key. API usage may incur charges." : "Requires Ollama running on this Mac with the selected model installed. Text stays on this Mac."))
                .font(.system(size: 9)).foregroundStyle(service.error == nil ? Color.secondary : Color.orange).lineLimit(2).frame(maxWidth: .infinity, alignment: .leading)
        }
    }
}

struct CodeView: View {
    @ObservedObject var service: CodeService
    @ObservedObject var store: Store
    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                TextField("owner/repository", text: $store.state.preferences.repository).textFieldStyle(.roundedBorder)
                Button(service.loading ? "Loading…" : "Refresh") { Task { await service.refresh(repository: store.state.preferences.repository) } }.buttonStyle(.bordered).disabled(service.loading)
            }
            if let error = service.error { Text(error).foregroundStyle(.orange).font(.caption) }
            if !service.loadedRepository.isEmpty { Text("Showing \(service.loadedRepository) · up to 50 open pull requests").font(.system(size: 9)).foregroundStyle(.secondary) }
            if service.items.isEmpty { EmptyState(symbol: "arrow.triangle.pull", title: "Reviews within reach", detail: "Enter a GitHub repository to load open pull requests.\nFor private repositories, add a token in Settings.") }
            else { ScrollView { LazyVStack(spacing: 6) { ForEach(service.items) { item in
                Button { NSWorkspace.shared.open(item.url) } label: {
                    HStack(spacing: 9) { Image(systemName: "arrow.triangle.pull").foregroundStyle(item.draft ? .gray : .green); VStack(alignment: .leading, spacing: 4) { Text(item.title).lineLimit(1); Text("#\(item.id) · \(item.author)\(item.draft ? " · Draft" : "")").foregroundStyle(.secondary).font(.system(size: 9)) }; Spacer(); Image(systemName: "arrow.up.right").foregroundStyle(.secondary) }.padding(9).background(.white.opacity(0.04), in: RoundedRectangle(cornerRadius: 8))
                }
            } } } }
        }
    }
}
