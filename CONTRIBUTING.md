# Contributing to Dufap

Use this guide for every part of Dufap, from a one-line comment to a new Fieldnotes screen. Write project text in English. Use the same name for a concept in code, tests, diagnostics, examples and documentation.

## Swift style

Follow the [Swift API Design Guidelines](https://www.swift.org/documentation/api-design-guidelines/) and the repository's [formatter configuration](.swift-format). Use four spaces, a 110-column line length, ordered imports and at most one consecutive blank line. Let the formatter handle wrapping, braces and declaration attributes.

- Use upper camel case for types and lower camel case for members and local names. Prefer descriptive names over abbreviations outside established API names.
- Prefer `let` and inferred types when the type is clear. Use `self` for disambiguation or to make capture semantics explicit.
- Keep existing license notices. Do not add author, date or decorative file headers.
- Start with imports, then type documentation, attributes and the declaration. Group nested types and aliases, static members, stored and computed properties, initializers, public operations and helpers in that order when practical. Put separate conformances in focused extensions.
- Preserve declaration order when it determines initialization, memberwise arguments, enum values or generated code. Do not reorder declarations solely for appearance.
- Use `// MARK: - Public Methods` only when a section helps navigation. Use title case, one blank line around the marker and no empty sections. Small types usually need no markers.

## Comments and DocC

Use `//` for a constraint, trade-off or reason that the code does not explain. This applies even to a single line in a test, example or manifest. Capitalize complete sentences and end them with a period. Remove stale explanations and commented-out implementations. Keep directives and license text intact.

```swift
// Release plugins outside the lock. Their deinitializers may query the registry.
```

Use `///` for API documentation. Start with a short summary. Describe observable behavior, especially isolation, cancellation, ownership and failure conditions. Include parameter, return and error sections only where they add information. Use backticks for identifiers and double backticks for DocC symbol links.

```swift
/// Cancels the pending task for the given identifier.
///
/// - Parameter id: The identifier used when storing the task.
```

Keep diagnostics specific and actionable. Use the spelling of the affected declaration. Never include private payloads in examples of log output.

## Documentation pages

- Give each page one title and a short opening that states its purpose. Use consecutive heading levels. Use sentence case for new Markdown headings, preserving proper names and API spelling. Keep DocC topic groups and Swift section markers in title case.
- Separate paragraphs, lists, tables and fenced code blocks with a single blank line. Use hyphens for unordered lists and numbers for ordered steps. Keep list items parallel.
- Use descriptive relative links for repository files. Label fenced blocks with their language, such as `swift` or `sh`. Check snippets against the current public API.
- Align Markdown table columns in source. Right-align numeric values and state units. For benchmarks, record the toolchain, configuration, workload, sample count and cache state. Separate build time from test time and cache transfer.
- Keep setup in the root [README](README.md), API details in [DocC](Sources/Dufap/Documentation.docc), runnable flows in [Examples](Examples/README.md) and measurements in [Benchmarks](Benchmarks/README.md). Link to the authoritative page instead of repeating instructions.

## Runtime contracts

Use these terms consistently in prose. Keep exact Swift spellings such as `AnyViewModel`, `cancelID` and `@MainActor` in code.

| Term         | Meaning in Dufap                                                                                                   |
| ------------ | ------------------------------------------------------------------------------------------------------------------ |
| View model   | The concrete model owns state. The wrapper forwards changes without keeping another state copy.                    |
| Sync action  | On the main actor, the handler finishes before `trigger(action:)` returns.                                         |
| Async action | `trigger(action:)` schedules the handler. `send(_:)` waits for its own run and forwards cancellation.              |
| Cancellation | A replacement with the same `cancelID` cancels the previous run. A stale completion must not remove its successor. |
| Plugin       | A lifecycle observer. Default logging and tracing must not format action payloads.                                 |

Keep UI state mutations on the main actor. Do not add a task or a blocking queue hop to the sync path. Keep cancellation cooperative and test observable behavior, not incidental scheduling.

## Tests and examples

Name XCTest methods `test<ObservableBehavior>`, for example `testStaleCompletionCannotRemoveSuccessor`. Separate setup, action and assertions with blank lines when useful. Omit labels that merely restate these phases. Use explicit synchronization instead of arbitrary sleeps. Restore shared state after each test.

For macro changes, check expansion, diagnostics and compiled usage. Treat whitespace in expected expansions as test data. Keep examples buildable with public APIs and use synthetic data. Follow the [Fieldnotes](Demo/README.md) screens for typography, spacing, navigation and state presentation. Check accessibility, light and dark appearances when changing UI.

## Verification

Run these checks from the repository root. For documentation-only changes, check links, snippets, terminology and whitespace. For Swift changes, also run the formatter check and tests.

```sh
git diff --check
xcrun swift-format lint --strict --recursive Package.swift Sources Tests Examples Extras Benchmarks/Package.swift Benchmarks/Sources Demo/Package.swift Demo/Sources Demo/Tests
swift test
```

Before tagging a release, also run `swift test -c release` and verify a clean consumer checkout against the [migration guide](README.md#migration-from-30).

The root tests build the examples and exercise the library and Fieldnotes screens. Run `swift build --package-path Demo` for changes to the standalone app. Follow the [benchmark instructions](Benchmarks/README.md) for performance changes. Check the [CI matrix](.github/workflows/ci.yml) when changing SwiftSyntax compatibility.

Review every changed file, including new files. Check comments, headings, links, table alignment and matching terminology by hand. Formatting tools cannot verify that a comment or an example still describes the implementation.

## Consumer checks

After the package tests, compile the [macro fixtures](Fixtures/Macros/README.md) using the same toolchain and configuration. The [iOS client](Fixtures/iOS/README.md) imports the package by local path. Its three UI tests exercise typing, navigation, late responses and screen dismissal. The runner also builds the app in Swift 5 mode with default main actor isolation.

```sh
python3 -B -m unittest discover -s scripts/tests -v
python3 scripts/check_macro_fixtures.py --configuration debug
python3 scripts/check_ios_client.py
```

The Python tests check the runners with synthetic inputs. Actual consumer builds require Xcode. The iOS runner selects an available iPhone simulator and prints the path to its fresh results directory. Use `--device` to specify the simulator UDID.
