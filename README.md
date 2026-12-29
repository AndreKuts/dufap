# Dufap

Dufap is a macro-powered View-Action-State architecture for SwiftUI. Each screen sends typed actions to a main-actor view model and observes its state.

[Run Fieldnotes](Demo/README.md) | [Examples](Examples/README.md) | [Architecture](Sources/Dufap/Documentation.docc/Architecture.md) | [Runtime](Sources/Dufap/Documentation.docc/Runtime.md) | [MVVM comparison](Benchmarks/README.md)

**4.0.1** · [Release notes](CHANGELOG.md#401) · [Migration from 3.0](#migration-from-30)

## When to use Dufap

Use Dufap for SwiftUI screens where typed user actions, cancellation and tracing are worth a macro dependency. For a small screen with local state, plain SwiftUI is usually enough. Dufap does not manage your services or require a global store.

## Data flow

![View, action and state flow](https://github.com/user-attachments/assets/45a8cdfa-da99-4b98-874d-5e4c917839ed)

1. A view sends a typed action from a control or binding.
2. The concrete view model handles it and updates its state on the main actor.
3. `AnyViewModel` forwards change notifications. SwiftUI reads the model's current state.

## Macros

- `@ViewWith` connects a SwiftUI struct to `ViewProtocol`. Declare the observed view model and its initializer in your view.
- `@ViewModel` adds state publication and `ViewModelProtocol` conformance to a `@MainActor` class. Import `Combine` or `SwiftUI` in the same file for `Published`.
- `@Action` generates typed inputs for sync and async handlers from an enum. Actions default to sync. Declare `triggerMode` in the enum body, not an extension. For mixed modes, switch on `self` inside `triggerMode` and return `.sync` or `.async` per case.
- `@Pathable` adds `Hashable`, `Equatable` and `Identifiable` to navigation enums.

### Pathable identity

`@Pathable` defaults to `.case` identity. This keeps the original Dufap behavior: equality, hashing, and `id` are based only on the enum case index. Associated values are ignored, so this mode works even when payloads are not `Hashable`.

```swift
nonisolated struct ProfileDraft {
    var name: String
}

@Pathable
nonisolated enum Route {
    case home
    case profile(ProfileDraft)
}
```

Use `@Pathable(.value)` when associated values are part of the route identity. In this mode Swift synthesizes `Hashable` and `Equatable`, so every associated value must be `Hashable`. The generated `id` is `self`.

```swift
@Pathable(.value)
nonisolated enum Route {
    case home
    case profile(id: String)
}
```

### Generated code

Macros reduce boilerplate but keep the generated architecture explicit.

You write:

```swift
import Combine
import Dufap

nonisolated struct CounterState: StateProtocol {
    var count = 0
}

@Action
nonisolated enum CounterAction {
    case increment
}

@MainActor
@ViewModel(action: CounterAction.self)
final class CounterViewModel {
    var state = CounterState()

    func trigger(action: CounterAction.SyncAction) {
        state.count += 1
    }
}
```

For this sync action, `@Action` generates a payload-free `actionName` and the following members inside `CounterAction`:

```swift
enum SyncAction: SyncActionProtocol {
    init?(from original: any ActionProtocol) {
        guard let original = original as? CounterAction else { return nil }
        switch original {
        case .increment:
            self = .increment
        }
    }

    case increment
}

typealias SA = SyncAction
typealias AA = Never
```

The model gains `@Published` on its stored state, `typealias A = CounterAction`, a cancellation bag, a state publisher and this conformance.

```swift
extension CounterViewModel: ViewModelProtocol {}
```

## Installation

Dufap 4 requires Swift 6.2 or later (Xcode 26+). SwiftPM can resolve SwiftSyntax from 602.0.0 up to, but not including, 605.0.0. The repository lockfile keeps 602.0.0 for reproducible builds. The minimum deployment targets are iOS 15, macOS 13, tvOS 15, watchOS 8 and Mac Catalyst 15.

Add Dufap to your package dependencies:

```swift
dependencies: [
    .package(url: "https://github.com/AndreKuts/dufap.git", from: "4.0.1")
]
```

Add `.product(name: "Dufap", package: "dufap")` to your target.

## Development

Run `swift test` at the repository root to check Dufap, examples and Fieldnotes together. The demo app entry point stays in its own package. Use `swift run --package-path Demo Fieldnotes` to launch it. The [benchmark notes](Benchmarks/README.md) distinguish the cost of compiling the library from running both test suites.

CI tests SwiftSyntax 602.0.0, 603.0.2 and 604.0.0 in Debug on Xcode 26.0.1, plus 604.0.0 in Release on the runner's default Xcode. It explicitly requests SwiftPM's prebuilt macro libraries with `--enable-experimental-prebuilts`. This is already the [SwiftPM 6.2 default](https://github.com/swiftlang/swift-package-manager/blob/swift-6.2-RELEASE/Sources/CoreCommands/Options.swift#L184-L188). SwiftPM can still compile SwiftSyntax from source when no matching prebuilt is available. No extra settings are required in client apps.

See [Contributing to Dufap](CONTRIBUTING.md) for the shared style guide, documentation conventions and verification commands.

## Thread safety

Both `ViewModelProtocol` and `AnyViewModel` are isolated to `@MainActor`. When migrating from 2.x, annotate each view model class and access its state on the main actor. The wrapper reads the original state and forwards `objectWillChange`. For a Combine stream of values, subscribe to the concrete model's `statePublisher`.

| Action | From the main actor                    | From another async context                                  |
| ------ | -------------------------------------- | ----------------------------------------------------------- |
| Sync   | Updates state before `trigger` returns | Use `await` to enter the main actor and complete the update |
| Async  | Schedules a main-actor task            | Use `await` to schedule the handler on the main actor       |

```swift
// A sync action updates state before the button or binding callback returns.
viewModel.trigger(action: .queryChanged("dufap"))

// From another actor, await dispatch, not the search result.
await viewModel.trigger(action: .search)

// A synchronous background callback cannot await the main actor.
Task { @MainActor in viewModel.trigger(action: .clear) }
```

Keep typing, toggles and navigation synchronous. Move expensive work into a service that runs off the main actor. An async function can still perform blocking work before it suspends.

### Apps with default `MainActor` isolation

With **Default Actor Isolation = MainActor**, declare plain state, action and route types as `nonisolated`, as in the [examples](Examples/README.md). Apply the same rule to stateless plugins and their helpers. Keep view models and UI state mutations on `@MainActor`.

### Cancellation

The concrete model's bag tracks pending actions. Rebuilding a view with the same model does not cancel them. An active async method can retain its model until it returns. For screen-scoped work, let SwiftUI own the lifetime:

```swift
.task { await viewModel.send(.refresh) }
.refreshable { await viewModel.send(.refresh) }
```

`send` waits for its own handler and forwards caller cancellation to that task. A previously cancelled caller does not dispatch. Use `trigger(action:)` for immediate sync input and fire-and-forget work. To cancel that work explicitly use `bag.cancel(id:)` or `bag.cancelAll()` on the model. Cancellation is cooperative. Check cancellation after suspension, including error paths, and clear loading state only for the current request.

An async action replaces pending work with the same `cancelID`. The default key uses `actionName`: the case name for `@Action` and the type name for a manual conformance. A custom `actionName` also changes the default key. To load products in parallel use a custom `cancelID` such as `"product_\(id)"` per product. Never use a secret as an identifier.

See [cancellation keys](Examples/CancellationKeys/CancellationKeys.swift) for independent and shared keys. The [runtime guide](Sources/Dufap/Documentation.docc/Runtime.md#repeated-actions) explains when the model or service should own a request. An early return from a replacement handler can leave the first request cancelled with no result.

## Privacy logging

The logger and tracer default to the case name for `@Action`, or the type name for manually implemented actions. The default never formats the payload. Use `LoggableAction` only to opt into a custom sanitized description. `PrivacyMask.email(_:)` preserves the domain and first local character. `PrivacyMask.password(_:)` always returns six bullets. Use `PrivacyMask.hidden(_:)` for a fixed mask or omit the field. Plugins still receive the original action. Only register trusted plugins and forward allowlisted fields. See [the login example](Examples/LoginExample/LoginExample.swift).

## Migration from 3.0

Dufap 4 changes the public API. Xcode 16 is no longer supported.

- Move any `triggerMode` declared in an extension into the `@Action` enum. For conditional cases, see the [macro guide](Sources/Dufap/Documentation.docc/Macros.md).
- Do not assign a new `bag` to a view model. Call `bag.cancelAll()` to cancel pending work. The generated property is now a constant.
- Use composition instead of subclassing `CancellableBag`. Custom `DufapCancellable` resources must be `Sendable`. Use concrete `Hashable & Sendable` keys instead of `AnyHashable`.
- Store Combine subscriptions, KVO observations and notification tokens via `store(in:as:)` on the main actor. Background cancellation removes the entry immediately and schedules observer cleanup on the main actor. Task cancellation is still requested inline.
- Replace `DufapPlugin` and the four individual callbacks with `ActionPlugin.receive(_:)`. Plugins must be `Sendable`; isolate mutable UI plugins to `@MainActor`.
- Set the macOS deployment target to 13.0 or later for targets that depend on Dufap. In a Swift package, use `.macOS(.v13)` in `platforms`.
- Replace `CancellationStore` and `CancellableTask.run` with `Task { ... }.store(in: bag, as: key)` and synchronous `CancellableBag` cancellation. `CancellableTask` is internal.
- `ScreenVisibility` is now an [optional source file](Extras/ScreenVisibility.swift). Remove references to `Never.cancelID`.
- Register plugins through `ActionPluginRegistry.register`. Dispatch helpers are internal. Use `LoggerActionPlugin().actionDescription(for:)` instead of `ActionLogDescription.describe`.
- `actionName` is a payload-free label. Check for existing properties of that name, as it also provides the default cancellation key. Explicit `cancelID` implementations take precedence.
- Replace assumptions about wrapper deallocation with `send` or explicit cancellation. Existing synchronous `trigger(action:)` calls are unchanged.

## Lifecycle and tracing

Register plugins once at startup. Registering the same object twice has no effect. For value types, the first registration of each type wins until `removeAll()`. Use separate class instances for independent observers. Dufap takes a snapshot for each action. With no plugins there is no event formatting or timing. Registered plugins run inline, so keep callbacks short.

```swift
#if DEBUG
let tracer = ActionTracer(limit: 100)
ActionPluginRegistry.register(tracer)
ActionPluginRegistry.register(LoggerActionPlugin(logsWillTrigger: false))
#endif
```

For example, replace a `didCancel(action:)` callback with a phase check:

```swift
@MainActor
final class CancellationCounter: ActionPlugin {
    private(set) var count = 0

    func receive(_ event: ActionLifecycleEvent) {
        if event.phase == .didCancel { count += 1 }
    }
}
```

See the [action lifecycle](Sources/Dufap/Documentation.docc/Runtime.md#action-lifecycle) for the difference between handler completion, cancellation and routing failure.

## Examples

### Login form with payload-free logging

The [login example](Examples/LoginExample/LoginExample.swift) handles typing synchronously and submits asynchronously. Its generated action names omit all typed text, including partially entered addresses. The [plugin example](Examples/PluginExamples/PluginExamples.swift) registers a submit observer and enables logging and tracing in debug builds.

Include both files in the app target. Register the plugins once at startup and keep the view model alive across redraws:

```swift
import Dufap
import SwiftUI

@main
struct ExampleApp: App {
    @StateObject
    private var model = AnyViewModel(LoginExampleViewModel())

    init() {
        configurePlugins()
    }

    var body: some Scene {
        WindowGroup {
            LoginExampleView(model)
        }
    }
}
```

### Search screen with async work and cancellation

This example separates inline updates on the main actor from async work. `queryChanged` is sync, `search` is async, and repeated `.search` actions share the same generated `cancelID`, so the previous search task is cancelled by `AnyViewModel`.

```swift
import Dufap
import SwiftUI

nonisolated struct SearchState: StateProtocol {
    var query = ""
    var results: [String] = []
    var isLoading = false
    var message = "Type a query"
}

@Action
nonisolated enum SearchAction {
    case queryChanged(String)
    case clear
    case search

    var triggerMode: TriggerMode {
        switch self {
        case .queryChanged, .clear:
            return .sync
        case .search:
            return .async
        }
    }
}

nonisolated struct SearchService {
    func search(_ query: String) async throws -> [String] {
        try await Task.sleep(nanoseconds: 500_000_000)
        return [
            "\(query) overview",
            "\(query) examples",
            "\(query) best practices"
        ]
    }
}

@MainActor
@ViewModel(action: SearchAction.self)
final class SearchViewModel {
    var state: SearchState
    private let service: SearchService
    private var generation = 0

    init(state: SearchState = SearchState(), service: SearchService = SearchService()) {
        self.state = state
        self.service = service
    }

    func trigger(action: SearchAction.SyncAction) {
        generation += 1
        bag.cancel(id: SearchAction.search.cancelID)
        switch action {
        case .queryChanged(let query):
            state = SearchState(query: query, message: query.isEmpty ? "Type a query" : "Ready")
        case .clear:
            state = SearchState()
        }
    }

    func triggerAsync(action: SearchAction.AsyncAction) async {
        switch action {
        case .search:
            let query = state.query.trimmingCharacters(in: .whitespacesAndNewlines)

            guard !query.isEmpty else {
                state.message = "Type a query"
                return
            }

            generation += 1
            let request = generation
            state.isLoading = true
            state.message = "Searching"
            defer {
                if generation == request { state.isLoading = false }
            }

            do {
                let results = try await service.search(query)

                guard !Task.isCancelled else { return }

                state.results = results
                state.message = results.isEmpty ? "No results" : "\(results.count) results"
            } catch {
                guard !Task.isCancelled else { return }

                state.results = []
                state.message = "Search failed"
            }
        }
    }
}

@ViewWith(state: SearchState.self, action: SearchAction.self)
struct SearchView: View {
    @ObservedObject
    var viewModel: AnyViewModel<SearchState, SearchAction>

    init(_ viewModel: AnyViewModel<SearchState, SearchAction>) {
        self.viewModel = viewModel
    }

    var body: some View {
        VStack(spacing: 12) {
            HStack {
                TextField(
                    "Search",
                    text: viewModel.binding(\.query, onChange: SearchAction.queryChanged)
                )

                Button("Clear") {
                    viewModel.trigger(action: .clear)
                }

                Button("Search") {
                    viewModel.trigger(action: .search)
                }
            }

            if viewModel.isLoading {
                ProgressView()
            }

            Text(viewModel.message)

            List(viewModel.results, id: \.self) { result in
                Text(result)
            }
        }
        .padding()
    }
}
```

## Acknowledgements

- [SwiftUI Architectures](https://github.com/quickbirdeng/SwiftUI-Architectures) and [ViewState MVVM](https://quickbirdstudios.com/blog/swiftui-architecture-redux-mvvm/)
- [The Composable Architecture](https://github.com/pointfreeco/swift-composable-architecture) and [Point-Free](https://www.pointfree.co/collections/composable-architecture)
