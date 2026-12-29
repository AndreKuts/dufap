import DufapMacros
import SwiftSyntaxMacrosTestSupport
import XCTest

final class MacroDiagnosticTests: XCTestCase {
    func testOverloadedCaseRoutesPointToTheSecondName() {
        let source = """
            enum Route {
                case detail(id: Int)
                case detail(slug: String)
            }
            """
        assertMacroExpansion(
            "@Pathable\n" + source,
            expandedSource: source,
            diagnostics: [
                DiagnosticSpec(
                    id: .init(domain: "Dufap", id: "path.overload"),
                    message: "Rename overloaded route `detail` for case identity or use `@Pathable(.value)`.",
                    line: 4, column: 10)
            ],
            macros: ["Pathable": PathMacro.self]
        )
    }

    func testConditionalPropertiesAreDiagnosedAtTheOutsideBlock() {
        let properties = [
            ("triggerMode", "TriggerMode { .async }"),
            ("actionName", "String { \"go\" }"),
        ]
        for (name, value) in properties {
            let source = """
                enum Event {
                    case go
                    #if DEBUG
                    var \(name): \(value)
                    #else
                    var \(name): \(value)
                    #endif
                }
                """
            assertMacroExpansion(
                "@Action\n" + source,
                expandedSource: source,
                diagnostics: [
                    DiagnosticSpec(
                        id: .init(domain: "Dufap", id: "action.conditional-property"),
                        message:
                            "Declare `\(name)` once in the enum body "
                            + "or move `#if` outside the `@Action` enum.",
                        line: 4, column: 5)
                ],
                macros: ["Action": ActionMacro.self]
            )
        }
    }

    func testMutableStateFixOnlyReplacesTheBindingSpecifier() {
        assertMacroExpansion(
            """
            @MainActor
            @ViewModel(action: Event.self)
            final class Model {
                let state = State()
            }
            """,
            expandedSource: """
                @MainActor
                final class Model {
                    let state = State()
                }
                """,
            diagnostics: [
                DiagnosticSpec(
                    id: .init(domain: "Dufap", id: "model.state"),
                    message:
                        "`@ViewModel` requires a stored state property. Declare `var state = MyState()`.",
                    line: 4, column: 5,
                    fixIts: [FixItSpec(message: "Replace `let` with `var`.")])
            ],
            macros: ["ViewModel": ViewModelMacro.self],
            fixedSource: """
                @MainActor
                @ViewModel(action: Event.self)
                final class Model {
                    var state = State()
                }
                """
        )
    }
}
