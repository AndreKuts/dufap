# Runtime

Plugins observe action dispatch without changing how the view model handles an action.

## Action lifecycle

Implement ``ActionPlugin`` with one `receive(_:)` method. Check `event.phase` for `willTrigger` and one terminal event. Callbacks run inline on the main actor. Keep them short.

The original action is visible at both phases. Treat it as private. When an observer dispatches another action inline from `willTrigger`, the nested dispatch finishes registering before the outer action enters the bag. The outer action can therefore replace the nested run. A `didCancel` observer can also replace a just-registered successor. Prefer observers without dispatch side effects. If a follow-up is unavoidable, enqueue it on the main actor after the callback returns.

The registry keeps one registration per class instance or value type. Removing registrations does not change the snapshot held by an action already in progress.

- `didTrigger` means the handler returned without cancellation. It does not guarantee a successful service call.
- `didCancel` reports cancellation. A replacement reports it immediately. A handler skipped because its view model was released also reports cancellation. Cancelling a task directly reports it when the task exits.
- `didFail` reports an unroutable action. View models handle service errors themselves.

## Cancellation

Use the view model's existing ``CancellableBag`` for its entire lifetime. Calling `cancel(id:)` or `cancelAll()` removes matching bag entries immediately. Cancelling the caller of `send(_:)` requests cancellation of that caller's own task. The bag entry can remain until the handler exits or a replacement arrives. A handler suspended in non-cooperative work can still retain the view model. Always recheck cancellation before committing UI state, including errors and loading indicators. Custom resources must be `Sendable` and may be cancelled on any thread. Store UI observations on the main actor. If cancelled from another thread, their cleanup runs later on the main actor.

## Repeated actions

Choose ownership before choosing a key. The model shares one bag across all its wrappers. Sync actions run inline. For async actions the following policies are application decisions.

| Intent | Where to handle a repeat | Completion and cancellation |
| --- | --- | --- |
| Latest search | Use a single key for the query action. | Each send waits for its own handler. Only the latest request may publish results, errors and loading state. |
| Same read | The model owns a finite task per account, request and access revision. Repeated handlers await it. | Cancelling one waiter leaves the read available to the others. Invalidate the task and reject stale responses when the context changes. |
| Data changed during a read | Mark the active read dirty. Consume that flag before starting the next pass. | The event sender returns immediately. Waiting UI handlers stay until the last pass. Do not await the operation from its own callback. |
| Independent edits | Give each item a stable local key. | Each handler waits for its own edit. Different keys can complete in either order. Give retries of the same edit a separate admission rule. |
| Submit once | Reject duplicates at the UI entry and protect the accepted operation in the service. | An ignored tap returns immediately. Let the service decide if an accepted write can be cancelled. A cancelled handler cannot undo an external write. |
| Commands in order | Serialize conflicting writes at the resource owner. | Each handler awaits its command's outcome. Explicitly define whether a queued command may be withdrawn before it starts. |

A `cancelID` controls replacement in the bag. It does not implement mutual exclusion or deduplication. Avoid deriving it from user-entered values. Keep observation keys distinct from action keys. Replacing a task never gives its old completion permission to remove the new entry.

## Tracing

Register `ActionTracer` to keep an in-memory timeline of recent actions:

```swift
let tracer = ActionTracer()
ActionPluginRegistry.register(tracer)
```

## Testing

`await tester.send(action)` uses the same dispatch as SwiftUI and waits for that handler to return before reading state. It does not wait for separate tasks started by the handler. For independent work, subscribe to the state publisher before dispatch and use a bounded expectation for the observable result. A published snapshot can reach subscribers before a direct state read reflects the assignment.

## Plugin patterns

### Logging

The logger and tracer default to case names for macro actions and type names for manual actions. Implement `LoggableAction` only to provide an explicit sanitized description. The email mask retains the domain and first local character. The password mask has a fixed length. Omit sensitive fields or use `PrivacyMask.hidden(_:)` for a fixed mask.

### Analytics bridge

Use `willTrigger` to record user intent, such as a submit tap. Plugins can access the original action. Forward only explicitly selected fields.

### Debug timeline

Read `tracer.traces` for a snapshot in recording order. The tracer retains up to 200 events by default. Call `tracer.removeAll()` to clear the history without unregistering the plugin.
