import XCTest
@testable import LaterDo

final class TodoItemTests: XCTestCase {
    func testNormalizedTextTrimsWhitespaceAndNewlines() {
        XCTAssertEqual(TodoItem.normalizedText("  买牛奶\n"), "买牛奶")
    }

    func testDisplayTextKeepsShortTextUnchanged() {
        XCTAssertEqual(TodoItem(text: "写一封邮件").displayText, "写一封邮件")
    }

    func testDisplayTextUsesEllipsisAfter24Characters() {
        let item = TodoItem(text: String(repeating: "字", count: 25))
        XCTAssertEqual(item.displayText.count, 25)
        XCTAssertTrue(item.displayText.hasSuffix("…"))
    }
}
