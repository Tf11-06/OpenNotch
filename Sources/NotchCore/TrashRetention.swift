import Foundation

/// How long trashed tasks and notes are kept before the app deletes them for good.
public enum TrashRetention {
    public static let days = 30
    public static let interval: TimeInterval = TimeInterval(days) * 86400

    /// True once an item has sat in the Trash for the full retention period. Live items (nil) never expire.
    public static func isExpired(deletedAt: Date?, now: Date) -> Bool {
        guard let deletedAt else { return false }
        return now.timeIntervalSince(deletedAt) >= interval
    }

    /// Whole days until the item is deleted, rounded up, so something trashed just now shows the full 30.
    public static func daysLeft(deletedAt: Date, now: Date) -> Int {
        let remaining = deletedAt.addingTimeInterval(interval).timeIntervalSince(now)
        return max(0, Int((remaining / 86400).rounded(.up)))
    }
}
