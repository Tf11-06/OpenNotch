import Foundation

/// Manual ordering for the to-do list. The list on screen is usually a filtered slice of `SavedState.todos`
/// (status filter, date chip, search), so a drag has to reorder the visible rows while hidden and trashed
/// tasks keep their places.
public enum TodoOrder {
    /// Moves `moving` onto the position of `target` among the `visible` rows and returns the new full list.
    /// Visible tasks fill, in their new order, the slots that visible tasks already held; every other task stays put.
    /// Dragging down puts the task after `target`, dragging up puts it before, so it takes the target's place.
    public static func reorder(_ todos: [Todo], visible: [UUID], moving: UUID, onto target: UUID) -> [Todo] {
        guard moving != target,
              let from = visible.firstIndex(of: moving),
              let to = visible.firstIndex(of: target) else { return todos }
        var order = visible
        order.remove(at: from)
        order.insert(moving, at: to)
        return arrange(todos, visible: visible, order: order)
    }

    /// Rewrites the full list so the `visible` tasks appear in the order the screen shows them.
    /// Used on the first drag, when the screen was sorted by due date and the stored order was not.
    public static func adopt(_ todos: [Todo], visibleOrder: [UUID]) -> [Todo] {
        arrange(todos, visible: visibleOrder, order: visibleOrder)
    }

    private static func arrange(_ todos: [Todo], visible: [UUID], order: [UUID]) -> [Todo] {
        let members = Set(visible)
        let byID = Dictionary(todos.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        guard order.allSatisfy({ byID[$0] != nil }) else { return todos }
        var queue = order.makeIterator()
        return todos.map { todo in
            guard members.contains(todo.id), let next = queue.next() else { return todo }
            return byID[next] ?? todo
        }
    }
}
