import Foundation

/// The matches of one search and which one is current, with no view in it. The bar runs
/// the search, hands the ranges and the text they were found in to `reset`, then reads
/// back the current match and the counts. Next and previous wrap around the ends.
struct SearchState {
    /// Every match of the current query, in order.
    private(set) var matches: [MatchResult] = []
    /// The text the matches were found in, so the bar can tell when its cached matches
    /// have gone stale against a changed text view.
    private(set) var text = ""
    /// The index of the current match within `matches`.
    private(set) var currentIndex = 0

    /// Whether there are no matches.
    var isEmpty: Bool { matches.isEmpty }
    /// How many matches the current query has.
    var count: Int { matches.count }
    /// The current match's 1-based position, or `nil` when there are no matches.
    var currentNumber: Int? { matches.isEmpty ? nil : currentIndex + 1 }
    /// The current match, or `nil` when there are no matches.
    var current: MatchResult? { matches.isEmpty ? nil : matches[currentIndex] }

    /// Replace the matches with those of a new search and point at the first one.
    mutating func reset(matches: [MatchResult], text: String) {
        self.matches = matches
        self.text = text
        currentIndex = 0
    }

    /// Clear the matches, as when the search closes.
    mutating func clear() {
        matches = []
        text = ""
        currentIndex = 0
    }

    /// Move to the next match, wrapping to the first after the last. No effect when empty.
    mutating func moveToNext() {
        guard !matches.isEmpty else { return }
        currentIndex = (currentIndex + 1) % matches.count
    }

    /// Move to the previous match, wrapping to the last before the first. No effect when empty.
    mutating func moveToPrevious() {
        guard !matches.isEmpty else { return }
        currentIndex = (currentIndex - 1 + matches.count) % matches.count
    }
}
