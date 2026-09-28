import Foundation
import CoreGraphics

/// A window layout drawn by the user: a rectangle as fractions of the usable screen (0...1, top-left origin).
public struct CustomSnapZone: Codable, Identifiable, Equatable {
    public var id: UUID
    public var name: String
    public var x: Double, y: Double, width: Double, height: Double
    public init(id: UUID = UUID(), name: String, x: Double, y: Double, width: Double, height: Double) {
        self.id = id; self.name = name; self.x = x; self.y = y; self.width = width; self.height = height
    }
    /// The id used in the list of zones shown while dragging (built-in layouts use their own names).
    public var zoneID: String { "custom-" + id.uuidString }
    public var rect: CGRect { CGRect(x: x, y: y, width: width, height: height) }
    public var displayName: String {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? loc("Custom zone") : trimmed
    }

    /// Smallest side of a zone (a tenth of the screen), so a stray click doesn't make an unusable sliver.
    public static let minimumSide = 0.1
    public static let grid = 0.05
    public static let limit = 6

    /// The zone dragged out between two points (fractions of the screen), snapped to a 5% grid and kept inside
    /// the screen. Nil when it would be smaller than the minimum in either direction.
    public static func drawn(from start: (x: Double, y: Double), to end: (x: Double, y: Double), name: String) -> CustomSnapZone? {
        func snap(_ value: Double) -> Double { (min(1, max(0, value)) / grid).rounded() * grid }
        let left = snap(min(start.x, end.x)), right = snap(max(start.x, end.x))
        let top = snap(min(start.y, end.y)), bottom = snap(max(start.y, end.y))
        guard right - left >= minimumSide - 1e-9, bottom - top >= minimumSide - 1e-9 else { return nil }
        return CustomSnapZone(name: name, x: left, y: top, width: right - left, height: bottom - top)
    }
    /// A saved zone with impossible numbers (from a hand-edited or damaged file) is ignored rather than trusted.
    public var isValid: Bool {
        [x, y, width, height].allSatisfy(\.isFinite) && x >= 0 && y >= 0 && width >= Self.minimumSide - 1e-9 && height >= Self.minimumSide - 1e-9
            && x + width <= 1 + 1e-9 && y + height <= 1 + 1e-9
    }
}
