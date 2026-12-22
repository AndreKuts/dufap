# Runtime

Plugins observe action dispatch without changing how the view model handles an action.

## Action lifecycle

Implement ``ActionPlugin`` with one `receive(_:)` method. Check `event.phase` for `willTrigger` and one terminal event. Callbacks run inline on the main actor. Keep them short.

The registry keeps one registration per class instance or value type. Removing registrations does not change the snapshot held by an action already in progress.

- `didTrigger` means the handler returned without cancellation. It does not guarantee a successful service call.
- `didCancel` reports cancellation. A replacement reports it immediately. A handler skipped because its view model was released also reports cancellation. Cancelling a task directly reports it when the task exits.
- `didFail` reports an unroutable action. View models handle service errors themselves.

## Cancellation

Use the view model's existing ``CancellableBag`` for its entire lifetime. A cancellation request removes the entry immediately. Custom resources must be `Sendable` and may be cancelled on any thread. Store UI observations on the main actor. If cancelled from another thread, their cleanup runs later on the main actor.

## Tracing

Register `ActionTracer` to keep an in-memory timeline of recent actions:

```swift
let tracer = ActionTracer()
ActionPluginRegistry.register(tracer)
```

## Testing

`await tester.send(action)` uses the same dispatch as SwiftUI and waits for that handler to return before reading state. It does not wait for separate tasks started by the handler.

## Plugin patterns

### Logging

The logger and tracer default to case names for macro actions and type names for manual actions. Implement `LoggableAction` only to provide an explicit sanitized description. The email mask retains the domain and first local character. The password mask has a fixed length. Omit sensitive fields or use `PrivacyMask.hidden(_:)` for a fixed mask.

### Analytics bridge

Use `willTrigger` to record user intent, such as a submit tap. Plugins can access the original action. Forward only explicitly selected fields.

### Debug timeline

Read `tracer.traces` for a snapshot in recording order. The tracer retains up to 200 events by default. Call `tracer.removeAll()` to clear the history without unregistering the plugin.
