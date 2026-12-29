# Changelog

This project follows semantic versioning. Each version below has a matching tag
and GitHub release.

## 1.8.0 - 2026-12-29

### Added
- A "Search" heading on the bar, so VoiceOver's Headings rotor can jump to the open search bar and its controls from anywhere on the screen.

## 1.7.0 - 2026-12-29

### Added
- VoiceOver now reads the matched word and a few words around it as you move between matches, so you can tell which word was found and where.

## 1.6.3 - 2026-12-28

### Fixed
- Keep the typed word readable in the search field at the largest text sizes: the buttons beside it stop growing past a point.

## 1.6.2 - 2026-12-27

### Fixed
- Darken the search field's placeholder so the hint stays readable (at least 4.5:1) in light and dark.
- Keep the right toggle icon when the bar is opened and closed within the icon's animation.

## 1.6.1 - 2026-12-27

### Fixed
- Underline the current match, so it stands out without relying on color.

## 1.6.0 - 2026-12-27

### Added
- Show and announce "No matches" when a query finds nothing.
- French localization; every interface string is translated.
- Honor Reduce Motion: the open and close animation and the icon spin are skipped when it is on.
- `isSearching`, `matchCount`, and `currentMatchNumber` expose the current search state without reaching into the bar.

### Fixed
- Clearing a highlight no longer deletes text when two matches touch, and no longer crashes when the text was edited inside a match while highlighted; the engine restores attributes in place instead of rewriting characters.
- Stepping after the text changed during a search no longer crashes or paints stale highlights; the bar re-runs the search when the text changed, including a same-length replacement.
- Choose each match's text color from the color it actually shows, so active and inactive matches keep at least 4.5:1 contrast in light and dark.
- Closing the bar dismisses only its own field, so another focused field keeps the keyboard.
- Attaching the bar to a new text view ends the search on the previous one.
- The documented `Cmd+F` shortcut now works: the README shows the view controller forwarding the actions to the bar.
- Highlighted text can be archived again (`NSSecureCoding`).

### Changed
- README corrected: dropped the false localization and formatting claims, and documented clearing before an edit, accent and form sensitivity, and the full control API.

## 1.5.0
- Added `search(_:)` to run a search from code.

## 1.4.1
- Highlight text color now uses true WCAG contrast.

## 1.4.0
- Removed the lock (edit-while-searching) button for one clear open/close model.

## 1.3.1
- Fixed the expanded search field laying out at zero width.

## 1.3.0
- Shipped the 44pt tap-target and Dynamic Type accessibility fixes.
