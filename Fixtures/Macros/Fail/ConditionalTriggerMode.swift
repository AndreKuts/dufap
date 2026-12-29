import Dufap

@Action
enum Command {
    case save

    // expected-error: Declare .triggerMode. once in the enum body
    #if DEBUG
        var triggerMode: TriggerMode { .async }
    #else
        var triggerMode: TriggerMode { .sync }
    #endif
}
