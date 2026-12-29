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
import SwiftUI

/// An observable wrapper that reads state directly from the concrete view model.
@dynamicMemberLookup
@MainActor
public class AnyViewModel<S: StateProtocol, A: ActionProtocol>: ObservableObject {
    private let stateProvider: () -> S
    private let wrappedTrigger: (A.SA) -> Void
    private let wrappedTriggerAsync: @MainActor (A.AA) async -> Bool
    private let bagProvider: () -> CancellableBag
    private var observation: AnyCancellable?

    public var state: S { stateProvider() }

    /// Retains the view model and forwards its `objectWillChange` notifications.
    public init<V: ViewModelProtocol>(_ viewModel: V) where V.S == S, V.A == A {
        stateProvider = { viewModel.state }
        wrappedTrigger = viewModel.trigger
        wrappedTriggerAsync = { [weak viewModel] action in
            guard let viewModel else { return false }
            await viewModel.triggerAsync(action: action)
            return true
        }
        bagProvider = { viewModel.bag }

        // Resolve Combine's synthesized publisher once, outside the update path.
        observation = viewModel.objectWillChange.sink { [objectWillChange] _ in
            objectWillChange.send()
        }
    }

    /// Runs sync handlers inline and schedules async handlers on the main actor.
    /// An async action replaces pending work with the same `cancelID` in this view model.
    public func trigger(action: A) {
        _ = dispatch(action)
    }

    /// Waits for this handler and forwards caller cancellation only to this run.
    /// A caller already cancelled at entry does not dispatch the action.
    /// Cancelling the caller requests task cancellation. Its bag entry remains until
    /// the handler returns, an explicit removal or a replacement under the same key.
    public func send(_ action: A) async {
        guard !Task.isCancelled, let task = dispatch(action) else { return }
        await withTaskCancellationHandler {
            await task.value
        } onCancel: {
            task.cancel()
        }
    }

    private func dispatch(_ action: A) -> Task<Void, Never>? {
        let lifecycle = ActionLifecycle(action)
        if let sync = A.SA(from: action) {
            wrappedTrigger(sync)
            lifecycle?.finish(.didTrigger)
            return nil
        }
        guard let asyncAction = A.AA(from: action) else {
            lifecycle?.finish(.didFail, error: "Unhandled action type")
            assertionFailure("Unhandled action type: \(A.self)")
            return nil
        }

        let bag = bagProvider()
        let id = action.cancelID
        let run = ActionRun(lifecycle: lifecycle)
        // A SwiftUI rebuild may replace the wrapper while the same model is still in use.
        let task = Task { [wrappedTriggerAsync, weak bag] in
            let handled = Task.isCancelled ? false : await wrappedTriggerAsync(asyncAction)
            let current = bag?.removeAction(id: id, matching: run) == true
            run.finish(handled && current && !Task.isCancelled ? .didTrigger : .didCancel)
        }
        let previous = bag.replace(id: id, with: CancellableTask(task, run: run))
        (previous as? CancellableTask)?.run?.finish(.didCancel)
        return task
    }

    /// Reads a property from the current state.
    public subscript<Value>(dynamicMember keyPath: KeyPath<S, Value>) -> Value {
        state[keyPath: keyPath]
    }

    /// Returns a binding that reads the current value and ignores writes.
    public func binding<Value>(_ keyPath: WritableKeyPath<S, Value>) -> Binding<Value> {
        Binding(
            get: { self.state[keyPath: keyPath] },
            set: { _ in }
        )
    }

    /// Returns a binding that sends an action only when the new value differs from state.
    /// With `@Pathable(.case)`, changing only a route's payload compares equal.
    /// Use `@Pathable(.value)` when a new payload should trigger an action.
    public func binding<Value: Equatable>(
        _ keyPath: WritableKeyPath<S, Value>,
        onChange: @escaping (Value) -> A
    ) -> Binding<Value> {
        Binding(
            get: { self.state[keyPath: keyPath] },
            set: { newValue in
                if self.state[keyPath: keyPath] != newValue {
                    self.trigger(action: onChange(newValue))
                }
            }
        )
    }
}

extension AnyViewModel: @MainActor Identifiable where S: Identifiable {
    public var id: S.ID { state.id }
}
