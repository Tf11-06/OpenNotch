import XCTest
@testable import NotchCore

final class TodoOrderTests: XCTestCase {
    private func make(_ titles: [String]) -> [Todo] { titles.map { Todo(title: $0) } }
    private func titles(_ todos: [Todo]) -> [String] { todos.map(\.title) }

    func testDraggingDownTakesTheTargetsPlace() {
        let todos = make(["A", "B", "C", "D"])
        let result = TodoOrder.reorder(todos, visible: todos.map(\.id), moving: todos[0].id, onto: todos[2].id)
        XCTAssertEqual(titles(result), ["B", "C", "A", "D"])
    }
    func testDraggingUpTakesTheTargetsPlace() {
        let todos = make(["A", "B", "C", "D"])
        let result = TodoOrder.reorder(todos, visible: todos.map(\.id), moving: todos[3].id, onto: todos[1].id)
        XCTAssertEqual(titles(result), ["A", "D", "B", "C"])
    }
    func testDroppingOnItselfOrAnUnknownRowChangesNothing() {
        let todos = make(["A", "B", "C"])
        XCTAssertEqual(TodoOrder.reorder(todos, visible: todos.map(\.id), moving: todos[1].id, onto: todos[1].id), todos)
        XCTAssertEqual(TodoOrder.reorder(todos, visible: todos.map(\.id), moving: todos[1].id, onto: UUID()), todos)
        XCTAssertEqual(TodoOrder.reorder(todos, visible: todos.map(\.id), moving: UUID(), onto: todos[1].id), todos)
    }
    func testHiddenTasksKeepTheirSlots() {
        var todos = make(["A", "done-B", "C", "trashed-D", "E"])
        todos[1].completed = true
        todos[3].deletedAt = Date()
        let visible = [todos[0].id, todos[2].id, todos[4].id]
        let result = TodoOrder.reorder(todos, visible: visible, moving: todos[4].id, onto: todos[0].id)
        XCTAssertEqual(titles(result), ["E", "done-B", "A", "trashed-D", "C"])
    }
    func testAdoptWritesTheOnScreenOrderIntoTheList() {
        let todos = make(["A", "B", "C", "D"])
        let screen = [todos[2].id, todos[0].id, todos[3].id]   // sorted by due date, B hidden by a filter
        let result = TodoOrder.adopt(todos, visibleOrder: screen)
        XCTAssertEqual(titles(result), ["C", "B", "A", "D"])
    }
    func testNothingIsLostOrDuplicated() {
        let todos = make(["A", "B", "C", "D", "E"])
        let result = TodoOrder.reorder(todos, visible: todos.map(\.id), moving: todos[1].id, onto: todos[4].id)
        XCTAssertEqual(Set(result.map(\.id)), Set(todos.map(\.id)))
        XCTAssertEqual(result.count, todos.count)
    }
    func testStaleVisibleIDsLeaveTheListUntouched() {
        let todos = make(["A", "B"])
        let result = TodoOrder.reorder(todos, visible: [todos[0].id, UUID()], moving: todos[0].id, onto: todos[1].id)
        XCTAssertEqual(result, todos)
    }
}
