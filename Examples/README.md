# Dufap examples

Each example uses the public `Dufap` API. Add the relevant Swift files to an app target that imports `Dufap`. The root `swift test` command builds the examples without shipping them in the library product.

- [Counter](CounterExample/CounterExample.swift): update state inline with sync actions.
- [Login](LoginExample/LoginExample.swift): validate input, submit asynchronously and keep typed input out of logs and traces by using the generated case names.
- [Async loading](AsyncLoadingExample/AsyncLoadingExample.swift): cancel a pending refresh when a new request starts.
- [Cancellation keys](CancellationKeys/CancellationKeys.swift) assigns independent keys to drafts and one shared key to preview requests. The example uses opaque local identifiers.
- [Navigation](NavigationExample/NavigationExample.swift): distinguish routes by their associated values with `@Pathable(.value)`. The view requires `NavigationStack` (iOS 16, macOS 13 or equivalent).
- [Plugins](PluginExamples/PluginExamples.swift): record submit taps without recording keystrokes in analytics. Include the login example and call `configurePlugins()` once at startup. Debug builds also log and trace actions.

The examples declare their data types and stateless plugins as `nonisolated` so they also work in app targets with [default MainActor isolation](../README.md#apps-with-default-mainactor-isolation).
