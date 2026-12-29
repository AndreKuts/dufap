import Dufap

@Action
enum Command {
    case save(Bool)

    // expected-error: Match each case by name without conditions
    var triggerMode: TriggerMode {
        switch self {
        case .save(true): .async
        default: .sync
        }
    }
}
