# TextSearchKit

**A search bar for a UIKit text view that highlights matches as you type, counts them, and steps through them.**

[![CI](https://github.com/A-bv/TextSearchKit/actions/workflows/ci.yml/badge.svg)](https://github.com/A-bv/TextSearchKit/actions/workflows/ci.yml)
![Swift 5.9](https://img.shields.io/badge/Swift-5.9-F05138?logo=swift&logoColor=white)
![iOS 13+](https://img.shields.io/badge/iOS-13%2B-007AFF?logo=apple&logoColor=white)
![SPM](https://img.shields.io/badge/SPM-compatible-success)
[![License: MIT](https://img.shields.io/badge/License-MIT-lightgrey)](LICENSE)

For apps that still support iOS 15 or earlier. Since iOS 16, UIKit has [its own find bar](https://developer.apple.com/documentation/uikit/uifindinteraction).

<p align="center">
  <img src=".github/demo.gif" alt="Typing a query and stepping through highlighted matches" width="380">
</p>

## Install

In Xcode, **File ▸ Add Package Dependencies…** and paste:

```
https://github.com/A-bv/TextSearchKit
```

## Usage

Attach the bar to your text view, then place the bar and its results label in your layout:

```swift
import UIKit
import TextSearchKit

final class ViewController: UIViewController {
    private let textView = UITextView()
    private let searchBar = TextSearchBar()

    override func viewDidLoad() {
        super.viewDidLoad()
        searchBar.attach(to: textView)

        let stack = UIStackView(arrangedSubviews: [searchBar, textView, searchBar.resultsLabel])
        stack.axis = .vertical
        stack.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(stack)

        NSLayoutConstraint.activate([
            stack.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor),
            stack.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            stack.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            // Stop above the keyboard, so it doesn't cover the matches.
            // This needs iOS 15. On iOS 13 and 14, use the keyboard notifications.
            stack.bottomAnchor.constraint(equalTo: view.keyboardLayoutGuide.topAnchor),
        ])
    }
}
```

The user taps the magnifying glass to open the bar. You can also drive it in code:

```swift
searchBar.search("term")       // opens the bar and searches
searchBar.nextMatch()          // after the last match, goes back to the first
searchBar.previousMatch()
searchBar.endSearch()          // closes the bar and clears the highlight

searchBar.onActiveChange = { isOpen in print(isOpen) }
print(searchBar.currentMatchNumber ?? 0, searchBar.matchCount)   // e.g. 2 5
```

### Keyboard shortcuts

`Cmd+F` opens the search, `Cmd+G` and `Cmd+Shift+G` step through the matches. Add them to your view controller:

```swift
override var keyCommands: [UIKeyCommand]? { searchBar.searchKeyCommands }

@objc func beginSearch() { searchBar.beginSearch() }
@objc func nextMatch() { searchBar.nextMatch() }
@objc func previousMatch() { searchBar.previousMatch() }
```

### Highlight without the bar

```swift
textView.highlight(query: "swift")     // highlight every match, returns the ranges
textView.highlight(query: "")          // clear the highlight
textView.matchPositions(for: "swift")
textView.scrollToFirstMatch(of: "swift")
```

Clear the highlight before you change the text. With the bar, call `endSearch()` first.

## Customization

```swift
let searchBar = TextSearchBar(configuration: .init(
    placeholder: "Find",
    accentColor: .systemIndigo,
    keyboardType: .default
))
```

The accent color tints the buttons and the highlight.

## Behavior

- **Matching:** ignores upper and lower case, but not accents: `e` does not find `é`.
- **Highlight:** colors every match and underlines the current one, then restores the original style when the search ends.
- **Editing:** pauses during a search.
- **VoiceOver:** reads each match with a few words around it. The Headings rotor jumps to the open search bar.

## Accessibility

**Grade: 2/3.** Every WCAG 2.1 AA criterion reviewed on December 29, 2026, with no known problem left.

**To reach 3/3:** listen to it with VoiceOver.

## Localization

In English and French. iOS shows French only if your app supports French, or sets `CFBundleAllowMixedLocalizations`.

## Architecture

The code has two parts:

- **Engine:** finds the matches and colors them. It works without the bar.
- **Bar:** shows the search field and its buttons, and asks the Engine for the matches as the user types.

The Engine never changes the text itself: before coloring a match, it saves the match's own style, so nothing is lost.

## Tests

```sh
xcodebuild test -scheme TextSearchKit -destination 'platform=iOS Simulator,name=iPhone 17'
```

The tests cover the matching, the highlight and its contrast, and the bar. They don't press the keyboard shortcuts.

## License

MIT. See [LICENSE](LICENSE).
