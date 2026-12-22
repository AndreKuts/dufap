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

/// Supplies a custom description shared by loggers and tracers.
///
/// Return only information that is safe to record. Dufap does not redact the result.
public protocol LoggableAction {
    var logDescription: String { get }
}

/// Formats values for custom log descriptions. Partial masks still reveal some information.
public enum PrivacyMask {
    /// Returns a fixed mask without inspecting the password.
    public static func password(_ value: String) -> String {
        "••••••"
    }

    /// Preserves the first character of the local part and the domain when `@` is present.
    public static func email(_ value: String) -> String {
        guard let at = value.firstIndex(of: "@") else { return "•••" }

        let name = value[..<at]
        let masked = String(name.prefix(1)) + "****"
        return masked + String(value[at...])
    }

    /// Returns a fixed mask independent of the value and its length.
    public static func hidden(_ value: String) -> String {
        "••••"
    }
}

/// Prints lifecycle events using their shared descriptions.
///
/// Output is queued by default. The start and completion switches do not suppress
/// cancellation or routing failures.
public struct LoggerActionPlugin: ActionPlugin {
    private static let outputQueue = DispatchQueue(label: "com.dufap.logger_action_plugin.output")

    private let logsWillTrigger: Bool
    private let logsDidTrigger: Bool
    private let asyncOutput: Bool

    public init(
        logsWillTrigger: Bool = true,
        logsDidTrigger: Bool = true,
        asyncOutput: Bool = true
    ) {
        self.logsWillTrigger = logsWillTrigger
        self.logsDidTrigger = logsDidTrigger
        self.asyncOutput = asyncOutput
    }

    public func receive(_ event: ActionLifecycleEvent) {
        let label: String
        switch event.phase {
        case .willTrigger:
            guard logsWillTrigger else { return }
            label = "Will trigger"
        case .didTrigger:
            guard logsDidTrigger else { return }
            label = "Did trigger"
        case .didCancel:
            label = "Did cancel"
        case .didFail:
            label = "Did fail"
        }
        let error = event.errorDescription.map { " error=\($0)" } ?? ""
        log("\(label) action \(type(of: event.action)): \(event.actionDescription)\(error)")
    }

    /// Returns the custom log description if provided, otherwise the action name.
    public func actionDescription(for action: any ActionProtocol) -> String {
        ActionLogDescription.describe(action)
    }

    private func log(_ message: String) {
        if asyncOutput {
            Self.outputQueue.async {
                print(message)
            }
        } else {
            print(message)
        }
    }
}
