# Changelog

This project follows semantic versioning. Each version below has a matching tag
and GitHub release.

## 1.6.0

### Fixed
- Clearing a highlight no longer deletes text when two matches touch, and no longer crashes when the text was edited inside a match while highlighted; the engine restores attributes in place instead of rewriting characters.
- Stepping after the text changed during a search no longer crashes or paints stale highlights; the bar re-runs the search when the text changed, including a same-length replacement.
- The documented `Cmd+F` shortcut now works: the README shows the view controller forwarding the actions to the bar.
- Highlighted text can be archived again (`NSSecureCoding`).

### Added
- `isSearching`, `matchCount`, and `currentMatchNumber` expose the current search state without reaching into the bar.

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
