import Combine
import Dufap
import MacroFeature

@Action
private enum A {
    case tap
}

@MainActor
@ViewModel(action: A.self)
private final class PrivateModel {
    var state = Feature.State()

    func trigger(action: A.SA) {}
}

@MainActor
func useFeature() {
    let model = Feature.Model()
    let _: Feature.Model.A = Feature.A.increment
    let _: CancellableBag = model.bag
    let _: Published<Feature.State>.Publisher = model.statePublisher
    let screen = Feature.Screen(viewModel: model)
    let _: AnyViewModel<Feature.State, Feature.A> = screen.viewModel
    let packageModel = PackageModel()
    let _: PackageModel.A = PackageEvent.reload
    let _: CancellableBag = packageModel.bag
    let _: Published<Feature.State>.Publisher = packageModel.statePublisher
    AnyViewModel(PrivateModel()).trigger(action: .tap)
}
