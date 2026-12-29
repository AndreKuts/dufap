# Macro compiler fixtures

These clients exercise macro expansion across modules using the compiler that built Dufap. The failing files stay outside the SwiftPM test target.

## Run the checks

From the package root on macOS with Xcode 26 or later, use the same configuration and toolchain for both commands.

```sh
swift test -c debug --disable-automatic-resolution
python3 scripts/check_macro_fixtures.py --configuration debug
```

Repeat with `release` for optimized builds. The script reuses the existing SwiftPM products and writes the client module to a temporary directory. To compare compatibility, build 4.0.0 in a separate checkout with the same toolchain, configuration and SwiftSyntax pin. From the candidate checkout, run the positive clients against those products.

```sh
baseline=$(cd ../dufap-4.0.0 && swift build -c debug --show-bin-path)
python3 scripts/check_macro_fixtures.py --configuration debug --bin-path "$baseline" --positive-only
```

## Interpret the results

- The runner compiles the [iOS client model](../iOS/App/ClientModel.swift) in Swift 5 and 6 modes with default `MainActor` isolation before running the Swift 6 fixtures.
- [Feature.swift](Feature.swift) builds a module containing public and package declarations. Each file in [Pass](Pass) is a separate consumer with warnings treated as errors. The runner also compiles a copy of the immutable state example with the suggested edit. [MacroDiagnosticTests](../../Tests/DufapTests/MacroDiagnosticTests.swift) checks the actual Fix-It and stable diagnostic IDs.
- Each file in [Fail](Fail) contains one regular expression on the line before the expected error. A successful build, a crash, or an unrelated error alone fails the check. Additional compiler diagnostics may vary across Swift versions.
- [LegacyAliases.swift](Pass/LegacyAliases.swift) preserves a 4.x client in which explicit aliases take precedence. Three independent checks assign the actual wrapper to the annotated type. The Swift compiler verifies the generic arguments, including equivalent aliases. These checks live in the client and add no members or new errors to existing models.
- [Routes.swift](Pass/Routes.swift) uses a genuine typealias. [Qualifier.swift](Fail/Qualifier.swift) uses a namespace with an unrelated static value. The explicit type check in the fixture rejects the latter. The macro alone cannot resolve arbitrary expressions. Use unqualified case names in `triggerMode`.
- Keep `triggerMode` and `actionName` outside conditional blocks. A definition in every branch receives a macro diagnostic. A partial conditional may be inactive. Swift diagnoses a duplicate if its branch becomes active.
- Use one stored `var state` with optional observers or explicit `@Combine.Published`. A custom property wrapper can change the projected type. Keep it off `state` unless its generated publisher has the required type.
- A global action named `A` reserves a peer named after the model with the suffix `DufapAction`. If another declaration uses that name, qualify the action with its enclosing type. Swift resolves collisions outside the annotated declaration.
- The runner targets macOS 13. It does not establish iOS availability. The generated case list copies parameter clauses without their availability attributes. Keep newer payload types behind availability on the entire action declaration until the deployment target supports them.
