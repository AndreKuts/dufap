import Combine
import Dufap
import MacroFeature

@MainActor
@ViewModel(action: Feature.A.self)
final class Model {
    var state = Feature.State()

    // expected-error: generates .statePublisher.+Remove or rename
    var statePublisher: Int { 0 }

    func trigger(action: Feature.A.SA) {}
}
