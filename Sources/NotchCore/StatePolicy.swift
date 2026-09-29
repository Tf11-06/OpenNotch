import Foundation

extension Preferences {
    public static let defaultLaunchers = ["com.apple.finder", "com.apple.Safari", "com.apple.Notes", "com.apple.systempreferences"]
    public var launchers: [String] {
        let chosen = launcherBundleIDs ?? Self.defaultLaunchers
        return Array(chosen.prefix(4)) + Array(Self.defaultLaunchers.dropFirst(min(4, chosen.count)))
    }
    public var dailyWaterGoal: Int { min(30, max(1, waterGoal ?? 8)) }
    public var dailyBreakGoal: Int { min(30, max(1, breakGoal ?? 6)) }
    public var dailyMindfulGoal: Int { min(120, max(1, mindfulGoalMinutes ?? 5)) }
}

/// Normalize known values without discarding an otherwise readable saved file.
public enum StatePolicy {
    public static func modules(_ modules: [Module]) -> [Module] {
        var seen = Set<Module>()
        let result = modules.filter { seen.insert($0).inserted }
        return result.isEmpty ? [.dashboard] : result
    }
    public static func normalize(_ state: inout SavedState) {
        state.preferences.modules = modules(state.preferences.modules)
        if !state.preferences.modules.contains(state.preferences.defaultModule) {
            state.preferences.defaultModule = state.preferences.modules[0]
        }
        let width = state.preferences.width
        state.preferences.width = width.isFinite ? min(NotchLayout.maxDashboardWidth, max(NotchLayout.minDashboardWidth, width)) : NotchLayout.defaultDashboardWidth
        if (state.preferences.layoutRevision ?? 0) < 1 {
            if state.preferences.width == 940 { state.preferences.width = NotchLayout.defaultDashboardWidth }
            state.preferences.layoutRevision = 1
        }
        for index in state.preferences.profiles.indices {
            state.preferences.profiles[index].modules = modules(state.preferences.profiles[index].modules)
            if let hour = state.preferences.profiles[index].startHour, !(0...23).contains(hour) {
                state.preferences.profiles[index].startHour = nil
            }
        }
    }
    /// Moves `dragged` to sit just before `target` (or to the end when `target` is nil). Only shown modules are
    /// reordered; a dragged module that is hidden, or one dropped on itself, leaves the order alone.
    public static func move(_ modules: [Module], _ dragged: Module, before target: Module?) -> [Module] {
        guard modules.contains(dragged), dragged != target else { return modules }
        var result = modules.filter { $0 != dragged }
        if let target, let index = result.firstIndex(of: target) { result.insert(dragged, at: index) } else { result.append(dragged) }
        return result
    }
    public static func scheduledProfile(_ profiles: [Profile], hour: Int) -> Profile? {
        let scheduled = profiles.enumerated().filter { $0.element.startHour.map { (0...23).contains($0) } == true }
            .sorted {
                let lhs = $0.element.startHour ?? 0, rhs = $1.element.startHour ?? 0
                return lhs == rhs ? $0.offset < $1.offset : lhs < rhs
            }.map(\.element)
        return scheduled.last { ($0.startHour ?? 0) <= hour } ?? scheduled.last
    }
}
