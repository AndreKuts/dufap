import Combine
import Dufap

/// Local draft numbers are opaque identifiers. Never use typed text or credentials in a key.
@Action
nonisolated enum DraftAction {
    case save(Int)
    case preview(Int)
    case retryPreview(Int)

    var triggerMode: TriggerMode { .async }

    var cancelID: String {
        switch self {
        case .save(let id): return "draft.save.\(id)"
        case .preview, .retryPreview: return "draft.preview"
        }
    }
}

/// The labels for these two cases intentionally share a default cancellation key.
@Action
nonisolated enum LabeledPreviewAction {
    case show
    case retry

    var triggerMode: TriggerMode { .async }
    var actionName: String { "preview" }
}

nonisolated struct DraftState: StateProtocol {
    var saved: Set<Int> = []
    var preview: Int?
}

@MainActor
@ViewModel(action: DraftAction.self)
final class DraftModel {
    var state = DraftState()

    func triggerAsync(action: DraftAction.AA) async {
        switch action {
        case .save(let id): state.saved.insert(id)
        case .preview(let id), .retryPreview(let id): state.preview = id
        }
    }
}
