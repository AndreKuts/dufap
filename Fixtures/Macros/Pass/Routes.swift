import Dufap

@Pathable(.value)
enum Page {
    case detail(id: Int)
    case detail(slug: String)
}

@Action
enum Command {
    case save
    case load

    var triggerMode: TriggerMode {
        switch self {
        case Alias.load: .async
        default: .sync
        }
    }
}

typealias Alias = Command

// An invariant type parameter lets the compiler prove identity through a typealias.
struct Exact<Value> {}

func checkQualifier() {
    let _: Exact<Command> = Exact<Alias>()
    let _: Command.AA = .load
    let _: Command.SA = .save
}
