//
//  Copyright 2025 Andrew Kuts
//
//  Licensed under the Apache License, Version 2.0 (the "License");
//  you may not use this file except in compliance with the License.
//  You may obtain a copy of the License at
//
//      http://www.apache.org/licenses/LICENSE-2.0
//
//  Unless required by applicable law or agreed to in writing, software
//  distributed under the License is distributed on an "AS IS" BASIS,
//  WITHOUT WARRANTIES OR CONDITIONS OF ANY KIND, either express or implied.
//  See the License for the specific language governing permissions and
//  limitations under the License.
//

import DufapMacros
import SwiftSyntaxMacrosTestSupport
import XCTest

final class MacrosTest: XCTestCase {
    private let myAction = """
        @Action
        enum MyAction {
            case start
            case updateIncr(incr: Int)
            case viewAll
        }
        """

    private let myActionExpansion = """
        enum MyAction {
            case start
            case updateIncr(incr: Int)
            case viewAll

            var triggerMode: TriggerMode {
                .sync
            }

            var actionName: String {
                switch self {
                case .start:
                    return "start"
                case .updateIncr:
                    return "updateIncr"
                case .viewAll:
                    return "viewAll"
                }
            }

            enum SyncAction: SyncActionProtocol {
                init?(from original: any ActionProtocol) {
                    guard let original = original as? MyAction else {
                        return nil
                    }
                    switch original {
                    case .start:
                        self = .start
                    case .updateIncr(let value0):
                        self = .updateIncr(incr: value0)
                    case .viewAll:
                        self = .viewAll
                    }
                }

                case start
                case updateIncr(incr: Int)
                case viewAll
            }

            typealias SA = SyncAction

            typealias AA = Never
        }

        extension MyAction: ActionProtocol {
        }
        """

    private let myViewModel = """
        @MainActor
        @ViewModel(action: MyAction.self)
        class MyViewModel {

            var state: MyState

            init(state: MyState = MyState()) {
                self.state = state
            }

            func trigger(action: MyAction.SA) {}

            func triggerAsync(action: MyAction.AA) async {}
        }
        """

    private let myViewModelExpansion = """
        @MainActor
        class MyViewModel {
            @Published

            var state: MyState

            init(state: MyState = MyState()) {
                self.state = state
            }

            func trigger(action: MyAction.SA) {}

            func triggerAsync(action: MyAction.AA) async {}

            typealias A = MyAction

            let bag = CancellableBag()

            var statePublisher: Published<S>.Publisher {
                $state
            }
        }

        extension MyViewModel: ViewModelProtocol {
        }
        """

    private let attributedViewModel = """
        @available(iOS 15, *)
        @MainActor
        @ViewModel(action: MyAction.self)
        class AttributedViewModel {

            var state: MyState

            init(state: MyState = MyState()) {
                self.state = state
            }

            func trigger(action: MyAction.SA) {}

            func triggerAsync(action: MyAction.AA) async {}
        }
        """

    private let attributedViewModelExpansion = """
        @available(iOS 15, *)
        @MainActor
        class AttributedViewModel {
            @Published

            var state: MyState

            init(state: MyState = MyState()) {
                self.state = state
            }

            func trigger(action: MyAction.SA) {}

            func triggerAsync(action: MyAction.AA) async {}

            typealias A = MyAction

            let bag = CancellableBag()

            var statePublisher: Published<S>.Publisher {
                $state
            }
        }

        extension AttributedViewModel: ViewModelProtocol {
        }
        """

    private let pathMacro =
        """
        @Pathable
        enum MyPath {
            case firstScreen
            case secondScreen
        }
        """

    private let explicitCasePathMacro =
        """
        @Pathable(.case)
        enum MyCasePath {
            case firstScreen
            case secondScreen
        }
        """

    private let explicitCasePathMacroExpansion =
        """
        enum MyCasePath {
            case firstScreen
            case secondScreen
        }

        extension MyCasePath: Hashable, Equatable, Identifiable {

            static func == (lhs: MyCasePath, rhs: MyCasePath) -> Bool {
                lhs.index == rhs.index
            }

            func hash(into hasher: inout Hasher) {
                hasher.combine(index)
            }

            var index: Int {
                switch self {
                case .firstScreen:
                    return 0
                case .secondScreen:
                    return 1
                }
            }

            var id: Int {
                index
            }

        }
        """

    private let valuePathMacro =
        """
        @Pathable(.value)
        enum MyValuePath {
            case firstScreen
            case details(id: String)
        }
        """

    private let valuePathMacroExpansion =
        """
        enum MyValuePath {
            case firstScreen
            case details(id: String)
        }

        extension MyValuePath: Hashable, Equatable, Identifiable {

            var id: Self {
                self
            }

        }
        """

    private let invalidPathMacro =
        """
        @Pathable(.id)
        enum MyInvalidPath {
            case firstScreen
        }
        """

    private let invalidPathMacroExpansion =
        """
        enum MyInvalidPath {
            case firstScreen
        }
        """

    private let invalidViewModelMissingAction =
        """
        @MainActor
        @ViewModel
        final class InvalidViewModel {
            var state: MyState
        }
        """

    private let invalidViewModelMissingActionExpansion =
        """
        @MainActor
        final class InvalidViewModel {
            var state: MyState
        }
        """

    private let invalidViewModelActionWithoutSelf =
        """
        @MainActor
        @ViewModel(action: MyAction)
        final class InvalidViewModel {
            var state: MyState
        }
        """

    private let invalidViewModelActionWithoutSelfExpansion =
        """
        @MainActor
        final class InvalidViewModel {
            var state: MyState
        }
        """

    private let invalidActionOnClass =
        """
        @Action
        final class InvalidAction {
        }
        """

    private let invalidActionOnClassExpansion =
        """
        final class InvalidAction {
        }
        """

    private let invalidViewWithMissingArguments =
        """
        @ViewWith
        struct InvalidView: View {
        }
        """

    private let invalidViewWithMissingArgumentsExpansion =
        """
        struct InvalidView: View {
        }
        """

    private let pathMacroExpansion =
        """
        enum MyPath {
            case firstScreen
            case secondScreen
        }

        extension MyPath: Hashable, Equatable, Identifiable {

            static func == (lhs: MyPath, rhs: MyPath) -> Bool {
                lhs.index == rhs.index
            }

            func hash(into hasher: inout Hasher) {
                hasher.combine(index)
            }

            var index: Int {
                switch self {
                case .firstScreen:
                    return 0
                case .secondScreen:
                    return 1
                }
            }

            var id: Int {
                index
            }

        }
        """

    private let viewMacro =
        """
        @ViewWith(state: MyState.self, action: MyActionView.self)
        struct SomeView: View {

            @ObservedObject
            var viewModel: AnyViewModel<MyState, MyActionView>

            init(_ viewModel: AnyViewModel<MyState, MyActionView>) {
                self.viewModel = viewModel
            }
        }
        """

    private let viewMacroExpansion =
        """
        struct SomeView: View {

            @ObservedObject
            var viewModel: AnyViewModel<MyState, MyActionView>

            init(_ viewModel: AnyViewModel<MyState, MyActionView>) {
                self.viewModel = viewModel
            }
        }

        extension SomeView: ViewProtocol {
            typealias S = MyState
            typealias A = MyActionView
        }
        """

    func testActionGeneratesSyncCasesAndPayloadFreeNames() {
        assertMacroExpansion(
            myAction,
            expandedSource: myActionExpansion,
            macros: ["Action": ActionMacro.self]
        )
    }

    func testActionPreservesExplicitNonisolatedConformance() {
        assertMacroExpansion(
            myAction.replacingOccurrences(of: "enum MyAction", with: "nonisolated enum MyAction"),
            expandedSource:
                myActionExpansion
                .replacingOccurrences(of: "enum MyAction", with: "nonisolated enum MyAction")
                .replacingOccurrences(of: "enum SyncAction", with: "nonisolated enum SyncAction")
                .replacingOccurrences(of: "extension MyAction: ", with: "extension MyAction: nonisolated "),
            macros: ["Action": ActionMacro.self]
        )
    }

    func testViewModelPublishesStateAndAddsConformance() {
        assertMacroExpansion(
            myViewModel,
            expandedSource: myViewModelExpansion,
            macros: ["ViewModel": ViewModelMacro.self]
        )
    }

    func testViewModelMacroReadsItsOwnArgumentsWhenOtherAttributesComeFirst() {
        assertMacroExpansion(
            attributedViewModel,
            expandedSource: attributedViewModelExpansion,
            macros: ["ViewModel": ViewModelMacro.self]
        )
    }

    func testPathableDefaultsToCaseIdentity() {
        assertMacroExpansion(
            pathMacro,
            expandedSource: pathMacroExpansion,
            macros: ["Pathable": PathMacro.self]
        )
    }

    func testPathableUsesCaseIndexForExplicitCaseIdentity() {
        assertMacroExpansion(
            explicitCasePathMacro,
            expandedSource: explicitCasePathMacroExpansion,
            macros: ["Pathable": PathMacro.self]
        )
    }

    func testPathableUsesSelfForValueIdentity() {
        assertMacroExpansion(
            valuePathMacro,
            expandedSource: valuePathMacroExpansion,
            macros: ["Pathable": PathMacro.self]
        )
    }

    func testPathablePreservesExplicitNonisolatedConformances() {
        for (source, expansion) in [
            (pathMacro, pathMacroExpansion), (valuePathMacro, valuePathMacroExpansion),
        ] {
            assertMacroExpansion(
                source.replacingOccurrences(of: "enum My", with: "nonisolated enum My"),
                expandedSource:
                    expansion
                    .replacingOccurrences(of: "enum My", with: "nonisolated enum My")
                    .replacingOccurrences(
                        of: "Hashable, Equatable, Identifiable",
                        with: "nonisolated Hashable, nonisolated Equatable, nonisolated Identifiable"),
                macros: ["Pathable": PathMacro.self]
            )
        }
    }

    func testPathMacroInvalidIdentityModeEmitsDiagnostic() {
        assertMacroExpansion(
            invalidPathMacro,
            expandedSource: invalidPathMacroExpansion,
            diagnostics: [
                DiagnosticSpec(
                    message: "`@Pathable` supports `.case` and `.value` identity modes.",
                    line: 1,
                    column: 1
                )
            ],
            macros: ["Pathable": PathMacro.self]
        )
    }

    func testViewModelMacroMissingActionEmitsDiagnostic() {
        assertMacroExpansion(
            invalidViewModelMissingAction,
            expandedSource: invalidViewModelMissingActionExpansion,
            diagnostics: [
                DiagnosticSpec(
                    message: "`@ViewModel` requires an action type. Use `@ViewModel(action: MyAction.self)`.",
                    line: 2,
                    column: 1
                )
            ],
            macros: ["ViewModel": ViewModelMacro.self]
        )
    }

    func testViewModelMacroActionWithoutSelfEmitsDiagnostic() {
        assertMacroExpansion(
            invalidViewModelActionWithoutSelf,
            expandedSource: invalidViewModelActionWithoutSelfExpansion,
            diagnostics: [
                DiagnosticSpec(
                    message:
                        "`@ViewModel` action argument must use `.self`. "
                        + "Use `@ViewModel(action: MyAction.self)`.",
                    line: 2,
                    column: 12
                )
            ],
            macros: ["ViewModel": ViewModelMacro.self]
        )
    }

    func testActionMacroOnClassEmitsDiagnostic() {
        assertMacroExpansion(
            invalidActionOnClass,
            expandedSource: invalidActionOnClassExpansion,
            diagnostics: [
                DiagnosticSpec(
                    message: "`@Action` can only be applied to an enum. Use `@Action enum MyAction { ... }`.",
                    line: 1,
                    column: 1
                )
            ],
            macros: ["Action": ActionMacro.self]
        )
    }

    func testInvalidModeIsDiagnosedInsteadOfDroppingCases() {
        assertMacroExpansion(
            """
            @Action
            enum Bad {
                case save
                var triggerMode: TriggerMode { computeMode() }
            }
            """,
            expandedSource: """
                enum Bad {
                    case save
                    var triggerMode: TriggerMode { computeMode() }
                }

                extension Bad: ActionProtocol {
                }
                """,
            diagnostics: [
                DiagnosticSpec(
                    message:
                        "Use `.sync`, `.async` or an exhaustive `switch self` in `triggerMode`. "
                        + "Match each case by name without conditions.",
                    line: 4, column: 9
                )
            ],
            macros: ["Action": ActionMacro.self]
        )
    }

    func testViewWithMacroMissingArgumentsEmitsDiagnostic() {
        assertMacroExpansion(
            invalidViewWithMissingArguments,
            expandedSource: invalidViewWithMissingArgumentsExpansion,
            diagnostics: [
                DiagnosticSpec(
                    message:
                        "`@ViewWith` requires state and action types. "
                        + "Use `@ViewWith(state: MyState.self, action: MyAction.self)`.",
                    line: 1,
                    column: 1
                )
            ],
            macros: ["ViewWith": ViewStateActionMacro.self]
        )
    }

    func testConditionalActionCasesHaveAnActionableDiagnostic() {
        let source = """
            enum Event {
                case common
                #if os(macOS)
                case window
                #endif
            }
            """
        assertMacroExpansion(
            "@Action\n" + source,
            expandedSource: source,
            diagnostics: [
                DiagnosticSpec(
                    message: "Move `#if` outside the `@Action` enum to select its cases.", line: 4, column: 5)
            ],
            macros: ["Action": ActionMacro.self]
        )
    }

    func testNestedConditionalRoutesHaveAnActionableDiagnostic() {
        let source = """
            enum Page {
                #if DEBUG
                #if os(macOS)
                case window
                #endif
                #endif
            }
            """
        assertMacroExpansion(
            "@Pathable\n" + source,
            expandedSource: source,
            diagnostics: [
                DiagnosticSpec(
                    message: "Move `#if` outside the `@Pathable` enum or use `.value`.", line: 3, column: 5)
            ],
            macros: ["Pathable": PathMacro.self]
        )
    }

    func testViewWithAddsStateAndActionAliases() {
        assertMacroExpansion(
            viewMacro,
            expandedSource: viewMacroExpansion,
            macros: ["ViewWith": ViewStateActionMacro.self]
        )
    }
}
