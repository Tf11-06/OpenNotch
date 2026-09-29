import Foundation

/// A saved choice (module, widget, animation…) that a newer build may have added. An older build reading
/// that save skips or replaces the value it doesn't know instead of failing the whole file, so rolling back
/// never resets everyone's notes, todos and settings.
public protocol RollbackSafeEnum: RawRepresentable, Codable, CaseIterable where RawValue == String {
    /// Stands in for an unknown value in a required (non-optional) field.
    static var decodingFallback: Self { get }
    /// Stands in for an unknown value at a position in a list; nil drops it. Lists whose positions mean
    /// something (dashboard slots) keep their length this way.
    static func decodingFallback(at index: Int) -> Self?
}
extension RollbackSafeEnum {
    public static var decodingFallback: Self { allCases.first! }
    public static func decodingFallback(at index: Int) -> Self? { nil }
    static func lossy(_ raw: [String]) -> [Self] {
        raw.enumerated().compactMap { Self(rawValue: $1) ?? decodingFallback(at: $0) }
    }
}

// Synthesized Codable picks these overloads (more specific than the generic Decodable ones) for every
// RollbackSafeEnum property, single or list, required or optional.
extension KeyedDecodingContainer {
    public func decode<T: RollbackSafeEnum>(_ type: T.Type, forKey key: Key) throws -> T {
        T(rawValue: try decode(String.self, forKey: key)) ?? T.decodingFallback
    }
    public func decodeIfPresent<T: RollbackSafeEnum>(_ type: T.Type, forKey key: Key) throws -> T? {
        try decodeIfPresent(String.self, forKey: key).flatMap(T.init(rawValue:))
    }
    public func decode<T: RollbackSafeEnum>(_ type: [T].Type, forKey key: Key) throws -> [T] {
        T.lossy(try decode([String].self, forKey: key))
    }
    public func decodeIfPresent<T: RollbackSafeEnum>(_ type: [T].Type, forKey key: Key) throws -> [T]? {
        try decodeIfPresent([String].self, forKey: key).map(T.lossy)
    }
}

extension Module: RollbackSafeEnum { public static var decodingFallback: Module { .dashboard } }
extension FocusPhase: RollbackSafeEnum {}
extension HoverDelay: RollbackSafeEnum {}
extension Deactivation: RollbackSafeEnum {}
extension OpenAnimation: RollbackSafeEnum {}
extension HideSpeed: RollbackSafeEnum {}
extension CollapsedActivity: RollbackSafeEnum {}
extension ActivityTransition: RollbackSafeEnum {}
extension DropTile: RollbackSafeEnum {}
extension DashboardWidget: RollbackSafeEnum {
    public static func decodingFallback(at index: Int) -> DashboardWidget? {
        defaultSlots.indices.contains(index) ? defaultSlots[index] : nil
    }
}
extension QuickToggle: RollbackSafeEnum {}
extension LauncherItem.Kind: RollbackSafeEnum {}
extension CodeHost: RollbackSafeEnum {}
extension CodeFilter: RollbackSafeEnum {}
