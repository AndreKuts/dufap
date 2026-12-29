import Dufap

@Pathable(.case)
enum Page {
    case detail(id: Int)
    // expected-error: Rename overloaded route .detail.
    case detail(slug: String)
}
