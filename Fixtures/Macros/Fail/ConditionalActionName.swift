import Dufap

@Action
enum Command {
    case save

    // expected-error: Declare .actionName. once in the enum body
    #if DEBUG
        var actionName: String { "debug" }
    #else
        var actionName: String { "release" }
    #endif
}
