# Macros

Dufap macros connect a SwiftUI view to its state and typed action handlers.

## Actions and view models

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

`@Action` generates a sync `triggerMode` unless the enum body declares it. Do not declare it in an extension. To classify all cases as async, declare `var triggerMode: TriggerMode { .async }`. For mixed modes, switch on `self` in that property. Match cases by name without conditions. Each case has one mode, regardless of its associated values.

Implement `trigger(action:)` for the sync input type (`SA`) and `triggerAsync(action:)` for the async input type (`AA`). An unused mode is `Never` and needs no handler.

Import `Combine` or `SwiftUI` in the file that declares the model so the generated `Published` references resolve. For a nested or imported action named `A`, pass a qualified name such as `Feature.A.self`.

`@ViewModel` adds ``ViewModelProtocol`` conformance, an immutable cancellation bag and a state publisher. It adds `@Published` to the stored `var state` unless the property already has it.

Reserve `bag` and `statePublisher` for the model macro. A simple immutable state declaration offers a Fix-It to change `let` to `var`. Prefer the generated aliases. If a client declares its own `A` or `S`, check the resulting type in a consumer target. A syntax macro cannot resolve arbitrary type aliases.

## SwiftUI views

Apply `@ViewWith(state: CounterState.self, action: CounterAction.self)` to a SwiftUI struct to add ``ViewProtocol`` conformance. Declare the observed `viewModel` property and its initializer in the view.

## Route identity

`@Pathable` defaults to case identity. It ignores associated values, so the payload need not be `Hashable`. With `@Pathable(.value)`, the route itself is the identifier and all associated values must be `Hashable`.

The two-way binding checks equality before dispatch. With case identity, replacing `detail(1)` with `detail(2)` compares equal, including inside an array or an optional. The old payload remains. Choose value identity for a navigation path that must observe those changes. Writing the same value again sends no action. Use distinct names for routes with case identity.

## Conditional cases

For `@Action` and case-based `@Pathable`, put `#if` around the entire annotated enum instead of individual cases. The macros cannot determine which branches the compiler enables. Value-based `@Pathable(.value)` supports conditional cases through Swift's synthesized conformance.
