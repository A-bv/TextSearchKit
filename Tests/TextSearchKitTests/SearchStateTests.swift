import XCTest
@testable import TextSearchKit

/// The search navigation on its own, with no bar or view, as a counterpart to the
/// end-to-end tests that drive the same logic through `TextSearchBar`.
final class SearchStateTests: XCTestCase {
    private func match(_ location: Int, _ length: Int = 3) -> MatchResult {
        MatchResult(range: NSRange(location: location, length: length))
    }

    func testEmpty_hasNoCurrentMatchAndMovesDoNothing() {
        var state = SearchState()
        XCTAssertTrue(state.isEmpty)
        XCTAssertEqual(state.count, 0)
        XCTAssertNil(state.current)
        XCTAssertNil(state.currentNumber)
        state.moveToNext()
        state.moveToPrevious()
        XCTAssertEqual(state.currentIndex, 0)
        XCTAssertNil(state.current)
    }

    func testNext_stepsThenWrapsPastTheLastBackToTheFirst() {
        var state = SearchState()
        state.reset(matches: [match(0), match(10), match(20)], text: "abc")
        XCTAssertEqual(state.currentNumber, 1)
        state.moveToNext()
        XCTAssertEqual(state.currentNumber, 2)
        state.moveToNext()
        XCTAssertEqual(state.currentNumber, 3)
        state.moveToNext()
        XCTAssertEqual(state.currentNumber, 1) // wrapped to the first
    }

    func testPrevious_fromTheFirstWrapsBackToTheLast() {
        var state = SearchState()
        state.reset(matches: [match(0), match(10), match(20)], text: "abc")
        state.moveToPrevious()
        XCTAssertEqual(state.currentNumber, 3) // wrapped to the last
        state.moveToPrevious()
        XCTAssertEqual(state.currentNumber, 2)
    }

    func testReset_forANewSearchPointsBackAtTheFirstMatch() {
        var state = SearchState()
        state.reset(matches: [match(0), match(10), match(20)], text: "first")
        state.moveToNext()
        state.moveToNext()
        XCTAssertEqual(state.currentNumber, 3)

        state.reset(matches: [match(5), match(15)], text: "second")
        XCTAssertEqual(state.currentNumber, 1) // the current match resets
        XCTAssertEqual(state.count, 2)
        XCTAssertEqual(state.text, "second")
    }
}
