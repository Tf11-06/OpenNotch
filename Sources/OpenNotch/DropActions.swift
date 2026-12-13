import AppKit
import SwiftUI
import NotchCore
import UniformTypeIdentifiers
import PDFKit

/// Image conversion shared by the drop tile and the Shelf's Convert menu (in-process, no helper tool).
/// ImageIO copies the source's metadata, so EXIF orientation survives (iPhone photos stay upright).
enum ImageFiles {
    static func convert(_ source: URL, to target: URL, type: NSBitmapImageRep.FileType) throws {
        let uti = (type == .png ? UTType.png : type == .jpeg ? UTType.jpeg : UTType.tiff).identifier as CFString
        guard let input = CGImageSourceCreateWithURL(source as CFURL, nil), CGImageSourceGetCount(input) > 0,
              let output = CGImageDestinationCreateWithURL(target as CFURL, uti, 1, nil) else {
            throw RunError.failed("This file is not a supported bitmap image.")
        }
        CGImageDestinationAddImageFromSource(output, input, 0, [kCGImageDestinationLossyCompressionQuality: 0.92] as CFDictionary)
        guard CGImageDestinationFinalize(output) else {
            try? FileManager.default.removeItem(at: target)
            throw RunError.failed("This image couldn't be converted.")
        }
    }
}

/// PDF conversion for dropped files. Office and iWork documents are exported by their own app (via AppleScript)
/// when it is installed, which keeps the layout. Images and plain text render on a background thread; rich text
/// lays out on the main thread because it needs AppKit's text view (tables, embedded images).
enum PDFFiles {
    /// `argv`: 1 = source POSIX path, 2 = destination POSIX path. Sandboxed Office apps only save to a Mac-style path.
    private static func script(_ exporter: PDFExporter) -> String {
        let paths = "set src to POSIX file (item 1 of argv)\nset dst to (POSIX file (item 2 of argv)) as text\n"
        let app = exporter.appName
        switch exporter {
        case .powerPoint:
            return "on run argv\n\(paths)tell application \"\(app)\"\nopen src\nset p to active presentation\nsave p in dst as save as PDF\nclose p saving no\nend tell\nend run"
        case .word:
            return "on run argv\n\(paths)tell application \"\(app)\"\nopen src\nset d to active document\nsave as d file name dst file format format PDF\nclose d saving no\nend tell\nend run"
        case .excel:
            return "on run argv\n\(paths)tell application \"\(app)\"\nopen src\nset w to active workbook\nsave workbook as w filename dst file format PDF file format\nclose w saving no\nend tell\nend run"
        case .pages, .numbers, .keynote:
            return "on run argv\n\(paths)tell application \"\(app)\"\nset d to open src\nexport d to file dst as PDF\nclose d saving no\nend tell\nend run"
        }
    }
    static func route(of url: URL) -> PDFRoute? {
        let type = try? url.resourceValues(forKeys: [.contentTypeKey]).contentType
        return PDFRoute.of(extension: url.pathExtension, isPDF: type?.conforms(to: .pdf) == true, isImage: type?.conforms(to: .image) == true,
                           isText: type?.conforms(to: .text) == true || type?.conforms(to: .sourceCode) == true,
                           installed: { NSWorkspace.shared.urlForApplication(withBundleIdentifier: $0.bundleID) != nil })
    }

    static func convert(_ source: URL, as route: PDFRoute, to target: URL) async throws {
        switch route {
        case .image: try await Task.detached(priority: .utility) { try image(source, to: target) }.value
        case .exporter(let exporter): try await export(source, with: exporter, to: target)
        case .plain:
            try await Task.detached(priority: .utility) {
                guard let data = try? Data(contentsOf: source),
                      let string = String(data: data, encoding: .utf8) ?? String(data: data, encoding: .isoLatin1) else {
                    throw RunError.failed("This document couldn't be read.")
                }
                try typeset(NSAttributedString(string: string, attributes: [.font: NSFont.monospacedSystemFont(ofSize: 10, weight: .regular)]), to: target)
            }.value
        case .richText:
            try await MainActor.run {
                guard let text = try? NSAttributedString(url: source, options: [:], documentAttributes: nil) else {
                    throw RunError.failed("This document couldn't be read.")
                }
                try render(text, to: target)
            }
        }
    }
    private static func image(_ source: URL, to target: URL) throws {
        guard let image = NSImage(contentsOf: source), let page = PDFPage(image: image) else {
            throw RunError.failed("This file is not a supported bitmap image.")
        }
        let document = PDFDocument(); document.insert(page, at: 0)
        guard document.write(to: target) else { throw RunError.failed("This file couldn't be converted to PDF.") }
    }
    private static func export(_ source: URL, with exporter: PDFExporter, to target: URL) async throws {
        do {
            _ = try await Command.run("/usr/bin/osascript", ["-e", script(exporter), source.path, target.path], timeout: 180)
        } catch {
            // Raw AppleScript errors mean nothing to people; nearly always the app lacks permission or folder access.
            try? FileManager.default.removeItem(at: target)
            throw RunError.failed("The app couldn't save the PDF here. Allow OpenNotch to control it and give it access to this folder.")
        }
        guard FileManager.default.fileExists(atPath: target.path) else {
            throw RunError.failed("The app couldn't save the PDF here. Allow OpenNotch to control it and give it access to this folder.")
        }
    }
    private static let paper = CGRect(x: 0, y: 0, width: 612, height: 792), margin: CGFloat = 54
    /// Plain text onto US Letter with 0.75" margins through Core Text, which is safe off the main thread.
    private static func typeset(_ text: NSAttributedString, to target: URL) throws {
        var box = paper
        guard let context = CGContext(target as CFURL, mediaBox: &box, nil) else { throw RunError.failed("This file couldn't be converted to PDF.") }
        let framesetter = CTFramesetterCreateWithAttributedString(text)
        let path = CGPath(rect: paper.insetBy(dx: margin, dy: margin), transform: nil)
        var start = 0
        repeat {
            context.beginPDFPage(nil)
            let frame = CTFramesetterCreateFrame(framesetter, CFRange(location: start, length: 0), path, nil)
            CTFrameDraw(frame, context)
            context.endPDFPage()
            let shown = CTFrameGetVisibleStringRange(frame).length
            guard shown > 0 else { break }
            start += shown
        } while start < text.length
        context.closePDF()
    }
    /// Rich text paginated by AppKit's text view onto US Letter with 0.75" margins.
    @MainActor private static func render(_ text: NSAttributedString, to target: URL) throws {
        let view = NSTextView(frame: NSRect(x: 0, y: 0, width: paper.width - margin * 2, height: 100))
        view.textStorage?.setAttributedString(text)
        view.textColor = .black; view.drawsBackground = false
        if let container = view.textContainer, let layout = view.layoutManager {
            layout.ensureLayout(for: container)
            view.frame.size.height = max(100, ceil(layout.usedRect(for: container).height) + 8)
        }
        let info = NSPrintInfo()
        info.paperSize = paper.size
        info.leftMargin = margin; info.rightMargin = margin; info.topMargin = margin; info.bottomMargin = margin
        info.jobDisposition = .save
        info.dictionary()[NSPrintInfo.AttributeKey.jobSavingURL] = target
        let operation = NSPrintOperation(view: view, printInfo: info)
        operation.showsPrintPanel = false; operation.showsProgressPanel = false
        guard operation.run(), FileManager.default.fileExists(atPath: target.path) else {
            throw RunError.failed("This file couldn't be converted to PDF.")
        }
    }
}

/// What each drop tile does with the dropped files. Everything is local and user-initiated;
/// Trash moves items to the Trash (recoverable), never deletes.
@MainActor enum DropActions {
    static func perform(_ tile: DropTile, urls: [URL], store: Store) {
        guard !urls.isEmpty else { return }
        switch tile {
        case .shelf: store.addFiles(urls)
        case .airDrop:
            guard let service = NSSharingService(named: .sendViaAirDrop), service.canPerform(withItems: urls) else { store.tell("AirDrop isn't available right now."); return }
            service.perform(withItems: urls)
        case .open: urls.forEach { NSWorkspace.shared.open($0) }
        case .trash:
            var moved = 0
            for url in urls { if (try? FileManager.default.trashItem(at: url, resultingItemURL: nil)) != nil { moved += 1 } }
            store.tell(moved == urls.count ? loc("Moved %@ to the Trash", moved == 1 ? loc("1 item") : loc("%d items", moved)) : loc("Some items couldn't be moved to the Trash"))
        case .zip: zip(urls, store: store)
        case .convert: convert(urls, store: store)
        case .pdf: toPDF(urls, store: store)
        case .copyTo: copyTo(urls, store: store)
        case .music:
            guard let music = NSWorkspace.shared.urlForApplication(withBundleIdentifier: "com.apple.Music") else { return }
            NSWorkspace.shared.open(urls, withApplicationAt: music, configuration: NSWorkspace.OpenConfiguration())
        case .iCloud:
            let drive = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Library/Mobile Documents/com~apple~CloudDocs", isDirectory: true)
            guard FileManager.default.fileExists(atPath: drive.path) else { store.tell("iCloud Drive isn't turned on for this Mac."); return }
            copy(urls, to: drive, store: store, label: "iCloud Drive")
        }
    }
    /// A free name next to `url` ("photo 2.jpg"), so an action never overwrites an existing file.
    nonisolated static func uniqueURL(_ url: URL) -> URL {
        var candidate = url, index = 2
        let base = url.deletingPathExtension().lastPathComponent, ext = url.pathExtension
        while FileManager.default.fileExists(atPath: candidate.path) {
            candidate = url.deletingLastPathComponent().appendingPathComponent(ext.isEmpty ? "\(base) \(index)" : "\(base) \(index).\(ext)"); index += 1
        }
        return candidate
    }
    /// One item: ditto archives it directly. Several (possibly from different folders, even with the same
    /// names): they are cloned into a private staging folder under unique names and that folder is archived,
    /// so every dropped file ends up in the archive and no name is read as a command-line option.
    private static func zip(_ urls: [URL], store: Store) {
        let folder = urls[0].deletingLastPathComponent()
        let destination = uniqueURL(folder.appendingPathComponent(urls.count == 1 ? urls[0].lastPathComponent + ".zip" : "Archive.zip"))
        Task {
            var staging: URL?
            defer { if let staging { try? FileManager.default.removeItem(at: staging) } }
            do {
                if urls.count == 1 {
                    _ = try await Command.run("/usr/bin/ditto", ["-c", "-k", "--sequesterRsrc", "--keepParent", urls[0].path, destination.path], timeout: 3600)
                } else {
                    let folder = FileManager.default.temporaryDirectory.appendingPathComponent("OpenNotch-zip-\(UUID().uuidString)", isDirectory: true)
                    staging = folder
                    try await Task.detached(priority: .utility) {
                        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
                        for url in urls { try FileManager.default.copyItem(at: url, to: uniqueURL(folder.appendingPathComponent(url.lastPathComponent))) }
                    }.value
                    _ = try await Command.run("/usr/bin/ditto", ["-c", "-k", "--sequesterRsrc", folder.path, destination.path], timeout: 3600)
                }
                store.tell(loc("Created %@", destination.lastPathComponent))
            } catch {
                // Never leave a half-written archive behind.
                try? FileManager.default.removeItem(at: destination)
                store.tell("Couldn't create the archive")
            }
        }
    }
    /// Saves a JPEG next to each image under a free name; originals are never touched.
    private static func convert(_ urls: [URL], store: Store) {
        let images = urls.filter { (try? $0.resourceValues(forKeys: [.contentTypeKey]).contentType?.conforms(to: .image)) == true }
        guard !images.isEmpty else { store.tell("To JPEG works with image files."); return }
        Task {
            let made = await Task.detached(priority: .utility) {
                images.filter { (try? ImageFiles.convert($0, to: uniqueURL($0.deletingPathExtension().appendingPathExtension("jpg")), type: .jpeg)) != nil }.count
            }.value
            store.tell(made == 0 ? "Couldn't convert those images" : "Saved \(made) JPEG\(made == 1 ? "" : "s") next to the originals")
        }
    }
    /// Saves a PDF next to each convertible file under a free name; originals are never touched.
    /// The notice repeats while a file converts, so a slow Office export never looks finished.
    private static func toPDF(_ urls: [URL], store: Store) {
        let jobs = urls.compactMap { url in PDFFiles.route(of: url).map { (url, $0) } }
        guard !jobs.isEmpty else { store.tell("To PDF doesn't support those file types."); return }
        Task {
            var made = 0, lastError: String?
            for (index, (url, route)) in jobs.enumerated() {
                let step = jobs.count == 1 ? loc("Converting to PDF…") : loc("Converting %d of %d to PDF…", index + 1, jobs.count)
                let message: String
                if case .exporter(let exporter) = route { message = step + " " + loc("%@ is exporting it.", exporter.appName) } else { message = step }
                let progress = Task { @MainActor in
                    while !Task.isCancelled {
                        store.tell(message)
                        try? await Task.sleep(nanoseconds: UInt64((PeekLayout.noticeSeconds - 0.5) * 1_000_000_000))
                    }
                }
                let target = uniqueURL(url.deletingPathExtension().appendingPathExtension("pdf"))
                do { try await PDFFiles.convert(url, as: route, to: target); made += 1 } catch {
                    try? FileManager.default.removeItem(at: target); lastError = error.localizedDescription
                }
                progress.cancel()
            }
            if made == 0 { store.tell(lastError ?? "Couldn't convert those files") }
            else if made < jobs.count { store.tell(loc("Saved %d of %d PDFs next to the originals", made, jobs.count)) }
            else { store.tell(made == 1 ? loc("Saved 1 PDF next to the originals") : loc("Saved %d PDFs next to the originals", made)) }
        }
    }
    private static func copyTo(_ urls: [URL], store: Store) {
        let panel = NSOpenPanel()
        panel.canChooseFiles = false; panel.canChooseDirectories = true; panel.canCreateDirectories = true; panel.prompt = "Copy Here"
        NSApp.activate(ignoringOtherApps: true)
        guard panel.runModal() == .OK, let folder = panel.url else { return }
        copy(urls, to: folder, store: store, label: folder.lastPathComponent)
    }
    /// Copies off the main thread: a big folder or a slow network volume must not freeze the notch.
    private static func copy(_ urls: [URL], to folder: URL, store: Store, label: String) {
        store.tell(loc("Copying to %@…", label))
        Task {
            let copied = await Task.detached(priority: .utility) {
                urls.filter { (try? FileManager.default.copyItem(at: $0, to: uniqueURL(folder.appendingPathComponent($0.lastPathComponent)))) != nil }.count
            }.value
            store.tell(copied == urls.count ? loc("Copied to %@", label) : loc("Copied %d of %d to %@", copied, urls.count, label))
        }
    }
    /// Reads file URLs from drop providers, then calls back on the main actor.
    static func loadURLs(_ providers: [NSItemProvider], _ completion: @escaping @MainActor ([URL]) -> Void) {
        let group = DispatchGroup(); let lock = NSLock(); var urls: [URL] = []
        for provider in providers {
            group.enter()
            provider.loadItem(forTypeIdentifier: UTType.fileURL.identifier, options: nil) { item, _ in
                let url = (item as? Data).flatMap { URL(dataRepresentation: $0, relativeTo: nil) } ?? (item as? URL)
                if let url { lock.lock(); urls.append(url); lock.unlock() }
                group.leave()
            }
        }
        group.notify(queue: .main) { MainActor.assumeIsolated { completion(urls) } }
    }
}

/// Grid of drop tiles shown while files are dragged over the open notch.
struct DropTilesView: View {
    @ObservedObject var store: Store
    @Binding var hovering: DropTile?
    var body: some View {
        let tiles = DropTile.visible(store.state.preferences.dropTiles)
        let rows = min(2, max(1, store.state.preferences.dropTileRows ?? 1))
        let perRow = Int((Double(tiles.count) / Double(rows)).rounded(.up))
        VStack(spacing: 8) {
            ForEach(0..<rows, id: \.self) { row in
                HStack(spacing: 8) {
                    ForEach(tiles.dropFirst(row * perRow).prefix(perRow)) { tile in tileView(tile) }
                }
            }
        }
    }
    private func tileView(_ tile: DropTile) -> some View {
        let active = hovering == tile
        return VStack(spacing: 6) {
            Image(systemName: tile.symbol).font(.system(size: 20, weight: .medium))
            Text(tile.title).font(.system(size: 11, weight: .semibold))
        }.frame(maxWidth: .infinity, maxHeight: .infinity)
            .foregroundStyle(active ? Theme.onAccent : .white.opacity(0.8))
            .background(active ? AnyShapeStyle(Theme.accent) : AnyShapeStyle(Theme.tile), in: RoundedRectangle(cornerRadius: Theme.paneRadius, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: Theme.paneRadius, style: .continuous).strokeBorder(active ? Theme.accent : .white.opacity(0.12), style: StrokeStyle(lineWidth: 1, dash: active ? [] : [4])))
            .scaleEffect(active ? 1.04 : 1)
            .notchAnimation(.spring(response: 0.22, dampingFraction: 0.8), value: active)
            .onDrop(of: [UTType.fileURL], isTargeted: Binding(get: { hovering == tile }, set: { inside in
                if inside { hovering = tile } else if hovering == tile { hovering = nil }
            })) { providers in
                DropActions.loadURLs(providers) { urls in DropActions.perform(tile, urls: urls, store: store) }
                return true
            }
    }
}
