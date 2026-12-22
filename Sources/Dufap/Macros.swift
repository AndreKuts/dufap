//  Copyright 2025 Andrew Rew
//
//  Licensed under the Apache License, Version 2.0 (the "License");
//  you may not use this file except in compliance with the License.
//  You may obtain a copy of the License at
//
//      http://www.apache.org/licenses/LICENSE-2.0
//
//  Unless required by applicable law or agreed to in writing, software
//  distributed under the License is distributed on an "AS IS" BASIS,
//  WITHOUT WARRANTIES OR CONDITIONS OF ANY KIND, either express or implied.
//  See the License for the specific language governing permissions and
//  limitations under the License.
//

/// Adds ``ViewProtocol`` conformance to a SwiftUI struct.
///
/// Declare the observed `viewModel` property and its initializer in the view.
@attached(extension, conformances: ViewProtocol, names: named(S), named(A))
public macro ViewWith<S: StateProtocol, A: ActionProtocol>(state: S.Type, action: A.Type) =
    #externalMacro(module: "DufapMacros", type: "ViewStateActionMacro")

/// Adds ``ViewModelProtocol`` conformance to a class annotated with `@MainActor`.
///
/// Import `Combine` or `SwiftUI` to make `Published` available in the expansion.
/// Declare a stored `var state` and the action handlers. The macro adds `@Published` if needed,
/// the action alias `A` if missing, an immutable cancellation bag and a state publisher.
@attached(peer, names: suffixed(DufapAction))
@attached(extension, conformances: ViewModelProtocol)
@attached(member, names: arbitrary)
@attached(memberAttribute)
public macro ViewModel<A: ActionProtocol>(action: A.Type) =
    #externalMacro(module: "DufapMacros", type: "ViewModelMacro")

/// Generates typed inputs for sync and async handlers and a default payload-free case name.
///
/// Declare `triggerMode` in the enum body, not an extension. The macro supplies `.sync` by default.
@attached(extension, conformances: ActionProtocol)
@attached(member, names: arbitrary)
public macro Action() = #externalMacro(module: "DufapMacros", type: "ActionMacro")

/// Generates route identity, hashing and equality using ``PathableIdentity``.
@attached(
    extension, conformances: Hashable, Equatable, Identifiable, names: named(index), named(id),
    named(hash(into:)), named(==))
public macro Pathable(_ identity: PathableIdentity = .case) =
    #externalMacro(module: "DufapMacros", type: "PathMacro")

/// Determines which parts of a route contribute to its identity.
public enum PathableIdentity {
    /// Uses the case index and ignores associated values. This is the default.
    case `case`

    /// Uses the entire route. All associated values must conform to `Hashable`.
    case value
}
