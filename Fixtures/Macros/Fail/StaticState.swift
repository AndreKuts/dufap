import Combine
import Dufap
import MacroFeature

@MainActor
@ViewModel(action: Feature.A.self)
final class Model {
    // expected-error: requires a stored state property
    static var state = Feature.State()

    func trigger(action: Feature.A.SA) {}
}
