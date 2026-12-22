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

/// The start or outcome of one action dispatch.
public enum ActionLifecyclePhase: Equatable {
    case willTrigger
    case didTrigger
    case didCancel
    case didFail
}

/// An event shared by the plugins registered when dispatch began.
public struct ActionLifecycleEvent {
    public let phase: ActionLifecyclePhase
    /// The original action, including any private payload. Do not log it directly.
    public let action: any ActionProtocol
    public let timestamp: Date
    public let actionDescription: String
    /// Elapsed seconds since dispatch began, or `nil` for the initial event.
    public let duration: TimeInterval?
    public let errorDescription: String?

    public init(
        phase: ActionLifecyclePhase,
        action: any ActionProtocol,
        timestamp: Date = Date(),
        actionDescription: String? = nil,
        duration: TimeInterval? = nil,
        errorDescription: String? = nil
    ) {
        self.phase = phase
        self.action = action
        self.timestamp = timestamp
        self.actionDescription = actionDescription ?? ActionLogDescription.describe(action)
        self.duration = duration
        self.errorDescription = errorDescription
    }
}

enum ActionLogDescription {
    static func describe(_ action: any ActionProtocol) -> String {
        if let action = action as? any LoggableAction {
            return action.logDescription
        }

        return action.actionName
    }
}

/// Each dispatch has its own plugin snapshot and start time, even for the same `cancelID`.
@MainActor
struct ActionLifecycle {
    private let plugins: [ActionPlugin]
    private let start: ActionLifecycleEvent
    private let startTime: UInt64

    init?(_ action: any ActionProtocol) {
        plugins = ActionPluginRegistry.all()
        guard !plugins.isEmpty else { return nil }
        startTime = DispatchTime.now().uptimeNanoseconds
        start = ActionLifecycleEvent(phase: .willTrigger, action: action)
        ActionPluginRegistry.send(start, to: plugins)
    }

    func finish(_ phase: ActionLifecyclePhase, error: String? = nil) {
        let event = ActionLifecycleEvent(
            phase: phase,
            action: start.action,
            actionDescription: start.actionDescription,
            duration: TimeInterval(DispatchTime.now().uptimeNanoseconds - startTime) / 1_000_000_000,
            errorDescription: error
        )
        ActionPluginRegistry.send(event, to: plugins)
    }
}

/// A replacement can report cancellation before the old handler returns.
@MainActor
final class ActionRun {
    private var lifecycle: ActionLifecycle?

    init(lifecycle: ActionLifecycle?) {
        self.lifecycle = lifecycle
    }

    func finish(_ phase: ActionLifecyclePhase) {
        let pending = lifecycle
        lifecycle = nil
        pending?.finish(phase)
    }
}
