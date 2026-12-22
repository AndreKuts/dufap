# Fieldnotes

Fieldnotes is an offline SwiftUI reader that shares a view model across a library and a story screen.

## Run Fieldnotes

Run these commands from the repository root on macOS 13 or later with Swift 6.2 or later:

```sh
swift run --package-path Demo Fieldnotes
swift test --filter LibraryTests
```

The root test suite includes the demo screens and tests to reuse the library build. The executable entry point stays in the separate demo package. Open `Demo/Package.swift` in Xcode to run the macOS target.

## Explore the app

1. Search for "design" and open a story. Save it from the reader toolbar.
2. Go back and select Saved. Bookmarks persist locally in `UserDefaults`. Removing the bookmark in the reader also updates the saved list.
3. Clear search, select Library and refresh twice quickly. Each successful refresh rotates the local edition. The second request replaces the first. Pull-to-refresh uses `await model.send(.refresh)` on platforms that support it.
4. Open Activity from the waveform toolbar button. It shows the 120 most recent plugin events including cancellation events and elapsed times for completed actions. Search text and article IDs never appear. The trash button clears the timeline.

## State and tracing

The app owns one stable `@StateObject`. `LibraryModel` prepares the list and handles navigation, filtering, persistence and refresh. The reader receives the same model and a stable story, so filtering the list cannot dismiss the reader. The timeline observes the in-memory `ActionTracer` without dispatching actions for each redraw.
