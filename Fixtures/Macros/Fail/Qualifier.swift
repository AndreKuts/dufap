import Dufap

@Action
enum Command: Equatable {
    case save
    case load

    var triggerMode: TriggerMode {
        switch self {
        case Alias.load: .async
        default: .sync
        }
    }
}

enum Alias {
    static var load: Command { .save }
}

struct Exact<Value> {}

func checkQualifier() {
    // expected-error: cannot (convert|assign).*Exact
    let _: Exact<Command> = Exact<Alias>()
}
