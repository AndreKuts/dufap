import Dufap
import MacroFeature

@MainActor
func checkState(_ screen: LegacyScreen) {
    // expected-error: cannot (convert|assign).*AnyViewModel
    let _: AnyViewModel<Feature.State, OldEvent> = screen.viewModel
}
