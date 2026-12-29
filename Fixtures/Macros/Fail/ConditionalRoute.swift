import Dufap

@Pathable(.case)
enum Page {
    case root
    // expected-error: Move .#if. outside the .@Pathable. enum
    #if os(macOS)
        #if DEBUG
            case inspector(Int)
        #endif
    #endif
}
