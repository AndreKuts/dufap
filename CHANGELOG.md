# Release notes

## 4.0.1

This patch keeps the 4.0.0 public runtime API, deployment targets and default cancellation behavior.

- Use payload-free action labels in the login example. Keep the public masking helpers available to clients.
- Clarify cancellation, nested plugin dispatch, model lifetime, binding equality and independent task ownership.
- Give macro diagnostics stable identifiers and highlight ambiguous declarations. Offer a Fix-It for a simple immutable model state. Keep existing explicit client aliases supported.
- Preserve explicit `nonisolated` action and route declarations when the client defaults to `MainActor` isolation.
- Check consumer compilation and add an iOS client that exercises the public API.

## 4.0.0

Dufap 4 changes the plugin and cancellation APIs. Review the [migration guide](README.md#migration-from-30) before upgrading from 3.0.

### Breaking changes

- The macOS minimum is now 13. Swift 6.2 or later is required.
- Implement `ActionPlugin.receive(_:)` on the main actor. Plugins must be `Sendable`. Registration ignores duplicate instances and repeated value types.
- The generated `bag` is immutable. `CancellableBag` is final and accepts sendable keys and resources. Store UI observation tokens on the main actor.
- Move `triggerMode` into the action enum. Conditional cases require a conditional enum declaration for `@Action` and case-based `@Pathable`.
- Replace `CancellationStore` and `CancellableTask` with the public task storage and cancellation APIs. `ScreenVisibility` is an [optional helper](Extras/ScreenVisibility.swift).

### Behavior

- Sync actions update state inline. Use `await send(_:)` to wait for an async handler and forward caller cancellation.
- Rebuilding a wrapper no longer cancels work owned by the view model. Skipped and superseded handlers report cancellation once.
- Default action names omit payloads. The password mask no longer exposes the input length.
- The package accepts SwiftSyntax 602 through 604. See the [examples](Examples/README.md) and [Fieldnotes demo](Demo/README.md) for working integrations.
