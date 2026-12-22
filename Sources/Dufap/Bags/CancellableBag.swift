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

import Combine
import Foundation

/// A resource whose cancellation can safely be requested from any thread.
public protocol DufapCancellable: Sendable {
    func dufapCancel()
}

/// Stores resources by key and cancels them on replacement or deallocation.
///
/// The lock guards all access to the dictionary. Only sendable keys and values enter it.
/// Cancellation callbacks run outside the lock and may reenter the bag.
/// Observation tokens are removed immediately, but off-main cancellation schedules
/// their cleanup on the main actor.
public final class CancellableBag: @unchecked Sendable {
    private var items: [AnyHashable: any DufapCancellable] = [:]
    private let lock = NSLock()

    public init() {}

    deinit { cancelAll() }

    /// Removes the resource, requests cancellation and returns it, or returns `nil` if absent.
    @discardableResult
    public func cancel(id: some Hashable & Sendable) -> (any DufapCancellable)? {
        replace(id: id, with: nil)
    }

    /// Cancels the current entries without waiting for tasks to finish.
    /// Entries added by cancellation callbacks stay in the bag.
    public func cancelAll() {
        let previous = lock.withLock {
            let previous = items
            items = [:]
            return previous
        }
        for item in previous.values { item.dufapCancel() }
    }

    /// Replaces the entry and cancels the old resource before returning. Pass `nil` to remove it.
    public func add(id: some Hashable & Sendable, _ item: (any DufapCancellable)?) {
        _ = replace(id: id, with: item)
    }

    func replace(
        id: some Hashable & Sendable, with item: (any DufapCancellable)?
    ) -> (any DufapCancellable)? {
        let previous = lock.withLock {
            if let item { return items.updateValue(item, forKey: id) }
            return items.removeValue(forKey: id)
        }
        previous?.dufapCancel()
        return previous
    }

    // A cancelled task can resume after its replacement has already started.
    func removeAction(id: String, matching run: ActionRun) -> Bool {
        lock.withLock {
            guard (items[id] as? CancellableTask)?.run === run else { return false }
            items[id] = nil
            return true
        }
    }
}

/// Associates a task with its action run so a stale completion cannot remove a replacement.
final class CancellableTask: DufapCancellable {
    private let task: Task<Void, Never>
    let run: ActionRun?

    init(_ task: Task<Void, Never>, run: ActionRun? = nil) {
        self.task = task
        self.run = run
    }

    func dufapCancel() { task.cancel() }
}

// Observation tokens can own UI callbacks. Never transfer them to the cancelling thread.
@MainActor
private final class ObservationCancellation: DufapCancellable {
    private var cleanup: (() -> Void)?

    init(_ cleanup: @escaping () -> Void) {
        self.cleanup = cleanup
    }

    nonisolated func dufapCancel() {
        if Thread.isMainThread {
            MainActor.assumeIsolated { finish() }
        } else {
            Task { @MainActor in finish() }
        }
    }

    private func finish() {
        let pending = cleanup
        cleanup = nil
        pending?()
    }
}

public extension Task where Success == Void, Failure == Never {
    /// Stores this task in the bag and cancels any previous entry for `id`.
    func store(in bag: CancellableBag, as id: some Hashable & Sendable) {
        bag.add(id: id, CancellableTask(self))
    }
}

@MainActor
public extension AnyCancellable {
    /// Stores this subscription in the bag and cancels any previous entry for `id`.
    func store(in bag: CancellableBag, as id: some Hashable & Sendable) {
        bag.add(id: id, ObservationCancellation { self.cancel() })
    }
}

@MainActor
public extension NSKeyValueObservation {
    /// Stores this observation in the bag and cancels any previous entry for `id`.
    func store(in bag: CancellableBag, as id: some Hashable & Sendable) {
        bag.add(id: id, ObservationCancellation { self.invalidate() })
    }
}

@MainActor
public extension NSObjectProtocol {
    /// Stores a notification observer registered with the default notification center.
    func store(in bag: CancellableBag, as id: some Hashable & Sendable) {
        store(in: bag, as: id, center: .default)
    }

    /// Stores a notification observer for removal from the center that registered it.
    func store(in bag: CancellableBag, as id: some Hashable & Sendable, center: NotificationCenter) {
        bag.add(id: id, ObservationCancellation { center.removeObserver(self) })
    }
}
