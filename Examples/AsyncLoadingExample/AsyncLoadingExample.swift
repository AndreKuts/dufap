import Dufap
import SwiftUI

nonisolated struct AsyncLoadingState: StateProtocol {
    var isLoading = false
    var title = "Ready"
}

@Action
nonisolated enum AsyncLoadingAction {
    case refresh

    var triggerMode: TriggerMode {
        switch self {
        case .refresh:
            return .async
        }
    }
}

struct AsyncLoadingService {
    func loadTitle() async throws -> String {
        try await Task.sleep(nanoseconds: 300_000_000)
        return "Loaded"
    }
}

@MainActor
@ViewModel(action: AsyncLoadingAction.self)
final class AsyncLoadingViewModel {
    var state = AsyncLoadingState()
    private let service = AsyncLoadingService()
    private var generation = 0

    func triggerAsync(action: AsyncLoadingAction.AsyncAction) async {
        switch action {
        case .refresh:
            generation += 1
            let request = generation
            state.isLoading = true
            defer {
                if request == generation { state.isLoading = false }
            }

            do {
                let title = try await service.loadTitle()
                guard !Task.isCancelled else { return }
                state.title = title
            } catch {
                guard !Task.isCancelled else { return }
                state.title = "Failed"
            }
        }
    }
}

@ViewWith(state: AsyncLoadingState.self, action: AsyncLoadingAction.self)
struct AsyncLoadingExampleView: View {
    @ObservedObject
    var viewModel: AnyViewModel<AsyncLoadingState, AsyncLoadingAction>

    init(_ viewModel: AnyViewModel<AsyncLoadingState, AsyncLoadingAction>) {
        self.viewModel = viewModel
    }

    var body: some View {
        VStack {
            Text(viewModel.title)
            Button(viewModel.isLoading ? "Restart" : "Refresh") { viewModel.trigger(action: .refresh) }
        }
    }
}
