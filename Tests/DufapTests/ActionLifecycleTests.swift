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
final class ActionLifecycleTests: XCTestCase {
    override func setUp() {
        super.setUp()
        ActionPluginRegistry.removeAll()
    }

    override func tearDown() {
        ActionPluginRegistry.removeAll()
        super.tearDown()
    }

    func testActionTracerRecordsSyncLifecycle() {
        let tracer = ActionTracer()
        let viewModel = AnyViewModel(MockViewModel(state: MockState(value: 0, text: "")))

        ActionPluginRegistry.register(tracer)

        viewModel.trigger(action: .sync(10))

        let traces = tracer.traces
        XCTAssertEqual(traces.map(\.phase), [.willTrigger, .didTrigger])
        XCTAssertEqual(traces.last?.actionDescription, "sync")
        XCTAssertNotNil(traces.last?.duration)
    }

    func testTracerKeepsOrderedBoundedSnapshotsAndUsesSuppliedMetadata() {
        let tracer = ActionTracer(limit: 3)
        for value in 0..<7 {
            tracer.receive(
                .init(
                    phase: .didTrigger, action: MockAction.sync(value),
                    timestamp: Date(timeIntervalSince1970: Double(value)),
                    actionDescription: "masked", duration: 0.5
                ))
        }

        let snapshot = tracer.traces
        XCTAssertEqual(snapshot.map(\.timestamp.timeIntervalSince1970), [4, 5, 6])
        XCTAssertTrue(snapshot.allSatisfy { $0.actionDescription == "masked" && $0.duration == 0.5 })

        tracer.removeAll()
        XCTAssertTrue(tracer.traces.isEmpty)

        tracer.receive(.init(phase: .didTrigger, action: MockAction.increment))
        XCTAssertEqual(tracer.traces.map(\.phase), [.didTrigger])
    }

    func testViewModelTesterSendsActionsAndExposesState() async {
        let tester = ViewModelTester(MockViewModel(state: MockState(value: 0, text: "")))

        let state = await tester.send(.sync(42))

        XCTAssertEqual(state.value, 42)
        XCTAssertTrue(tester.stateMatches { $0.value == 42 })
    }
}
