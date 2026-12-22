# Architecture

Dufap keeps the UI flow explicit:

1. SwiftUI sends an action.
2. `AnyViewModel` routes it to sync or async handling.
3. The concrete view model updates its state on the main actor.
4. SwiftUI observes the new state.

The view model and wrapper are isolated to `@MainActor`. The wrapper reads the model's state directly and forwards `objectWillChange` to SwiftUI. Sync handlers run inline. Code in another async context can use `await viewModel.trigger(action: action)` to enter the main actor.

Async handlers run in a task on the same actor. Move expensive work into a service outside the main actor. A new async action with the same `cancelID` cancels the previous task in that model's bag. Check `Task.isCancelled` after suspension before publishing results or errors.

## Ownership and cancellation

Rebuilding a wrapper does not cancel work in the model's bag. Use `await viewModel.send(action)` in SwiftUI tasks to wait for completion and forward cancellation. A running handler may keep the model alive until it exits.

## Common mistakes

- Do not perform expensive work in sync actions.
- Do not log raw sensitive action payloads.
- Do not use background state mutation as an optimization.

## Choosing an action mode

- Use sync actions for typing, toggles, counters, and navigation.
- Use async actions for network requests, database queries and file I/O.

See <doc:Runtime> for cancellation events and logging rules.
