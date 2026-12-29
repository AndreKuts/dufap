import Dufap
import MacroFeature

@MainActor
func checkModel(_ model: LegacyModel) {
    let wrapper = AnyViewModel(model)
    // expected-error: cannot (convert|assign).*AnyViewModel
    let _: AnyViewModel<Feature.State, Feature.A> = wrapper
}
