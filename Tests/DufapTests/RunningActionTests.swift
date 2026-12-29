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
import Dufap
import XCTest

@testable import DufapExamples

@MainActor
final class RunningActionTests: XCTestCase {
    override func tearDown() {
        ActionPluginRegistry.removeAll()
        super.tearDown()
    }

    func testLoginCanRetryAfterExplicitCancellation() async {
        let model = LoginExampleViewModel()
        let wrapper = AnyViewModel(model)
        wrapper.trigger(action: .emailChanged("demo@example.test"))
        wrapper.trigger(action: .passwordChanged("test-only"))
        let started = expectation(description: "Sign-in starts.")
        let observation = model.statePublisher.first(where: \.isLoading).sink { _ in started.fulfill() }
        defer { observation.cancel() }

        let request = Task { await wrapper.send(.submitTapped) }
        let result = await XCTWaiter.fulfillment(of: [started], timeout: 2)
        XCTAssertEqual(result, .completed)
        request.cancel()
        await request.value

        XCTAssertFalse(wrapper.isLoading)
        XCTAssertEqual(wrapper.message, "")

        await wrapper.send(.submitTapped)
        XCTAssertEqual(wrapper.message, "Demo sign-in complete")
    }

    func testCompletedRequestCanRunAgainWithoutCancellation() async {
        let tracer = ActionTracer()
        ActionPluginRegistry.register(tracer)
        let model = MockViewModel(state: MockState(value: 0, text: ""))
        let tester = ViewModelTester(model)

        let first = await tester.send(.refresh("first"))
        XCTAssertEqual(first.text, "first")
        XCTAssertNil(model.bag.cancel(id: MockAction.refresh("").cancelID))

        let second = await tester.send(.refresh("second"))
        XCTAssertEqual(second.text, "second")
        XCTAssertEqual(tracer.traces.map(\.phase), [.willTrigger, .didTrigger, .willTrigger, .didTrigger])
    }

    func testReplacementBeforeFirstRunSkipsCancelledHandler() async {
        let tracer = ActionTracer()
        ActionPluginRegistry.register(tracer)
        let tester = ViewModelTester(MockViewModel(state: MockState(value: 0, text: "")))

        tester.erasedViewModel.trigger(action: .refresh("old"))
        let state = await tester.send(.refresh("new"))

        XCTAssertEqual(state.text, "new")
        XCTAssertEqual(tester.viewModel.started, ["new"])
        let terminal = tracer.traces.filter { $0.phase != .willTrigger }
        XCTAssertEqual(terminal.map(\.phase), [.didCancel, .didTrigger])
        XCTAssertEqual(terminal.map(\.actionDescription), ["refresh", "refresh"])
        XCTAssertTrue(terminal.allSatisfy { $0.duration != nil })
    }

    func testDifferentIDsRunIndependently() async {
        let tester = ViewModelTester(MockViewModel(state: MockState(value: 0, text: "")))
        let gate = Gate()
        tester.viewModel.onStart = { if $0 == "first" { await gate.pause() } }
        let running = Task { await tester.send(.refresh("first")) }
        await gate.waitForStart()
        let result = await tester.send(.async("second"))
        XCTAssertEqual(result.text, "second")
        gate.resume()
        let first = await running.value
        XCTAssertEqual(first.text, "first")
    }

    func testStaleCompletionCannotRemoveSuccessor() async {
        let tester = ViewModelTester(MockViewModel(state: MockState(value: 0, text: "")))
        let first = Gate()
        let second = Gate()
        let tracer = ActionTracer()
        ActionPluginRegistry.register(tracer)
        tester.viewModel.onStart = { value in
            await (value == "first" ? first : second).pause()
        }

        let old = Task { await tester.send(.async("first")) }
        await first.waitForStart()
        let new = Task { await tester.send(.async("second")) }
        await second.waitForStart()

        // Cancelling the first caller must not cancel the replacement under the same key.
        old.cancel()
        first.resume()
        _ = await old.value
        XCTAssertEqual(tester.state.text, "")

        second.resume()
        _ = await new.value
        XCTAssertEqual(tester.state.text, "second")
        XCTAssertEqual(tracer.traces.map(\.phase), [.willTrigger, .willTrigger, .didCancel, .didTrigger])
    }

    func testExplicitCancellationCompletesOnce() async {
        let tester = ViewModelTester(MockViewModel(state: MockState(value: 0, text: "")))
        let gate = Gate()
        let tracer = ActionTracer()
        ActionPluginRegistry.register(tracer)
        tester.viewModel.onStart = { _ in await gate.pause() }
        let action = MockAction.async("cancel")
        let running = Task { await tester.send(action) }
        await gate.waitForStart()
        tester.viewModel.bag.cancel(id: action.cancelID)
        gate.resume()
        _ = await running.value
        XCTAssertEqual(tester.state.text, "")
        XCTAssertEqual(tracer.traces.map(\.phase), [.willTrigger, .didCancel])
    }

    func testRebuildingWrapperPreservesInFlightModelWork() async {
        let model = MockViewModel(state: MockState(value: 0, text: ""))
        let gate = Gate()
        let finished = expectation(description: "The view model publishes the result.")
        model.onStart = { _ in await gate.pause() }

        var wrapper: AnyViewModel<MockState, MockAction>? = AnyViewModel(model)
        let released = { [weak wrapper] in wrapper == nil }
        wrapper?.trigger(action: .async("complete"))
        await gate.waitForStart()
        wrapper = AnyViewModel(model)
        XCTAssertTrue(released())

        let observation = model.statePublisher.dropFirst().sink { _ in finished.fulfill() }
        defer { observation.cancel() }
        gate.resume()
        let result = await XCTWaiter.fulfillment(of: [finished], timeout: 2)
        XCTAssertEqual(result, .completed)
        XCTAssertEqual(wrapper?.text, "complete")
    }

    func testSendCancellationReachesHandlerAndDoesNotPublish() async {
        let model = MockViewModel(state: MockState(value: 0, text: ""))
        let wrapper = AnyViewModel(model)
        let gate = Gate()
        model.onStart = { _ in await gate.pause() }
        let running = Task { await wrapper.send(.async("cancelled")) }
        await gate.waitForStart()
        running.cancel()
        gate.resume()
        await running.value

        XCTAssertEqual(wrapper.text, "")
        XCTAssertNil(model.bag.cancel(id: MockAction.async("").cancelID))

        await wrapper.send(.increment)
        XCTAssertEqual(wrapper.value, 1)
    }

    func testAlreadyCancelledSenderSkipsDispatch() async {
        let tracer = ActionTracer()
        ActionPluginRegistry.register(tracer)
        let model = MockViewModel(state: MockState(value: 0, text: ""))
        let wrapper = AnyViewModel(model)
        let sender = Task {
            await wrapper.send(.increment)
            await wrapper.send(.async("skipped"))
        }
        sender.cancel()
        await sender.value
        XCTAssertEqual(model.syncMutationCount, 0)
        XCTAssertEqual(model.started, [])
        XCTAssertTrue(tracer.traces.isEmpty)
    }

    func testScheduledActionDoesNotRetainModelBeforeStart() {
        var model: MockViewModel? = MockViewModel(state: MockState(value: 0, text: ""))
        let released = { [weak model] in model == nil }
        AnyViewModel(model!).trigger(action: .async("unused"))
        model = nil
        XCTAssertTrue(released())
    }

    func testWrappersShareCancellationForTheSameModel() async {
        let model = MockViewModel(state: MockState(value: 0, text: ""))
        let first = AnyViewModel(model)
        let second = AnyViewModel(model)
        let gate = Gate()
        model.onStart = { value in
            if value == "old" { await gate.pause() }
        }

        let old = Task { await first.send(.async("old")) }
        await gate.waitForStart()
        await second.send(.async("new"))
        gate.resume()
        await old.value

        XCTAssertEqual(first.text, "new")
        XCTAssertEqual(second.text, "new")
        XCTAssertNil(model.bag.cancel(id: MockAction.async("").cancelID))
    }

    func testMissingModelReportsCancellationEvenWhenBagSurvives() async {
        let completion = expectation(description: "The skipped action reports its terminal phase.")
        let tracer = ActionTracer()
        ActionPluginRegistry.register(tracer)
        ActionPluginRegistry.register(CompletionObserver(completion: completion))
        var model: MockViewModel? = MockViewModel(state: MockState(value: 0, text: ""))
        let bag = model!.bag

        AnyViewModel(model!).trigger(action: .async("skipped"))
        model = nil

        let result = await XCTWaiter.fulfillment(of: [completion], timeout: 2)
        XCTAssertEqual(result, .completed)
        XCTAssertEqual(tracer.traces.map(\.phase), [.willTrigger, .didCancel])
        XCTAssertNil(bag.cancel(id: MockAction.async("").cancelID))
    }

    func testReleasingWrapperBeforeStartPreservesWorkOnLiveModel() async {
        let completion = expectation(description: "The retained model finishes.")
        ActionPluginRegistry.register(CompletionObserver(completion: completion))
        var model: MockViewModel? = MockViewModel(state: MockState(value: 0, text: ""))
        let modelReleased = { [weak model] in model == nil }
        var wrapper = model.map { AnyViewModel($0) }
        let wrapperReleased = { [weak wrapper] in wrapper == nil }

        wrapper?.trigger(action: .refresh("complete"))
        wrapper = nil
        XCTAssertTrue(wrapperReleased())
        let result = await XCTWaiter.fulfillment(of: [completion], timeout: 2)

        XCTAssertEqual(result, .completed)
        XCTAssertEqual(model?.state.text, "complete")
        model = nil
        XCTAssertTrue(modelReleased())
    }

    func testRunningHandlerReleasesModelWhenOnlyBagSurvives() async {
        let gate = Gate()
        let completion = expectation(description: "The running handler returns.")
        let tracer = ActionTracer()
        ActionPluginRegistry.register(tracer)
        ActionPluginRegistry.register(CompletionObserver(completion: completion))
        var model: MockViewModel? = MockViewModel(state: MockState(value: 0, text: ""))
        model?.onStart = { _ in await gate.pause() }
        let bag = model?.bag
        let modelReleased = { [weak model] in model == nil }
        var wrapper = model.map { AnyViewModel($0) }
        let wrapperReleased = { [weak wrapper] in wrapper == nil }

        wrapper?.trigger(action: .refresh("complete"))
        await gate.waitForStart()
        wrapper = nil
        model = nil
        XCTAssertTrue(wrapperReleased())
        XCTAssertFalse(modelReleased())
        gate.resume()
        let result = await XCTWaiter.fulfillment(of: [completion], timeout: 2)

        XCTAssertEqual(result, .completed)
        XCTAssertEqual(tracer.traces.map(\.phase), [.willTrigger, .didTrigger])
        XCTAssertNil(bag?.cancel(id: MockAction.refresh("").cancelID))
        XCTAssertTrue(modelReleased())
    }

    func testReplacementUsesOriginalPluginSnapshot() async {
        let first = ActionTracer()
        let second = ActionTracer()
        let tester = ViewModelTester(MockViewModel(state: MockState(value: 0, text: "")))
        ActionPluginRegistry.register(first)

        tester.erasedViewModel.trigger(action: .refresh("old"))
        ActionPluginRegistry.removeAll()
        ActionPluginRegistry.register(second)
        await tester.send(.refresh("new"))

        XCTAssertEqual(first.traces.map(\.phase), [.willTrigger, .didCancel])
        XCTAssertEqual(second.traces.map(\.phase), [.willTrigger, .didTrigger])
    }

    func testOverlappingModelsHaveIndependentDurations() async {
        let tracer = ActionTracer()
        ActionPluginRegistry.register(tracer)
        let first = ViewModelTester(MockViewModel(state: MockState(value: 0, text: "")))
        let second = ViewModelTester(MockViewModel(state: MockState(value: 0, text: "")))
        let gate = Gate()
        first.viewModel.onStart = { _ in await gate.pause() }
        let running = Task { await first.send(.async("a")) }
        await gate.waitForStart()
        await second.send(.async("b"))
        gate.resume()
        _ = await running.value

        XCTAssertEqual(tracer.traces.filter { $0.phase == .didTrigger && $0.duration != nil }.count, 2)
    }
}

@MainActor
final class Gate {
    private var continuation: CheckedContinuation<Void, Never>?
    private var resumed = false
    private let started = XCTestExpectation(description: "The handler reaches the gate.")

    func pause() async {
        // A failed start expectation must not leave a late handler suspended forever.
        guard !resumed else { return }
        guard continuation == nil else { return XCTFail("A gate can suspend only one handler.") }
        await withCheckedContinuation {
            continuation = $0
            started.fulfill()
        }
    }

    func waitForStart() async {
        let result = await XCTWaiter.fulfillment(of: [started], timeout: 2)
        XCTAssertEqual(result, .completed)
    }

    func resume() {
        resumed = true
        continuation?.resume()
        continuation = nil
    }
}

private struct CompletionObserver: ActionPlugin {
    let completion: XCTestExpectation

    func receive(_ event: ActionLifecycleEvent) {
        if event.phase != .willTrigger { completion.fulfill() }
    }
}
