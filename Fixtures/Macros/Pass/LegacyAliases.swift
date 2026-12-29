import Combine
import Dufap
import MacroFeature
import SwiftUI

@Action
enum OldEvent {
    case increment
}

@MainActor
@ViewModel(action: Feature.A.self)
final class LegacyModel {
    typealias A = OldEvent

    var state = Feature.State()

    func trigger(action: OldEvent.SA) {
        state.value += 1
    }
}

struct OldState: StateProtocol {}

@ViewWith(state: Feature.State.self, action: Feature.A.self)
struct LegacyScreen: View {
    typealias S = OldState
    typealias A = OldEvent

    @ObservedObject
    var viewModel: AnyViewModel<OldState, OldEvent>

    init(_ viewModel: AnyViewModel<OldState, OldEvent>) {
        self.viewModel = viewModel
    }

    var body: some View { EmptyView() }
}

@MainActor
func legacyDispatch() {
    let wrapper = AnyViewModel(LegacyModel())
    wrapper.trigger(action: OldEvent.increment)
}
