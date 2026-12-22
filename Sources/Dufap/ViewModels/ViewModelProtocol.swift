//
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

import Combine

/// The concrete view model owns state and publishes its changes on the main actor.
@MainActor
public protocol ViewModelProtocol: ObservableObject, Sendable where ObjectWillChangePublisher.Output == Void {
    associatedtype A: ActionProtocol
    associatedtype S: StateProtocol

    var state: S { get }
    var statePublisher: Published<S>.Publisher { get }

    /// Keep one bag for the lifetime of the view model. Cancel entries instead of replacing it.
    var bag: CancellableBag { get }

    /// Handles a sync action before `trigger(action:)` returns.
    func trigger(action: A.SA)

    /// Handles an async action. Check cancellation after suspension before publishing results or errors.
    func triggerAsync(action: A.AA) async
}

/// An unused action mode has no values and requires no handler.
extension Never: AsyncActionProtocol, SyncActionProtocol {
    public init?(from original: any ActionProtocol) { nil }
}

public extension ViewModelProtocol where A.AA == Never {
    func triggerAsync(action: Never) async {}
}

public extension ViewModelProtocol where A.SA == Never {
    func trigger(action: Never) {}
}
