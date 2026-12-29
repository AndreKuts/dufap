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

import Foundation

/// Observes dispatch and its outcome inline on the main actor.
/// A `willTrigger` callback runs before the async task enters the bag.
/// Defer follow-up actions until the current dispatch returns to avoid nesting replacements.
public protocol ActionPlugin: Sendable {
    @MainActor
    func receive(_ event: ActionLifecycleEvent)
}

/// A thread-safe registry of plugins shared by all view models.
public enum ActionPluginRegistry {
    private static let lock = NSLock()
    nonisolated(unsafe) private static var plugins: [ActionPlugin] = []

    /// Registers each object once by identity and each value plugin once by type.
    public static func register(_ plugin: ActionPlugin) {
        let isObject = type(of: plugin) is AnyObject.Type
        lock.withLock {
            let duplicate = plugins.contains { existing in
                guard type(of: existing) == type(of: plugin) else { return false }
                return !isObject || (existing as AnyObject) === (plugin as AnyObject)
            }
            if !duplicate { plugins.append(plugin) }
        }
    }

    /// Returns the current plugins in registration order.
    public static func all() -> [ActionPlugin] {
        lock.withLock { plugins }
    }

    /// Removes all registrations. In-flight actions retain their original plugin snapshots.
    public static func removeAll() {
        // Release plugins outside the lock. Their deinitializers may query the registry.
        var removed: [ActionPlugin] = []
        lock.withLock { swap(&plugins, &removed) }
    }

    @MainActor
    static func send(_ event: ActionLifecycleEvent, to plugins: [ActionPlugin]) {
        for plugin in plugins { plugin.receive(event) }
    }
}
