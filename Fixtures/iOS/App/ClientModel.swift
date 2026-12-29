import Combine
import Dufap

@Pathable(.value)
nonisolated enum ClientRoute {
    case item(Int)
}

nonisolated enum Request: String, CaseIterable, Hashable, Sendable {
    case first = "A"
    case second = "B"
}

nonisolated struct ClientState: StateProtocol {
    var draft = ""
    var path: [ClientRoute] = []
    var pending: Set<Request> = []
    var result: Request?
    var discarded: Request?
}

@Action
nonisolated enum ClientAction {
    case edit(String)
    case navigate([ClientRoute])
    case refresh(Request)
    case reply(Request)

    var triggerMode: TriggerMode {
        switch self {
        case .refresh: .async
        default: .sync
        }
    }
}

@MainActor
@ViewModel(action: ClientAction.self)
final class ClientModel {
    var state = ClientState()
    private var replies: [Request: CheckedContinuation<Void, Never>] = [:]

    func trigger(action: ClientAction.SA) {
        switch action {
        case .edit(let draft):
            state.draft = draft
        case .navigate(let path):
            guard path != state.path else { return }
            if !state.path.isEmpty {
                // Both requests share the generated refresh key. Resume even cancelled work on exit.
                bag.cancel(id: ClientAction.refresh(.first).cancelID)
                let outstanding = replies
                replies.removeAll()
                for reply in outstanding.values { reply.resume() }
            }
            state.path = path
        case .reply(let request):
            replies.removeValue(forKey: request)?.resume()
        }
    }

    func triggerAsync(action: ClientAction.AA) async {
        switch action {
        case .refresh(let request):
            guard !state.path.isEmpty, !state.pending.contains(request) else { return }
            // Model a service that responds after cancellation. The UI controls the order of replies.
            await withCheckedContinuation { continuation in
                replies[request] = continuation
                state.pending.insert(request)
            }
            var next = state
            next.pending.remove(request)
            if Task.isCancelled {
                next.discarded = request
            } else {
                next.result = request
            }
            state = next
        }
    }
}
