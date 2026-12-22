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

/// A recorded event that keeps the description without retaining the original action.
public struct ActionTrace: Equatable {
    public let phase: ActionLifecyclePhase
    public let actionType: String
    public let actionDescription: String
    public let timestamp: Date
    public let duration: TimeInterval?
    public let errorDescription: String?

    public init(
        phase: ActionLifecyclePhase,
        actionType: String,
        actionDescription: String,
        timestamp: Date,
        duration: TimeInterval?,
        errorDescription: String?
    ) {
        self.phase = phase
        self.actionType = actionType
        self.actionDescription = actionDescription
        self.timestamp = timestamp
        self.duration = duration
        self.errorDescription = errorDescription
    }
}

/// Keeps a bounded history of lifecycle events in memory.
/// The lock protects both the buffer and its cursor, including reads from other threads.
public final class ActionTracer: ActionPlugin, @unchecked Sendable {
    private let lock = NSLock()
    private let limit: Int
    private var buffer: [ActionTrace] = []
    private var oldest = 0

    /// Retains at least one event, even when `limit` is zero or negative.
    public init(limit: Int = 200) {
        self.limit = max(1, limit)
    }

    /// Returns a snapshot in recording order, oldest first.
    public var traces: [ActionTrace] {
        lock.withLock {
            guard oldest != 0 else { return buffer }
            return Array(buffer[oldest...] + buffer[..<oldest])
        }
    }

    public func removeAll() {
        lock.withLock {
            buffer.removeAll()
            oldest = 0
        }
    }

    public func receive(_ event: ActionLifecycleEvent) {
        let trace = ActionTrace(
            phase: event.phase,
            actionType: String(describing: type(of: event.action)),
            actionDescription: event.actionDescription,
            timestamp: event.timestamp,
            duration: event.duration,
            errorDescription: event.errorDescription
        )
        lock.withLock {
            if buffer.count < limit {
                buffer.append(trace)
            } else {
                buffer[oldest] = trace
                oldest = (oldest + 1) % limit
            }
        }
    }
}
