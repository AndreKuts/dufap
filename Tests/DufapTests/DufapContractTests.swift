import Combine
import Dufap
import XCTest

@MainActor
final class DufapContractTests: XCTestCase {
    override func setUp() {
        super.setUp()
        ActionPluginRegistry.removeAll()
    }

    override func tearDown() {
        ActionPluginRegistry.removeAll()
        super.tearDown()
    }

    func testPluginSeesOriginalActionAtBothPhases() async {
        let recorder = RefreshRecorder()
        ActionPluginRegistry.register(recorder)
        let model = MockViewModel(state: MockState(value: 0, text: ""))
        let wrapper = AnyViewModel(model)

        await wrapper.send(.refresh("probe"))

        XCTAssertEqual(recorder.values, ["probe", "probe"])
        XCTAssertEqual(recorder.phases, [.willTrigger, .didTrigger])
    }

    func testCallerCancellationLeavesSuspendedRunRegisteredUntilRemoval() async {
        let gate = Gate()
        let model = MockViewModel(state: MockState(value: 0, text: ""))
        let wrapper = AnyViewModel(model)
        let recorder = RefreshRecorder()
        ActionPluginRegistry.register(recorder)
        model.onStart = { _ in await gate.pause() }
        let action = MockAction.refresh("pending")
        let sender = Task { await wrapper.send(action) }
        await gate.waitForStart()

        sender.cancel()
        // This probe removes the entry. The suspended handler still owes its terminal event.
        XCTAssertNotNil(model.bag.cancel(id: action.cancelID))
        XCTAssertNil(model.bag.cancel(id: action.cancelID))
        XCTAssertEqual(recorder.phases, [.willTrigger])
        gate.resume()
        await sender.value

        XCTAssertEqual(wrapper.text, "")
        XCTAssertEqual(recorder.phases, [.willTrigger, .didCancel])
    }

    func testCallerCancelledDuringReplacementSkipsRegisteredSuccessor() async {
        let model = MockViewModel(state: MockState(value: 0, text: ""))
        let wrapper = AnyViewModel(model)
        let recorder = RefreshRecorder()
        recorder.onEvent = { value, phase in
            // Replacement has registered the second task before notifying the first run's plugins.
            if value == "first" && phase == .didCancel {
                withUnsafeCurrentTask { $0?.cancel() }
            }
        }
        ActionPluginRegistry.register(recorder)

        let sender = Task {
            wrapper.trigger(action: .refresh("first"))
            await wrapper.send(.refresh("second"))
        }
        await sender.value

        XCTAssertTrue(sender.isCancelled)
        XCTAssertTrue(model.started.isEmpty)
        XCTAssertEqual(recorder.values, ["first", "second", "first", "second"])
        XCTAssertEqual(recorder.phases, [.willTrigger, .willTrigger, .didCancel, .didCancel])
        XCTAssertNil(model.bag.cancel(id: MockAction.refresh("").cancelID))
    }

    func testThreeOverlappingRunsFinishOnceWhenOldCallersCancelAndReturnLate() async {
        let first = Gate()
        let second = Gate()
        let third = Gate()
        let model = MockViewModel(state: MockState(value: 0, text: ""))
        let wrapper = AnyViewModel(model)
        let recorder = RefreshRecorder()
        ActionPluginRegistry.register(recorder)
        model.onStart = { value in
            switch value {
            case "A": await first.pause()
            case "B": await second.pause()
            case "C": await third.pause()
            default: XCTFail("Unexpected request.")
            }
        }

        let a = Task { await wrapper.send(.refresh("A")) }
        await first.waitForStart()
        let b = Task { await wrapper.send(.refresh("B")) }
        await second.waitForStart()
        let c = Task { await wrapper.send(.refresh("C")) }
        await third.waitForStart()

        a.cancel()
        second.resume()
        await b.value
        XCTAssertEqual(wrapper.text, "")
        third.resume()
        await c.value
        XCTAssertEqual(wrapper.text, "C")
        c.cancel()
        first.resume()
        await a.value

        XCTAssertEqual(model.started, ["A", "B", "C"])
        XCTAssertEqual(wrapper.text, "C")
        XCTAssertEqual(recorder.values, ["A", "B", "A", "C", "B", "C"])
        XCTAssertEqual(
            recorder.phases, [.willTrigger, .willTrigger, .didCancel, .willTrigger, .didCancel, .didTrigger])
        XCTAssertNil(model.bag.cancel(id: MockAction.refresh("").cancelID))
    }

    // Characterize 4.x nesting separately from the recommended deferred dispatch.
    func testInlineWillTriggerRegistersNestedRequestBeforeOuterRequest() async {
        let model = MockViewModel(state: MockState(value: 0, text: ""))
        let wrapper = AnyViewModel(model)
        let recorder = RefreshRecorder()
        recorder.onEvent = { value, phase in
            if value == "outer" && phase == .willTrigger {
                wrapper.trigger(action: .refresh("inner"))
            }
        }
        ActionPluginRegistry.register(recorder)

        await wrapper.send(.refresh("outer"))

        XCTAssertEqual(recorder.values, ["outer", "inner", "inner", "outer"])
        XCTAssertEqual(recorder.phases, [.willTrigger, .willTrigger, .didCancel, .didTrigger])
        XCTAssertEqual(model.started, ["outer"])
        XCTAssertEqual(wrapper.text, "outer")
    }

    func testInlineDidCancelCanReplaceTheSuccessor() async {
        let completion = expectation(description: "The nested request finishes.")
        let model = MockViewModel(state: MockState(value: 0, text: ""))
        let wrapper = AnyViewModel(model)
        let recorder = RefreshRecorder()
        recorder.onEvent = { value, phase in
            if value == "first" && phase == .didCancel {
                wrapper.trigger(action: .refresh("nested"))
            }
            if value == "nested" && phase == .didTrigger { completion.fulfill() }
        }
        ActionPluginRegistry.register(recorder)

        wrapper.trigger(action: .refresh("first"))
        wrapper.trigger(action: .refresh("second"))
        let result = await XCTWaiter.fulfillment(of: [completion], timeout: 2)

        XCTAssertEqual(result, .completed)
        XCTAssertEqual(recorder.values, ["first", "second", "first", "nested", "second", "nested"])
        XCTAssertEqual(
            recorder.phases, [.willTrigger, .willTrigger, .didCancel, .willTrigger, .didCancel, .didTrigger])
        XCTAssertEqual(model.started, ["nested"])
        XCTAssertEqual(wrapper.text, "nested")
    }

    func testFollowUpSentAfterDispatchReplacesTheOuterRequest() async throws {
        let model = MockViewModel(state: MockState(value: 0, text: ""))
        let wrapper = AnyViewModel(model)
        let recorder = RefreshRecorder()
        var followUp: MockAction?
        recorder.onEvent = { value, phase in
            if value == "outer" && phase == .willTrigger { followUp = .refresh("next") }
        }
        ActionPluginRegistry.register(recorder)

        wrapper.trigger(action: .refresh("outer"))
        let action = try XCTUnwrap(followUp)
        await wrapper.send(action)

        XCTAssertEqual(recorder.values, ["outer", "next", "outer", "next"])
        XCTAssertEqual(recorder.phases, [.willTrigger, .willTrigger, .didCancel, .didTrigger])
        XCTAssertEqual(model.started, ["next"])
        XCTAssertEqual(wrapper.text, "next")
    }

    func testRegistryChangesDuringDispatchApplyInOrderToTheNextRun() async {
        let first = RefreshRecorder()
        let second = RefreshRecorder()
        let added = RefreshRecorder()
        var order: [String] = []
        first.onEvent = { [weak first] value, phase in
            order.append("first")
            guard value == "initial", phase == .willTrigger, let first else { return }
            ActionPluginRegistry.removeAll()
            ActionPluginRegistry.register(second)
            ActionPluginRegistry.register(added)
            ActionPluginRegistry.register(first)
        }
        second.onEvent = { _, _ in order.append("second") }
        added.onEvent = { _, _ in order.append("added") }
        ActionPluginRegistry.register(first)
        ActionPluginRegistry.register(second)
        let wrapper = AnyViewModel(MockViewModel(state: MockState(value: 0, text: "")))

        await wrapper.send(.refresh("initial"))
        XCTAssertEqual(order, ["first", "second", "first", "second"])
        XCTAssertTrue(added.values.isEmpty)
        order.removeAll()
        await wrapper.send(.refresh("next"))

        XCTAssertEqual(order, ["second", "added", "first", "second", "added", "first"])
        XCTAssertEqual(added.values, ["next", "next"])
        XCTAssertEqual(added.phases, [.willTrigger, .didTrigger])
    }

    #if !DEBUG
        // Debug builds deliberately assert on unroutable input.
        func testUnroutableActionReportsRoutingFailure() async {
            let tracer = ActionTracer()
            ActionPluginRegistry.register(tracer)
            let wrapper = AnyViewModel(UnroutableModel())

            await wrapper.send(UnroutableAction())

            XCTAssertEqual(tracer.traces.map(\.phase), [.willTrigger, .didFail])
            XCTAssertNotNil(tracer.traces.last?.errorDescription)
        }
    #endif
}

@MainActor
private final class RefreshRecorder: ActionPlugin {
    private(set) var values: [String] = []
    private(set) var phases: [ActionLifecyclePhase] = []
    var onEvent: ((String, ActionLifecyclePhase) -> Void)?

    func receive(_ event: ActionLifecycleEvent) {
        guard let action = event.action as? MockAction, case .refresh(let value) = action else {
            return XCTFail("Expected the original refresh action.")
        }
        XCTAssertNotNil(MockAction.AA(from: event.action))
        values.append(value)
        phases.append(event.phase)
        onEvent?(value, event.phase)
    }
}

#if !DEBUG
    private struct UnroutableAction: ActionProtocol {
        typealias SA = Never
        typealias AA = Never
    }

    @MainActor
    @ViewModel(action: UnroutableAction.self)
    private final class UnroutableModel {
        var state = MockState(value: 0, text: "")
    }
#endif
