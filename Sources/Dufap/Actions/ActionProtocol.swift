//
//  Copyright 2025 Andrew Kuts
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

/// An action routed to a sync or async handler.
public protocol ActionProtocol {
    associatedtype SA: SyncActionProtocol
    associatedtype AA: AsyncActionProtocol

    /// Declare this property inside the enum for `@Action` to read it. The default is `.sync`.
    var triggerMode: TriggerMode { get }

    /// An async action replaces pending work with this key in the same view model.
    /// The default key prefixes `actionName` with `cancel_`.
    var cancelID: String { get }

    /// A payload-free label. `@Action` uses the case name; manual conformances use the type name.
    var actionName: String { get }
}

/// Conversion returns `nil` for an action of another type or mode.
public protocol SyncActionProtocol {
    init?(from original: any ActionProtocol)
}

/// Conversion returns `nil` for an action of another type or mode.
public protocol AsyncActionProtocol {
    init?(from original: any ActionProtocol)
}

public extension ActionProtocol {
    var triggerMode: TriggerMode { .sync }
    var actionName: String { String(describing: Self.self) }
    var cancelID: String { "cancel_" + actionName }
}
