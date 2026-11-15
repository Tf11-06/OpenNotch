import SwiftUI
import Translation
import AppKit
import NotchCore
import UniformTypeIdentifiers

struct WeatherView: View {
    @ObservedObject var service: WeatherService
    @ObservedObject var store: Store
    @State private var searching = false
    private var daily: Bool { store.weatherDaily }
    var body: some View {
        Group {
            if searching || store.state.preferences.weatherPlace == nil { searchPane }
            else if let temperature = service.temperature {
                HStack(spacing: 8) {
                    VStack(alignment: .leading, spacing: 2) {
                        Button { searching = true } label: { Label(service.location, systemImage: (store.state.preferences.weatherFollowsLocation ?? false) ? "location.fill" : "mappin.and.ellipse").font(.system(size: 12, weight: .semibold)).lineLimit(1) }.buttonStyle(.pressable).help("Change city")
                        HStack(alignment: .center, spacing: 8) {
                            Image(systemName: WeatherService.condition(service.code).1).symbolRenderingMode(.multicolor).font(.system(size: 30))
                            Text("\(Int(temperature.rounded()))°").font(.system(size: 40, weight: .thin)).contentTransition(.numericText())
                        }
                        Text("\(WeatherService.condition(service.code).0) · Feels \(Int(service.feelsLike))°").font(.system(size: 11)).foregroundStyle(.white.opacity(0.8))
                        Text("Humidity \(Int(service.humidity))% · Wind \(Int(service.wind)) \(service.displayedFahrenheit ? "mph" : "km/h")").font(.system(size: 10)).foregroundStyle(.white.opacity(0.65))
                    }.frame(width: 230, alignment: .leading).padding(.horizontal, 14).padding(.vertical, 6).frame(maxHeight: .infinity).glassTile()
                    Group { if daily || service.hourly.isEmpty { dailyStrip } else { hourlyStrip } }
                        .padding(.horizontal, 12).padding(.vertical, 6).frame(maxWidth: .infinity, maxHeight: .infinity).glassTile()
                }
            } else if service.loading { ProgressView() }
            else { Text(service.error ?? "Weather will appear here.").foregroundStyle(.secondary) }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background {
            if (store.state.preferences.weatherSky ?? true) && !searching && service.temperature != nil {
                SkyBackdrop(style: SkyStyle(code: service.code, isDay: service.isDay))
                    .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous)).padding(.horizontal, -8).padding(.vertical, -4)
            }
        }
        .onAppear { store.refreshWeather() }
        .onChange(of: store.state.preferences.fahrenheit) { _, _ in store.refreshWeather() }
    }
    private var dailyStrip: some View {
        HStack(spacing: 6) {
            ForEach(service.forecast) { day in
                VStack(spacing: 6) {
                    Text(dayName(day.id)).font(.system(size: 10, weight: .semibold)).foregroundStyle(.secondary)
                    Image(systemName: WeatherService.condition(day.code).1).symbolRenderingMode(.multicolor).font(.system(size: 17)).frame(height: 20)
                    Text("\(Int(day.high))°").font(.system(size: 12, weight: .semibold))
                    Text("\(Int(day.low))°").font(.system(size: 11)).foregroundStyle(.secondary)
                }.frame(maxWidth: .infinity)
            }
        }
    }
    /// Next hours: time, condition (moon after dark), temperature, and the chance of rain when it matters.
    private var hourlyStrip: some View {
        HStack(spacing: 6) {
            ForEach(service.hourly) { hour in
                VStack(spacing: 6) {
                    Text(hour.label).font(.system(size: 10, weight: .semibold)).foregroundStyle(hour.label == "Now" ? .primary : .secondary)
                    Image(systemName: WeatherService.symbol(hour.code, isDay: hour.isDay)).symbolRenderingMode(.multicolor).font(.system(size: 17)).frame(height: 20)
                    Text("\(Int(hour.temperature.rounded()))°").font(.system(size: 12, weight: .semibold))
                    Group {
                        if let chance = hour.precipitation, chance >= ForecastHour.precipitationThreshold { Text("\(chance)%").foregroundStyle(.cyan) }
                        else { Text(" ") }
                    }.font(.system(size: 10, weight: .medium)).monospacedDigit()
                }.frame(maxWidth: .infinity)
                .accessibilityElement(children: .combine)
            }
        }
    }
    private var searchPane: some View {
        HStack(spacing: 18) {
            Image(systemName: "cloud.sun").font(.system(size: 30)).symbolRenderingMode(.hierarchical).foregroundStyle(Theme.accent).frame(width: 44)
            VStack(alignment: .leading, spacing: 8) {
                Text(service.matches.isEmpty ? "Where are you?" : "Pick your city").font(.system(size: 14, weight: .semibold))
                HStack(spacing: 8) {
                    HStack(spacing: 6) {
                        Image(systemName: "magnifyingglass").font(.system(size: 11, weight: .semibold)).foregroundStyle(.secondary)
                        TextField("City name", text: $store.state.preferences.city).textFieldStyle(.plain).onSubmit(search)
                    }.padding(.horizontal, 12).padding(.vertical, 6).background(.white.opacity(0.08), in: Capsule()).frame(maxWidth: 280)
                    Button(action: search) {
                        Text(service.loading ? "Searching…" : "Search").font(.system(size: 12, weight: .semibold)).foregroundStyle(Theme.onAccent)
                            .padding(.horizontal, 14).padding(.vertical, 6).background(Theme.accent, in: Capsule())
                    }.buttonStyle(.pressable).disabled(service.loading)
                    Button { searching = false; store.useCurrentLocation() } label: {
                        Label("Use my location", systemImage: "location.fill").font(.system(size: 12, weight: .medium))
                    }.buttonStyle(.pressable).foregroundStyle(Theme.accent).help("Follow this Mac's location (asks for Location access once)")
                    if store.state.preferences.weatherPlace != nil { Button("Cancel") { searching = false }.buttonStyle(.pressable).foregroundStyle(.secondary) }
                }
                if service.matches.isEmpty {
                    Text(service.error ?? "Forecasts come from Open-Meteo. No account or key needed.").font(.system(size: 11)).foregroundStyle(service.error == nil ? .secondary : Color.orange)
                } else {
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 6) {
                            ForEach(service.matches) { place in
                                Button(place.name) {
                                    store.state.preferences.weatherPlace = place; store.state.preferences.weatherFollowsLocation = false; searching = false
                                    Task { await service.load(place, fahrenheit: store.state.preferences.fahrenheit) }
                                }.font(.system(size: 11, weight: .medium)).padding(.horizontal, 10).padding(.vertical, 5).background(.white.opacity(0.1), in: Capsule()).buttonStyle(.pressable)
                            }
                        }
                    }
                }
            }
            Spacer(minLength: 0)
        }.padding(.horizontal, 8).frame(maxHeight: .infinity)
    }

    private func dayName(_ id: String) -> String {
        let formatter = DateFormatter(); formatter.dateFormat = "yyyy-MM-dd"
        guard let date = formatter.date(from: id) else { return String(id.suffix(5)) }
        return Calendar.current.isDateInToday(date) ? "Today" : date.formatted(.dateTime.weekday(.abbreviated))
    }
    private func search() { Task { await service.search(store.state.preferences.city) } }
}

struct ShelfView: View {
    @ObservedObject var store: Store
    private var busy: Bool { store.shelfBusy }
    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            if busy { ProgressView().controlSize(.small) }
            if store.state.shelf.isEmpty {
                VStack(spacing: 5) {
                    Image(systemName: "tray.and.arrow.down").font(.system(size: 22)).foregroundStyle(.secondary)
                    Text("Drop files here").font(.system(size: 12, weight: .semibold))
                    Text("Drag back to Finder whenever you’re ready. Originals stay in place.").font(.system(size: 10)).foregroundStyle(.secondary)
                    Button { store.chooseFiles() } label: { Label("Add files", systemImage: "plus") }.controlSize(.small)
                }.padding(.vertical, 10).frame(maxWidth: .infinity, maxHeight: .infinity)
                    .background(Theme.tile, in: RoundedRectangle(cornerRadius: 18, style: .continuous)).overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).strokeBorder(Theme.accent.opacity(0.35), style: StrokeStyle(lineWidth: 1, dash: [5, 4])))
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
                            }.padding(10).frame(width: 125).background(.white.opacity(0.055), in: RoundedRectangle(cornerRadius: 14))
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
                    try ImageFiles.convert(url, to: target, type: type)
                }.value
                store.addFiles([target]); store.tell("Image converted")
            } catch { store.tell(error.localizedDescription) }
        }
    }
    private func openWith(_ url: URL) {
        let picker = NSOpenPanel(); picker.allowedContentTypes = [.applicationBundle]; picker.directoryURL = URL(fileURLWithPath: "/Applications"); picker.prompt = "Open with"
        if picker.runModal() == .OK, let app = picker.url { NSWorkspace.shared.open([url], withApplicationAt: app, configuration: NSWorkspace.OpenConfiguration()) }
    }
}

/// Layout tiles shown while a window is dragged to the top of the screen. Equal tiles with 8 pt
/// gaps, matching SnapZoneHit, so the tile under the pointer is the one that snaps.
struct SnapZonesView: View {
    @ObservedObject var store: Store
    var body: some View {
        HStack(spacing: SnapZoneHit.spacing) {
            ForEach(Array(store.snapZones.enumerated()), id: \.element) { index, layout in
                let active = store.snapHover == index
                VStack(spacing: 8) {
                    GeometryReader { geo in
                        let r = layout.normalized
                        ZStack(alignment: .topLeading) {
                            RoundedRectangle(cornerRadius: 6).fill(.white.opacity(0.08))
                            RoundedRectangle(cornerRadius: 4).fill(active ? Theme.accent : .white.opacity(0.75))
                                .frame(width: (geo.size.width - 6) * r.width, height: (geo.size.height - 6) * r.height)
                                .offset(x: 3 + (geo.size.width - 6) * r.minX, y: 3 + (geo.size.height - 6) * r.minY)
                        }
                    }.aspectRatio(16.0 / 10.0, contentMode: .fit)
                    Text(layout.title).font(.system(size: 11, weight: .semibold)).foregroundStyle(active ? .white : .secondary).lineLimit(1)
                }.padding(8).frame(maxWidth: .infinity, maxHeight: .infinity)
                    .background(active ? AnyShapeStyle(Theme.accent.opacity(0.18)) : AnyShapeStyle(.white.opacity(0.05)), in: RoundedRectangle(cornerRadius: 14))
                    .overlay(RoundedRectangle(cornerRadius: 14).strokeBorder(active ? Theme.accent : .white.opacity(0.1), lineWidth: active ? 1.5 : 0.5))
                    .scaleEffect(active ? 1.03 : 1)
                    .animation(.spring(response: 0.2, dampingFraction: 0.8), value: active)
            }
        }
    }
}

struct SnapView: View {
    @ObservedObject var store: Store
    @ObservedObject var service: SnapService
    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 6) {
                ForEach(SnapLayout.allCases) { layout in
                    Button {
                        do { try service.apply(layout); store.tell(loc("Window moved to %@", layout.title.lowercased())) }
                        catch { store.tell(error.localizedDescription) }
                    } label: {
                        VStack(spacing: 5) {
                            GeometryReader { geo in
                                let r = layout.normalized
                                ZStack(alignment: .topLeading) {
                                    RoundedRectangle(cornerRadius: 5).fill(.white.opacity(0.08))
                                    RoundedRectangle(cornerRadius: 3).fill(.white.opacity(0.85)).frame(width: (geo.size.width - 4) * r.width, height: (geo.size.height - 4) * r.height).offset(x: 2 + (geo.size.width - 4) * r.minX, y: 2 + (geo.size.height - 4) * r.minY)
                                }
                            }.frame(height: 38)
                            Text(layout.title).font(.system(size: 9)).foregroundStyle(.secondary).lineLimit(1)
                        }.frame(maxWidth: .infinity)
                    }.buttonStyle(.pressable).help(layout.title)
                }
            }
            HStack {
                Text("Pick a window, then a layout. Needs Accessibility access.").font(.system(size: 10)).foregroundStyle(.secondary)
                Spacer()
                Button("Undo") {
                    do { try service.undo(); store.tell("Previous window position restored") }
                    catch { store.tell(error.localizedDescription) }
                }.disabled(!service.canUndo).controlSize(.small)
            }
        }
    }
}

struct BluetoothView: View {
    @ObservedObject var service: BluetoothService
    var preview = false
    var body: some View {
        HStack(alignment: .top, spacing: 10) {
            if service.devices.isEmpty {
                Text("No paired devices found. Pair one in Bluetooth Settings, then refresh.").foregroundStyle(.secondary).frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(alignment: .top, spacing: 8) {
                        ForEach(service.devices) { device in
                            VStack(alignment: .leading, spacing: 6) {
                                Image(systemName: Self.symbol(device.name, buds: service.battery(for: device)?.hasBuds ?? false)).font(.system(size: 22)).foregroundStyle(device.connected ? .white : .secondary)
                                    .frame(height: 26, alignment: .bottomLeading)
                                Text(device.name).font(.system(size: 12, weight: .semibold)).lineLimit(1)
                                HStack(spacing: 4) { Circle().fill(device.connected ? .green : .gray).frame(width: 6, height: 6); Text(device.connected ? "Connected" : "Not connected").font(.system(size: 10)).foregroundStyle(.secondary) }
                                if let battery = service.battery(for: device) { BatteryLevels(battery: battery) }
                            }.frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading).padding(10).frame(width: 150)
                            .background(.white.opacity(0.06), in: RoundedRectangle(cornerRadius: 12))
                        }
                    }.frame(maxHeight: .infinity)
                }
            }
            VStack(spacing: 6) {
                CircleButton(symbol: "arrow.clockwise", help: "Refresh") { service.refresh() }
                CircleButton(symbol: "gearshape", help: "Bluetooth Settings") { NSWorkspace.shared.open(URL(string: "x-apple.systempreferences:com.apple.BluetoothSettings")!) }
            }
        }.onAppear { if !preview { service.refresh() } }
    }
    /// `buds`: the device reports left and right levels (AirPods or Beats earbuds, whatever they're named).
    static func symbol(_ name: String, buds: Bool = false) -> String {
        let lower = name.lowercased()
        if lower.contains("beats") && buds { return "beats.powerbeatspro" }
        if lower.contains("airpods max") { return "airpodsmax" }
        if lower.contains("airpods") || buds { return "airpodspro" }
        if lower.contains("keyboard") { return "keyboard" }
        if lower.contains("mouse") { return "magicmouse" }
        if lower.contains("trackpad") { return "rectangle.and.hand.point.up.left" }
        if lower.contains("iphone") { return "iphone" }
        if lower.contains("watch") { return "applewatch" }
        return "headphones"
    }
}

/// Compact battery readout for a Bluetooth card: a gauge and level for one battery; labeled levels for
/// buds and case (L 92%  R 88%  Case 61%), with anything low in orange.
struct BatteryLevels: View {
    let battery: DeviceBattery
    var body: some View {
        HStack(spacing: 7) {
            ForEach(entries, id: \.label) { entry in
                HStack(spacing: 3) {
                    if entry.label.isEmpty {
                        Image(systemName: Self.symbol(entry.level)).foregroundStyle(entry.level <= DeviceBattery.lowLevel ? .orange : .secondary)
                    } else { Text(entry.label).foregroundStyle(.secondary) }
                    Text("\(entry.level)%").monospacedDigit().foregroundStyle(entry.level <= DeviceBattery.lowLevel ? .orange : .primary)
                }
            }
        }.font(.system(size: 10, weight: .medium)).lineLimit(1)
        .accessibilityElement(children: .ignore).accessibilityLabel("Battery \(battery.summary)")
    }
    private var entries: [(label: String, level: Int)] {
        var result: [(label: String, level: Int)] = []
        if let left = battery.left, let right = battery.right, left == right { result.append(("Buds", left)) } else {
            if let left = battery.left { result.append(("L", left)) }
            if let right = battery.right { result.append(("R", right)) }
        }
        if let main = battery.main, !battery.hasBuds { result.append(("", main)) }
        if let level = battery.caseLevel { result.append(("Case", level)) }
        return result
    }
    static func symbol(_ level: Int) -> String {
        level > 87 ? "battery.100percent" : level > 62 ? "battery.75percent" : level > 37 ? "battery.50percent" : level > 12 ? "battery.25percent" : "battery.0percent"
    }
}

struct SystemView: View {
    @ObservedObject var service: SystemService
    var preview = false
    var fahrenheit = false
    var body: some View {
        VStack(spacing: 8) {
            HStack(spacing: 6) {
                tile("CPU", "cpu", .green, percent(service.cpu), service.cpu, service.cpuUser + service.cpuSystem > 0 ? "\(percent(service.cpuUser)) user · \(percent(service.cpuSystem)) sys" : "\(ProcessInfo.processInfo.activeProcessorCount) cores")
                tile("GPU", "cube.transparent", .cyan, service.gpu.map(percent) ?? "N/A", service.gpu ?? 0, "Utilization")
                tile("Memory", "memorychip", .orange, percent(service.memory), service.memory, bytes(service.memoryUsedBytes))
                tile("Swap", "arrow.left.arrow.right", .red, bytes(service.swapUsedBytes), service.swapTotalBytes > 0 ? service.swapUsedBytes / service.swapTotalBytes : 0, service.swapUsedBytes > 2e9 ? "High" : "Normal")
                tile("Network", "arrow.up.arrow.down", .green, rate(service.networkIn), nil, "\(rate(service.networkOut)) up")
                tile("Disk I/O", "doc.text", .blue, rate(service.diskRead), nil, "\(rate(service.diskWrite)) write")
                tile("Storage", "internaldrive", .green, percent(service.storage), service.storage, "\(bytes(service.storageFreeBytes)) free")
                tile("Temp", "thermometer.medium", .orange, service.temperature.map(degrees) ?? "N/A", service.temperature.map { min(1, $0 / 110) }, temperatureDetail)
                tile("Battery", service.charging ? "battery.100percent.bolt" : "battery.75percent", .green, service.battery.map { "\($0)%" } ?? "N/A", Double(service.battery ?? 0) / 100, batteryDetail)
            }
            // One long flat segment per logical core, filled left to right by its load.
            HStack(spacing: 4) {
                ForEach(Array(service.cores.enumerated()), id: \.offset) { _, load in
                    GeometryReader { geometry in
                        ZStack(alignment: .leading) {
                            RoundedRectangle(cornerRadius: 4, style: .continuous).fill(.white.opacity(0.08))
                            RoundedRectangle(cornerRadius: 4, style: .continuous).fill(load > 0.8 ? Color.orange : Theme.accent.opacity(0.4 + 0.6 * load)).frame(width: max(3, geometry.size.width * load))
                        }
                    }
                }
            }.frame(height: 8).help("Per-core load")
        }.onAppear {
            guard !preview else { return }
            // Rates and per-core load are deltas, so take a second sample shortly after the first.
            service.refresh(detailed: true)
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) { service.refresh(detailed: true) }
        }
    }
    private func degrees(_ celsius: Double) -> String {
        fahrenheit ? "\(Int((celsius * 9 / 5 + 32).rounded()))°F" : "\(Int(celsius.rounded()))°C"
    }
    private var temperatureDetail: String {
        // The thermal state only earns space when it isn't Normal.
        let state = Thermals.pressure == "Normal" ? nil : loc(Thermals.pressure)
        guard let hottest = service.hottest else { return state ?? loc("Normal") }
        return [state, loc("Max %@", degrees(hottest))].compactMap { $0 }.joined(separator: " · ")
    }
    private var batteryDetail: String {
        guard let minutes = service.batteryMinutes else { return service.charging ? "Charging" : (service.battery == nil ? "No battery" : "On battery") }
        return durationText(Double(minutes * 60)) + (service.charging ? " to full" : "")
    }
    private func percent(_ value: Double) -> String { "\(Int((value * 100).rounded()))%" }
    private func bytes(_ value: Double) -> String { ByteCountFormatter.string(fromByteCount: Int64(value), countStyle: .memory) }
    private func rate(_ value: Double) -> String {
        value < 1024 ? "0 KB/s" : ByteCountFormatter.string(fromByteCount: Int64(value), countStyle: .binary) + "/s"
    }
    private func tile(_ title: String, _ symbol: String, _ tint: Color, _ value: String, _ fraction: Double?, _ detail: String) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            // Neutral labels; the bar uses the accent, turning orange above 80% and red above 95% (or for a low battery).
            Label(title, systemImage: symbol).font(.system(size: 10, weight: .semibold)).foregroundStyle(.white.opacity(0.55)).lineLimit(1)
            Text(value).font(Theme.numerals(15, .bold)).lineLimit(1).minimumScaleFactor(0.7).contentTransition(.numericText())
            if let fraction {
                let level = title == "Battery" ? 1 - fraction : fraction
                let color = level > 0.95 ? Color.red : (level > 0.8 ? Color.orange : Theme.accent)
                GeometryReader { geometry in
                    ZStack(alignment: .leading) { Capsule().fill(.white.opacity(0.1)); Capsule().fill(color).frame(width: geometry.size.width * max(0, min(1, fraction))) }
                }.frame(height: 3)
            } else {
                Color.clear.frame(height: 3) // keeps rate tiles the same height as bar tiles
            }
            Text(detail).font(.system(size: 10)).foregroundStyle(.secondary).lineLimit(1).minimumScaleFactor(0.8)
        }.padding(8).frame(maxWidth: .infinity, alignment: .leading).themeTile(radius: 16)
    }
}

let translationLanguages = ["English", "Spanish", "French", "German", "Italian", "Portuguese", "Japanese", "Korean", "Chinese", "Polish", "Dutch"]

struct TranslationView: View {
    @ObservedObject var service: TranslationService
    @ObservedObject var store: Store
    @FocusState private var inputFocused: Bool
    var body: some View {
        HStack(spacing: 12) {
            ZStack(alignment: .bottomLeading) {
                TextEditor(text: $store.translationDraft).font(.system(size: 13)).scrollContentBackground(.hidden).focused($inputFocused)
                    .padding(.horizontal, 8).padding(.top, 8).padding(.bottom, 26)
                if store.translationDraft.isEmpty {
                    Text("Type or dictate text").font(.system(size: 13)).foregroundStyle(.tertiary).padding(.leading, 13).padding(.top, 8)
                        .frame(maxHeight: .infinity, alignment: .top).allowsHitTesting(false)
                }
                Button { dictate() } label: { Image(systemName: "mic").font(.system(size: 13)) }
                    .buttonStyle(.pressable).foregroundStyle(.secondary).padding(10).help("Dictate (uses macOS Dictation)")
            }.frame(maxWidth: .infinity, maxHeight: .infinity).background(.white.opacity(0.06), in: RoundedRectangle(cornerRadius: 14))
            VStack(spacing: 10) {
                Button { translate() } label: {
                    Image(systemName: service.loading ? "ellipsis" : "arrow.right").font(.system(size: 15, weight: .bold))
                        .frame(width: 40, height: 40).background(.white.opacity(store.translationDraft.isEmpty ? 0.06 : 0.16), in: Circle())
                }.buttonStyle(.pressable).disabled(service.loading || store.translationDraft.isEmpty).help("Translate · ⌘↩").keyboardShortcut(.return, modifiers: .command)
                Button { swap() } label: {
                    Image(systemName: "arrow.left.arrow.right").font(.system(size: 11, weight: .semibold)).frame(width: 32, height: 32).background(.white.opacity(0.06), in: Circle())
                }.buttonStyle(.pressable).disabled(store.translationSource == "Auto").help(store.translationSource == "Auto" ? "Pick a source language to swap" : "Swap languages")
            }
            VStack(alignment: .leading, spacing: 4) {
                ScrollView {
                    Text(service.output.isEmpty ? (service.error ?? "Translation") : service.output).font(.system(size: 13)).textSelection(.enabled)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .foregroundStyle(service.output.isEmpty ? (service.error == nil ? Color.white.opacity(0.3) : .orange) : .primary)
                }
                HStack {
                    Text("Stays on this Mac").font(.system(size: 9)).foregroundStyle(.secondary)
                    Spacer()
                    Button { NSPasteboard.general.clearContents(); NSPasteboard.general.setString(service.output, forType: .string) } label: { Image(systemName: "doc.on.doc") }.buttonStyle(.pressable).disabled(service.output.isEmpty).help("Copy")
                }
            }.padding(10).frame(maxWidth: .infinity, maxHeight: .infinity).background(.white.opacity(0.04), in: RoundedRectangle(cornerRadius: 14))
        }.modifier(TranslationHost(service: service))
    }
    private func translate() {
        service.translate(store.translationDraft, from: store.translationSource, language: store.translationLanguage)
    }
    private func swap() {
        guard store.translationSource != "Auto" else { return }
        (store.translationSource, store.translationLanguage) = (store.translationLanguage, store.translationSource)
        if !service.output.isEmpty { (store.translationDraft, service.output) = (service.output, store.translationDraft) }
    }
    /// Starts system Dictation in the input (Edit ▸ Start Dictation); no extra permission needed.
    private func dictate() {
        inputFocused = true
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.05) { NSApp.sendAction(Selector(("startDictation:")), to: nil, from: nil) }
    }
}

/// Language names in the pickers mapped to the identifiers Apple's Translation framework uses.
func translationLocale(_ name: String) -> Locale.Language? {
    let codes = ["English": "en", "Spanish": "es", "French": "fr", "German": "de", "Italian": "it", "Portuguese": "pt", "Japanese": "ja",
                 "Korean": "ko", "Chinese": "zh-Hans", "Polish": "pl", "Dutch": "nl"]
    return codes[name].map { Locale.Language(identifier: $0) }
}

/// Runs the service's pending job in a system Translation session (macOS 15+); a no-op on older systems.
struct TranslationHost: ViewModifier {
    @ObservedObject var service: TranslationService
    func body(content: Content) -> some View {
        if #available(macOS 15, *) { content.modifier(TranslationHost15(service: service)) } else { content }
    }
}
@available(macOS 15, *)
private struct TranslationHost15: ViewModifier {
    @ObservedObject var service: TranslationService
    @State private var configuration: TranslationSession.Configuration?
    func body(content: Content) -> some View {
        content
            .onChange(of: service.job) { _, job in
                guard let job, let target = translationLocale(job.target) else { return }
                let source = job.source == "Auto" ? nil : translationLocale(job.source)
                if configuration?.source == source, configuration?.target == target { configuration?.invalidate() }
                else { configuration = TranslationSession.Configuration(source: source, target: target) }
            }
            .translationTask(configuration) { session in
                guard let job = service.job else { return }
                await run(job, in: session)
            }
    }
    /// Checks the language pack first: a missing pack makes the system fail with an opaque error, so ask for the download
    /// (macOS shows its own prompt) and otherwise say exactly what to do.
    private func run(_ job: TranslationService.Job, in session: TranslationSession) async {
        let help = loc("Download the languages in System Settings > General > Language & Region > Translation Languages, then try again.")
        do {
            if let target = translationLocale(job.target) {
                let availability = LanguageAvailability()
                let status: LanguageAvailability.Status
                if let source = job.source == "Auto" ? nil : translationLocale(job.source) { status = await availability.status(from: source, to: target) }
                else { status = try await availability.status(for: job.text, to: target) }
                switch status {
                case .unsupported: service.fail(loc("Apple can't translate between these languages.")); return
                case .supported:
                    do { try await session.prepareTranslation() } catch { service.fail(help); return }
                default: break
                }
            }
            service.finish(try await session.translate(job.text).targetText)
        } catch {
            service.fail(loc("Couldn't translate this.") + " " + help)
        }
    }
}

struct CodeView: View {
    @ObservedObject var service: CodeService
    @ObservedObject var store: Store
    private var sources: [CodeSource] { store.state.preferences.effectiveCodeSources }
    private var filter: CodeFilter { store.state.preferences.codeFilter ?? .all }
    private var shown: [CodeItem] { CodeHosting.filter(service.items, filter, users: service.users) }
    var body: some View {
        VStack(spacing: 8) {
            HStack(spacing: 10) {
                MiniSegmented(selection: Binding(get: { CodeFilter.allCases.firstIndex(of: filter) ?? 0 },
                                                 set: { store.state.preferences.codeFilter = CodeFilter.allCases[$0] == .all ? nil : CodeFilter.allCases[$0] }),
                              options: CodeFilter.allCases.map(\.title))
                Text(status).font(.system(size: 10)).foregroundStyle(service.errors.isEmpty ? Color.secondary : .orange).lineLimit(1)
                Spacer()
                CircleButton(symbol: "arrow.clockwise", help: "Refresh") { Task { await service.refresh(sources) } }.disabled(service.loading)
                CircleButton(symbol: "slider.horizontal.3", help: "Sources") { store.showSettings?() }
            }
            if shown.isEmpty {
                Text(sources.isEmpty ? "Add a repository, project or Jira site in Settings → Code Hosting." : (filter != .all && service.users.isEmpty ? "Add a token in Settings to filter by reviewer." : "Nothing open here."))
                    .foregroundStyle(.secondary).frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                ScrollView(showsIndicators: false) { VStack(spacing: 6) { ForEach(shown) { item in
                    Button { NSWorkspace.shared.open(item.url) } label: {
                        HStack(spacing: 9) {
                            Image(systemName: symbol(item)).foregroundStyle(item.draft ? .gray : Theme.accent).frame(width: 16)
                            VStack(alignment: .leading, spacing: 1) {
                                Text(item.title).font(.system(size: 12, weight: .semibold)).lineLimit(1)
                                Text([item.reference, item.author, item.source, item.status, item.draft ? loc("Draft") : nil].compactMap { $0 }.filter { !$0.isEmpty }.joined(separator: " · "))
                                    .foregroundStyle(.secondary).font(.system(size: 10)).lineLimit(1)
                            }
                            Spacer()
                        }.padding(.horizontal, 12).padding(.vertical, 7).themeTile(radius: 14).contentShape(Rectangle())
                    }.buttonStyle(.pressable)
                } } }
            }
        }
        .task { if service.loadedAt == nil, !sources.isEmpty { await service.refresh(sources) } }
    }
    private func symbol(_ item: CodeItem) -> String { item.id.hasPrefix("jira") ? "checkmark.square" : "arrow.triangle.pull" }
    private var status: String {
        if service.loading { return loc("Loading…") }
        if let error = service.errors.first { return error }
        return loc("%d open", shown.count)
    }
}

/// The sky behind the Weather module: a gradient for the condition and time of day, a sun or moon glow, a few
/// stars, soft clouds, rain streaks or snowflakes. Static (drawn once), so it costs nothing while the notch is open.
struct SkyBackdrop: View {
    let style: SkyStyle
    var body: some View {
        let colors = style.gradient
        let top = Color(red: colors.top[0], green: colors.top[1], blue: colors.top[2]), bottom = Color(red: colors.bottom[0], green: colors.bottom[1], blue: colors.bottom[2])
        ZStack {
            LinearGradient(colors: [top, bottom], startPoint: .top, endPoint: .bottom)
            Canvas { context, size in
                // Positions come from a fixed sequence, so the sky looks the same every time.
                var seed: UInt64 = 0x9E3779B97F4A7C15
                func next() -> Double { seed = seed &* 6364136223846793005 &+ 1442695040888963407; return Double(seed >> 33) / Double(1 << 31) }
                if style.hasSun {
                    let center = CGPoint(x: size.width * 0.16, y: size.height * 0.18)
                    context.fill(Path(ellipseIn: CGRect(x: center.x - 120, y: center.y - 120, width: 240, height: 240)),
                                 with: .radialGradient(Gradient(colors: [.white.opacity(0.55), .yellow.opacity(0.18), .clear]), center: center, startRadius: 4, endRadius: 120))
                }
                if style.hasStars {
                    for _ in 0..<38 {
                        let point = CGPoint(x: next() * size.width, y: next() * size.height * 0.75), radius = 0.5 + next() * 1.1
                        context.fill(Path(ellipseIn: CGRect(x: point.x, y: point.y, width: radius * 2, height: radius * 2)), with: .color(.white.opacity(0.35 + next() * 0.5)))
                    }
                    let moon = CGPoint(x: size.width * 0.16, y: size.height * 0.24)
                    context.fill(Path(ellipseIn: CGRect(x: moon.x - 60, y: moon.y - 60, width: 120, height: 120)),
                                 with: .radialGradient(Gradient(colors: [.white.opacity(0.28), .clear]), center: moon, startRadius: 2, endRadius: 60))
                }
                for _ in 0..<style.cloudCount {
                    let center = CGPoint(x: next() * size.width, y: size.height * (0.12 + next() * 0.5)), width = 150 + next() * 170
                    let tone = Color.white.opacity(style.isDay ? 0.20 : 0.07)
                    for part in 0..<3 {
                        let w = width * (0.5 + 0.25 * Double(part == 1 ? 1 : 0)), h = w * 0.34
                        context.fill(Path(ellipseIn: CGRect(x: center.x + Double(part) * width * 0.28 - w / 2, y: center.y - h / 2 - (part == 1 ? h * 0.3 : 0), width: w, height: h)), with: .color(tone))
                    }
                }
                for _ in 0..<style.streaks {
                    let x = next() * size.width, y = next() * size.height, length = 10 + next() * 14
                    var path = Path(); path.move(to: CGPoint(x: x, y: y)); path.addLine(to: CGPoint(x: x - length * 0.35, y: y + length))
                    context.stroke(path, with: .color(.white.opacity(0.22)), lineWidth: 1)
                }
                for _ in 0..<style.flakes {
                    let point = CGPoint(x: next() * size.width, y: next() * size.height), radius = 1 + next() * 1.6
                    context.fill(Path(ellipseIn: CGRect(x: point.x, y: point.y, width: radius * 2, height: radius * 2)), with: .color(.white.opacity(0.55)))
                }
            }
            // Keeps text readable over any sky.
            Color.black.opacity(0.34)
        }
        .drawingGroup()
        .accessibilityHidden(true)
    }
}

/// Recent notification banners (kept in memory only), newest first. Click one to open the app it came from.
struct NotificationsView: View {
    @ObservedObject var service: NotificationService
    @ObservedObject var store: Store
    private var enabled: Bool { store.state.preferences.notificationsEnabled ?? false }
    var body: some View {
        if !enabled || !AXIsProcessTrusted() {
            VStack(spacing: 8) {
                Image(systemName: "bell.badge").font(.system(size: 26)).foregroundStyle(.secondary)
                Text(enabled ? "Allow Accessibility to see notifications" : "See notifications here").font(.system(size: 14, weight: .semibold))
                Text("OpenNotch reads the banners macOS shows and keeps the last few in memory only.").font(.system(size: 11)).foregroundStyle(.secondary).multilineTextAlignment(.center)
                SettingsButton(title: enabled ? "Allow Access" : "Turn On", prominent: true) {
                    store.state.preferences.notificationsEnabled = true
                    if !AXIsProcessTrusted() { store.snap.requestAccess() }
                }
            }.frame(maxWidth: .infinity, maxHeight: .infinity)
        } else if service.feed.items.isEmpty {
            VStack(spacing: 6) {
                Image(systemName: "bell").font(.system(size: 26)).foregroundStyle(.secondary)
                Text("No notifications yet").font(.system(size: 14, weight: .semibold)).foregroundStyle(.white.opacity(0.75))
                Text("New banners from your apps will appear here.").font(.system(size: 12)).foregroundStyle(.secondary)
            }.frame(maxWidth: .infinity, maxHeight: .infinity)
        } else {
            ScrollView(showsIndicators: false) {
                LazyVStack(spacing: 6) { ForEach(service.feed.items) { row($0) } }
            }
        }
    }
    private func row(_ banner: NotificationBanner) -> some View {
        let showText = store.state.preferences.notificationShowText ?? true
        return Button { service.open(banner) } label: {
            HStack(spacing: 10) {
                Group {
                    if let icon = service.icon(for: banner.app) { Image(nsImage: icon).resizable().scaledToFit() } else { Image(systemName: "app.badge").foregroundStyle(.secondary) }
                }.frame(width: 24, height: 24)
                VStack(alignment: .leading, spacing: 1) {
                    HStack(spacing: 6) {
                        Text(banner.app).font(.system(size: 10, weight: .semibold)).foregroundStyle(.secondary)
                        Text(banner.date, format: .relative(presentation: .numeric, unitsStyle: .abbreviated)).font(.system(size: 10)).foregroundStyle(.tertiary)
                    }
                    if showText {
                        (Text(banner.title.isEmpty ? banner.app : banner.title).fontWeight(.semibold) + Text(banner.body.isEmpty ? "" : "  " + banner.body).foregroundStyle(.secondary))
                            .font(.system(size: 12)).lineLimit(1)
                    } else { Text("New notification").font(.system(size: 12)).foregroundStyle(.secondary) }
                }
                Spacer(minLength: 8)
                Button { service.dismiss(banner) } label: { Image(systemName: "xmark").font(.system(size: 9, weight: .bold)).foregroundStyle(.secondary).frame(width: 20, height: 20).background(.white.opacity(0.08), in: Circle()) }
                    .buttonStyle(.pressable).help("Dismiss")
            }.padding(.vertical, 6).padding(.horizontal, 10).themeTile(radius: 14).contentShape(Rectangle())
        }.buttonStyle(.pressable)
    }
}

extension View {
    /// A frosted tile for content that sits on the weather sky.
    func glassTile(radius: CGFloat = 18) -> some View {
        background(.white.opacity(0.10), in: RoundedRectangle(cornerRadius: radius, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: radius, style: .continuous).strokeBorder(.white.opacity(0.16), lineWidth: 0.5))
    }
}
