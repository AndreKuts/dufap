import Dufap

#if DEBUG
    @Action
    enum ScreenEvent {
        case inspect
        var triggerMode: TriggerMode { .async }
    }
#else
    @Action
    enum ScreenEvent {
        case close
    }
#endif

@Pathable(.value)
enum Route {
    case root
    #if os(macOS)
        #if DEBUG
            case inspector(Int)
        #endif
    #endif
}

@Action
enum SaveEvent {
    case save
    #if DUFAP_UNUSED_BRANCH
        var triggerMode: TriggerMode { .async }
    #endif
}
