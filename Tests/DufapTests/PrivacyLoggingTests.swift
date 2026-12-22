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

import Dufap
import XCTest

@MainActor
final class PrivacyLoggingTests: XCTestCase {
    func testPasswordMaskDoesNotRevealLength() {
        XCTAssertEqual(PrivacyMask.password("abc"), "••••••")
        XCTAssertEqual(PrivacyMask.password("supersecret"), PrivacyMask.password(""))
        XCTAssertEqual(PrivacyMask.password("supersecret"), PrivacyMask.password("abc"))
    }

    func testPartialEmailAndFixedHiddenMasks() {
        XCTAssertEqual(PrivacyMask.email("andrew@example.com"), "a****@example.com")
        XCTAssertEqual(PrivacyMask.email("invalid"), "•••")
        XCTAssertEqual(PrivacyMask.hidden("token"), "••••")
    }

    func testLoggerUsesLoggableActionDescription() {
        let action = SensitiveAction(email: "andrew@example.com", password: "secret")
        let description = LoggerActionPlugin().actionDescription(for: action)

        XCTAssertEqual(description, "login(a****@example.com, ••••••)")
        XCTAssertFalse(description.contains("andrew@example.com"))
        XCTAssertFalse(description.contains("secret"))
    }

    func testFallbackOmitsCustomDescriptionAndAssociatedValues() {
        let action = FallbackAction(value: 7)
        let description = LoggerActionPlugin().actionDescription(for: action)

        XCTAssertEqual(description, "FallbackAction")

        let tracer = ActionTracer()
        let sensitive = MockAction.async("private-token")
        tracer.receive(.init(phase: .willTrigger, action: sensitive))
        XCTAssertEqual(tracer.traces.first?.actionDescription, "async")
        XCTAssertEqual(LoggerActionPlugin().actionDescription(for: sensitive), "async")
        XCTAssertEqual(sensitive.cancelID, "cancel_async")
    }

    func testDisablingStartAndCompletionLogsPreservesActionDescription() {
        let plugin = LoggerActionPlugin(
            logsWillTrigger: false,
            logsDidTrigger: false,
            asyncOutput: false
        )

        plugin.receive(.init(phase: .willTrigger, action: FallbackAction(value: 1)))
        plugin.receive(.init(phase: .didTrigger, action: FallbackAction(value: 1)))

        XCTAssertEqual(plugin.actionDescription(for: FallbackAction(value: 1)), "FallbackAction")
    }
}

private struct SensitiveAction: ActionProtocol, LoggableAction {
    typealias SA = Never
    typealias AA = Never

    let email: String
    let password: String
    let cancelID = "sensitive"

    var logDescription: String {
        "login(\(PrivacyMask.email(email)), \(PrivacyMask.password(password)))"
    }
}

private struct FallbackAction: ActionProtocol, CustomStringConvertible {
    typealias SA = Never
    typealias AA = Never

    let value: Int
    let cancelID = "fallback"

    var description: String {
        "fallback(\(value))"
    }
}
