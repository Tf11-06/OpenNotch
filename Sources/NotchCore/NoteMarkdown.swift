import Foundation

/// Light formatting for notes: the note stays plain text (Markdown), a toolbar edits it, and a preview renders it.
public enum NoteMarkdown {
    public enum Style: String, CaseIterable { case bold, italic, code, heading, bullet, checkbox, quote }

    public struct Edit: Equatable {
        /// Replace `range` of the text with `text`, then select `selection`.
        public var range: NSRange
        public var text: String
        public var selection: NSRange
    }

    /// The edit that applies (or removes) a style at a selection. Inline styles wrap the selection (or drop a
    /// caret between markers); line styles toggle a prefix on every selected line.
    public static func edit(_ style: Style, in source: String, selection: NSRange) -> Edit {
        let text = source as NSString
        let selection = NSRange(location: min(selection.location, text.length), length: min(selection.length, max(0, text.length - min(selection.location, text.length))))
        switch style {
        case .bold: return wrap("**", in: text, selection)
        case .italic: return wrap("*", in: text, selection)
        case .code: return wrap("`", in: text, selection)
        case .heading: return prefix("# ", in: text, selection, matching: ["### ", "## ", "# "])
        case .bullet: return prefix("- ", in: text, selection, matching: ["- [ ] ", "- [x] ", "- "])
        case .checkbox: return prefix("- [ ] ", in: text, selection, matching: ["- [ ] ", "- [x] ", "- "], removing: ["- [ ] ", "- [x] "])
        case .quote: return prefix("> ", in: text, selection, matching: ["> "])
        }
    }

    private static func wrap(_ marker: String, in text: NSString, _ selection: NSRange) -> Edit {
        let count = (marker as NSString).length
        let inner = text.substring(with: selection)
        // Already wrapped by markers just outside the selection: unwrap.
        if selection.location >= count, selection.location + selection.length + count <= text.length,
           text.substring(with: NSRange(location: selection.location - count, length: count)) == marker,
           text.substring(with: NSRange(location: selection.location + selection.length, length: count)) == marker,
           !(marker == "*" && isPartOfBold(text, selection)) {
            return Edit(range: NSRange(location: selection.location - count, length: selection.length + 2 * count), text: inner,
                        selection: NSRange(location: selection.location - count, length: selection.length))
        }
        let wrapped = marker + inner + marker
        return Edit(range: selection, text: wrapped, selection: NSRange(location: selection.location + count, length: selection.length))
    }
    private static func isPartOfBold(_ text: NSString, _ selection: NSRange) -> Bool {
        selection.location >= 2 && text.substring(with: NSRange(location: selection.location - 2, length: 2)) == "**"
    }

    private static func prefix(_ marker: String, in text: NSString, _ selection: NSRange, matching known: [String], removing only: [String]? = nil) -> Edit {
        let lines = text.lineRange(for: selection)
        let block = text.substring(with: lines)
        if block.isEmpty {   // an empty line or document: start the list item
            return Edit(range: lines, text: marker, selection: NSRange(location: lines.location + (marker as NSString).length, length: 0))
        }
        var parts = block.components(separatedBy: "\n")
        let trailing = parts.last == "" ? parts.removeLast() : nil
        let nonEmpty = parts.filter { !$0.isEmpty }
        // Toggle off when every non-empty line already has this style's prefix.
        let ownPrefixes = only ?? [marker]
        let allHave = !nonEmpty.isEmpty && nonEmpty.allSatisfy { line in ownPrefixes.contains(where: line.hasPrefix) }
        let result = parts.map { line -> String in
            if line.isEmpty { return line }
            if allHave, let own = ownPrefixes.first(where: line.hasPrefix) { return String(line.dropFirst(own.count)) }
            let cleaned = known.first(where: line.hasPrefix).map { String(line.dropFirst($0.count)) } ?? line
            return marker + cleaned
        }
        let replacement = result.joined(separator: "\n") + (trailing != nil ? "\n" : "")
        return Edit(range: lines, text: replacement, selection: NSRange(location: lines.location, length: (replacement as NSString).length - (trailing != nil ? 1 : 0)))
    }

    // MARK: Rendering

    public enum Block: Equatable {
        case heading(level: Int, text: String)
        case bullet(text: String)
        case checkbox(checked: Bool, text: String, line: Int)
        case quote(text: String)
        case code(text: String)
        case paragraph(text: String)
        case blank
    }

    public static func blocks(_ source: String) -> [Block] {
        var blocks: [Block] = []
        var inFence = false; var fence: [String] = []
        for (index, raw) in source.components(separatedBy: "\n").enumerated() {
            let line = raw
            if line.hasPrefix("```") {
                if inFence { blocks.append(.code(text: fence.joined(separator: "\n"))); fence = [] }
                inFence.toggle(); continue
            }
            if inFence { fence.append(line); continue }
            if line.trimmingCharacters(in: .whitespaces).isEmpty { blocks.append(.blank); continue }
            if let level = ["### ", "## ", "# "].first(where: line.hasPrefix) { blocks.append(.heading(level: level.count - 1, text: String(line.dropFirst(level.count)))) }
            else if line.hasPrefix("- [ ] ") { blocks.append(.checkbox(checked: false, text: String(line.dropFirst(6)), line: index)) }
            else if line.hasPrefix("- [x] ") || line.hasPrefix("- [X] ") { blocks.append(.checkbox(checked: true, text: String(line.dropFirst(6)), line: index)) }
            else if line.hasPrefix("- ") || line.hasPrefix("* ") { blocks.append(.bullet(text: String(line.dropFirst(2)))) }
            else if line.hasPrefix("> ") { blocks.append(.quote(text: String(line.dropFirst(2)))) }
            else { blocks.append(.paragraph(text: line)) }
        }
        if inFence { blocks.append(.code(text: fence.joined(separator: "\n"))) }
        // Collapse runs of blanks and drop leading/trailing ones.
        var cleaned: [Block] = []
        for block in blocks where !(block == .blank && (cleaned.last == .blank || cleaned.isEmpty)) { cleaned.append(block) }
        if cleaned.last == .blank { cleaned.removeLast() }
        return cleaned
    }

    /// Flips a `- [ ]` / `- [x]` line in the source; other lines are left alone.
    public static func toggleCheckbox(in source: String, line: Int) -> String {
        var lines = source.components(separatedBy: "\n")
        guard lines.indices.contains(line) else { return source }
        if lines[line].hasPrefix("- [ ] ") { lines[line] = "- [x] " + lines[line].dropFirst(6) }
        else if lines[line].hasPrefix("- [x] ") || lines[line].hasPrefix("- [X] ") { lines[line] = "- [ ] " + lines[line].dropFirst(6) }
        return lines.joined(separator: "\n")
    }

    // MARK: Apple Notes

    /// HTML for Apple Notes (which takes a small HTML subset); everything user-typed is escaped.
    public static func html(title: String, body: String) -> String {
        func escape(_ text: String) -> String {
            text.replacingOccurrences(of: "&", with: "&amp;").replacingOccurrences(of: "<", with: "&lt;").replacingOccurrences(of: ">", with: "&gt;")
        }
        func inline(_ text: String) -> String {
            var out = escape(text)
            for (pattern, open, close) in [("\\*\\*(.+?)\\*\\*", "<b>", "</b>"), ("\\*(.+?)\\*", "<i>", "</i>"), ("`(.+?)`", "<tt>", "</tt>")] {
                out = out.replacingOccurrences(of: pattern, with: "\(open)$1\(close)", options: .regularExpression)
            }
            return out
        }
        var html = "<div><h1>\(escape(title))</h1></div>"
        var listOpen = false
        func closeList() { if listOpen { html += "</ul>"; listOpen = false } }
        for block in blocks(body) {
            switch block {
            case .bullet(let text): if !listOpen { html += "<ul>"; listOpen = true }; html += "<li>\(inline(text))</li>"
            case .checkbox(let checked, let text, _): if !listOpen { html += "<ul>"; listOpen = true }; html += "<li>\(checked ? "☑" : "☐") \(inline(text))</li>"
            case .heading(let level, let text): closeList(); html += "<h\(min(3, level + 1))>\(inline(text))</h\(min(3, level + 1))>"
            case .quote(let text): closeList(); html += "<blockquote>\(inline(text))</blockquote>"
            case .code(let text): closeList(); html += "<pre>\(escape(text))</pre>"
            case .paragraph(let text): closeList(); html += "<div>\(inline(text))</div>"
            case .blank: closeList(); html += "<div><br></div>"
            }
        }
        closeList()
        return html
    }
}
