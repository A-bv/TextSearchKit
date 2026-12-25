# TextSearchKit

A drop-in find-and-highlight bar for `UITextView`. Attach `TextSearchBar` to any text view: it highlights matches as you type, counts them, and steps through them. No dependencies.

[![CI](https://github.com/A-bv/TextSearchKit/actions/workflows/ci.yml/badge.svg)](https://github.com/A-bv/TextSearchKit/actions/workflows/ci.yml)
![Swift 5.9](https://img.shields.io/badge/Swift-5.9-F05138?logo=swift&logoColor=white)
![iOS 13+](https://img.shields.io/badge/iOS-13%2B-007AFF?logo=apple&logoColor=white)
![SPM](https://img.shields.io/badge/SPM-compatible-success)
[![License: MIT](https://img.shields.io/badge/License-MIT-lightgrey)](LICENSE)

<p align="center">
  <img src=".github/demo.gif" alt="Typing a query and stepping through highlighted matches" width="380">
</p>

## Why this exists

TextSearchKit gives a `UITextView` an in-app find bar on **iOS 15 and below**, where UIKit has no built-in one (the system find bar, [`UIFindInteraction`](https://developer.apple.com/documentation/uikit/uifindinteraction), arrived in iOS 16). On those versions it offers live match highlighting, a match counter, next and previous navigation, and keyboard shortcuts.

## Install

**Requirements:** iOS 13+, Swift 5.9+, Xcode 15+.

Swift Package Manager. In Xcode, **File ▸ Add Package Dependencies…** with:

```
https://github.com/A-bv/TextSearchKit
```

or in `Package.swift`:

```swift
.package(url: "https://github.com/A-bv/TextSearchKit.git", from: "1.6.0")
```

## Usage

Attach the bar to your text view and place it, with its results label, in your layout. The bar, text view, and results label are ordinary views, so arrange them however your screen needs (the demo above puts the bar below the text).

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
            stack.bottomAnchor.constraint(equalTo: view.safeAreaLayoutGuide.bottomAnchor),
        ])
    }
}
```

Tap the magnifying-glass button to expand the search bar, search for any word, navigate matches with the arrows, then collapse it back to the button. You can also drive it in code: `search("term")` opens the bar (showing the keyboard) and runs a query, `beginSearch()` / `endSearch()` open and close the bar, `nextMatch()` / `previousMatch()` step through matches and wrap around, and `onActiveChange` fires when search opens or closes. `isSearching`, `matchCount`, and `currentMatchNumber` report the current state.

### Keyboard shortcuts

`searchKeyCommands` provides `Cmd+F` / `Cmd+G` / `Cmd+Shift+G`. They act through the responder chain, so the view controller that shows the text view returns them and forwards each action to the bar:

```swift
override var keyCommands: [UIKeyCommand]? { searchBar.searchKeyCommands }

@objc func beginSearch() { searchBar.beginSearch() }
@objc func nextMatch() { searchBar.nextMatch() }
@objc func previousMatch() { searchBar.previousMatch() }
```

`Cmd+F` opens search, `Cmd+G` and `Cmd+Shift+G` step forward and back. A test covers the command set; the responder-chain delivery is not tested.

### Highlight without the bar

The engine is a `UITextView` extension you can use on its own:

```swift
textView.highlight(query: "swift")     // highlight every match, returns the ranges
textView.highlight(query: "")          // clear the highlight
textView.matchPositions(for: "swift")
textView.scrollToFirstMatch(of: "swift")
```

Clear the highlight (an empty query) before you change the text: the engine does not track edits made while matches are showing. `TextSearchBar` blocks the user's own typing during a search, so if you replace the text in code, call `endSearch()` first.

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

- Matching is literal and case-insensitive, but accent- and form-sensitive: `é` does not match `e`, and a differently composed `é` may not match. Matches never overlap, and a whitespace-only query highlights nothing.
- Fonts, links, and other attributes are preserved; a match's text and background colors are replaced while it is highlighted, then restored when the search clears (as long as the text is not edited while matches are showing).
- Editing pauses during a search and is restored on close, so a read-only text view stays read-only.

## Accessibility

- 44pt minimum tap targets, and controls scale with Dynamic Type.
- VoiceOver announces the "X of Y" position as you step through matches, or "No matches" when a query finds nothing.
- Match text color is chosen for at least 4.5:1 contrast against the color each match actually shows, in light and dark. A translucent or clear text view background is assumed to sit over the system background, since the real backdrop behind the view is unknown.
- Right-to-left layouts mirror correctly.
- Honors Reduce Motion: the open and close animation and the icon's spin are skipped when it is on.

## Localization

The placeholder is configurable through `Configuration`. The other UI strings (button labels, the counter, key-command titles) ship in English and French from the package's own bundle. iOS shows French only when the host app itself supports French, or sets `CFBundleAllowMixedLocalizations`.

## Architecture

The library is a search bar for a UIKit text view: it has no app, no storage, no networking and no dependencies. The code has two public parts:

- **Engine** finds and paints the matches: an extension of `UITextView`. It finds the case-insensitive matches with one regular expression, and paints a highlight by adding color attributes to the matched ranges.
  - e.g. `highlight(query:color:activeRange:)`.
- **Bar** drives the Engine: `TextSearchBar`, a `UIStackView` subclass, keeps a weak reference to the text view, asks the Engine to highlight and to move the active match, holds the match list and the current match, and shows the position in a label.
  - e.g. "2 of 5" in `resultsLabel`.

The Engine knows nothing about the Bar, so the highlight functions work without it.

Design choices:

- **Restoring:** each highlighted range stores its original attributes, so clearing the highlight puts them back in place, in every match that was not edited.
- **Text color:** a match's text is black or white, whichever has the higher contrast against the color the match shows. That color is the accent color over the text view's background, at full strength for the active match and dimmed for the others.
- **Edits during a search:** the Bar turns editing off in the text view during a search, so the user cannot move the matches.
- **Concurrency:** the matching is a pure function with no actor isolation, and the Bar and the Engine's public functions run on the main actor.

## Tests

TextSearchKit is iOS-only, so run the suite on a simulator:

```sh
xcodebuild test -scheme TextSearchKit \
  -destination 'platform=iOS Simulator,name=iPhone 16'
```

CI also compiles the library and tests in Swift 6 language mode, so the code stays clean under strict concurrency without raising the Swift 5.9 floor.

## License

MIT. See [LICENSE](LICENSE).
