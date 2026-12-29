import Combine
import Dufap
import MacroFeature

@MainActor
@ViewModel(action: Feature.A.self)
final class Model {
    var state = Feature.State()

    // expected-error: generates .bag.+Remove or rename
    let bag = CancellableBag()

    func trigger(action: Feature.A.SA) {}
}
