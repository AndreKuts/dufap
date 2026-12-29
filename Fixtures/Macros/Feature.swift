import Combine
import Dufap
import SwiftUI

public enum Feature {
    public struct State: StateProtocol {
        public var value = 0

        public init() {}
    }

    @Action
    public enum A {
        case increment
    }

    public typealias Input = A

    @MainActor
    @ViewModel(action: Feature.A.self)
    public final class Model {
        public typealias A = Feature.Input

        public var state = Feature.State()

        public init() {}

        public func trigger(action: Feature.A.SA) {
            state.value += 1
        }
    }

    @ViewWith(state: Feature.State.self, action: Feature.A.self)
    public struct Screen: View {
        public typealias A = Feature.Input

        @ObservedObject
        public var viewModel: AnyViewModel<Feature.State, Feature.A>

        public init(_ viewModel: AnyViewModel<Feature.State, Feature.A>) {
            self.viewModel = viewModel
        }

        public var body: some View { Text("\(viewModel.value)") }
    }
}

@Action
package enum PackageEvent {
    case reload
}

@MainActor
@ViewModel(action: PackageEvent.self)
package final class PackageModel {
    package var state = Feature.State()

    package init() {}

    package func trigger(action: PackageEvent.SA) {}
}
