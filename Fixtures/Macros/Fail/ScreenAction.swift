import Dufap
import MacroFeature

@MainActor
func checkAction(_ screen: LegacyScreen) {
    // expected-error: cannot (convert|assign).*AnyViewModel
    let _: AnyViewModel<OldState, Feature.A> = screen.viewModel
}
