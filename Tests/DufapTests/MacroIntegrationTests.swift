import Combine
import Dufap
import SwiftUI
import XCTest

@MainActor
final class MacroIntegrationTests: XCTestCase {
    func testSingleLetterActionAndConditionalValueRoute() {
        let model = SingleLetterModel()
        let wrapper = AnyViewModel(model)
        wrapper.trigger(action: .increment)

        XCTAssertEqual(wrapper.total, 1)
        XCTAssertTrue(model.bag === model.bag)
        XCTAssertEqual(A.increment.triggerMode, .sync)
        #if os(macOS)
            XCTAssertNotEqual(ConditionalRoute.window(1), .window(2))
        #endif
    }

    func testEscapedCaseAndStaticPropertiesDoNotChangeRouting() {
        XCTAssertNotNil(OnlyAsync.AA(from: OnlyAsync.default))
        let action = EscapedAction.default
        XCTAssertEqual(action.actionName, "default")
        XCTAssertNotNil(EscapedAction.SA(from: action))
        XCTAssertNil(EscapedAction.AA(from: action))
    }

    func testNestedTypesPreserveExplicitPublishedStateAndRouteIdentity() {
        let model = AnyViewModel(Feature.Model())
        let screen = Feature.Screen(model)
        screen.viewModel.trigger(action: .update(1, 2, value0: 3))
        XCTAssertEqual(model.total, 6)
        XCTAssertNotEqual(Feature.Route.detail(1), Feature.Route.detail(2))
    }

    func testActionsPreserveValuesAndOnlyMatchTheirOwnMode() {
        let sync = Feature.Event.update(2, 3)
        let async = Feature.Event.load("token")
        XCTAssertNil(Feature.Event.AA(from: sync))
        XCTAssertNil(Feature.Event.SA(from: async))
        XCTAssertNil(Feature.Event.SA(from: MockAction.increment))
        guard case let .load(value) = Feature.Event.AA(from: async) else { return XCTFail() }
        XCTAssertEqual(value, "token")
        XCTAssertEqual(async.cancelID, "custom")
        XCTAssertNotNil(OnlyAsync.AA(from: OnlyAsync.load))
        XCTAssertNil(OnlyAsync.SA(from: OnlyAsync.load))
    }
}

@Action
private enum EscapedAction {
    case `default`

    static var triggerMode: TriggerMode { .async }
}

@Action
enum OnlyAsync {
    case load
    case `default`

    var triggerMode: TriggerMode {
        switch self {
        case .load, .default: .async
        }
    }
}

public enum Feature {
    public struct State: StateProtocol {
        var total = 0
    }

    @Pathable(.value)
    public enum Route {
        case detail(Int)
    }

    @Action
    public enum Event {
        case update(_ first: Int, _ second: Int, value0: Int = 1)
        case load(String)

        public var triggerMode: TriggerMode {
            switch self {
            case .load: .async
            default: .sync
            }
        }

        public var cancelID: String { "custom" }
    }

    @MainActor
    @ViewModel(action: Feature.Event.self)
    public final class Model {
        public typealias A = Feature.Event

        @Published
        public var state = Feature.State()

        public func trigger(action: Feature.Event.SA) {
            switch action {
            case let .update(first, second, third):
                state.total = first + second + third
            }
        }

        public func triggerAsync(action: Feature.Event.AA) async {}
    }

    @ViewWith(state: Feature.State.self, action: Feature.Event.self)
    public struct Screen: View {
        public typealias S = Feature.State

        @ObservedObject
        public var viewModel: AnyViewModel<Feature.State, Feature.Event>

        public init(_ viewModel: AnyViewModel<Feature.State, Feature.Event>) {
            self.viewModel = viewModel
        }

        public var body: some View { Text("\(viewModel.total)") }
    }
}

// The app entry point can have the same name as its module, hiding module-qualified names.
private enum DufapTests {}

@Action
private enum A {
    case increment
}

@MainActor
@ViewModel(action: A.self)
private final class SingleLetterModel {
    var state = Feature.State()

    func trigger(action: A.SyncAction) { state.total += 1 }
}

@Pathable(.value)
private enum ConditionalRoute {
    case home
    #if os(macOS)
        case window(Int)
    #endif
}
