import Combine
import Dufap
import XCTest

@MainActor
final class ViewModelTesterTests: XCTestCase {
    override func tearDown() {
        ActionPluginRegistry.removeAll()
        super.tearDown()
    }

    func testHandledServiceFailureCompletesDispatchWithoutRoutingFailure() async {
        let tracer = ActionTracer()
        ActionPluginRegistry.register(tracer)
        let model = LoadModel()
        model.load = { throw LoadFailure() }
        let tester = ViewModelTester(model)

        let snapshot = await tester.send(.load)

        XCTAssertEqual(snapshot.text, "failed")
        XCTAssertEqual(tracer.traces.map(\.phase), [.willTrigger, .didTrigger])
        XCTAssertNil(tracer.traces.last?.errorDescription)
    }

    func testSendReturnsTheSnapshotFromAnAwaitedHandler() async {
        let gate = Gate()
        let model = LoadModel()
        model.load = {
            await gate.pause()
            return "ready"
        }
        let tester = ViewModelTester(model)
        var publications: [String] = []
        let observation = model.statePublisher.sink { publications.append($0.text) }
        defer { observation.cancel() }

        let sender = Task { await tester.send(.load) }
        await gate.waitForStart()
        XCTAssertEqual(publications, ["initial"])
        gate.resume()
        let snapshot = await sender.value

        XCTAssertEqual(snapshot.text, "ready")
        XCTAssertEqual(publications, ["initial", "ready"])
    }

    func testSeparateTaskPublishesAfterSendReturns() async {
        let gate = Gate()
        let model = LoadModel()
        model.load = {
            await gate.pause()
            return "ready"
        }
        let tester = ViewModelTester(model)
        let published = expectation(description: "The separate task publishes the ready state.")
        let observation = model.statePublisher.first { $0.text == "ready" }.sink { _ in published.fulfill() }
        defer { observation.cancel() }

        let returned = expectation(description: "The handler returns before its separate task finishes.")
        let sender = Task {
            let snapshot = await tester.send(.startSeparateTask)
            returned.fulfill()
            return snapshot
        }
        await gate.waitForStart()
        let earlyReturn = await XCTWaiter.fulfillment(of: [returned], timeout: 2)
        gate.resume()
        let snapshot = await sender.value
        let result = await XCTWaiter.fulfillment(of: [published], timeout: 2)

        XCTAssertEqual(earlyReturn, .completed)
        XCTAssertEqual(snapshot.text, "initial")
        XCTAssertEqual(result, .completed, "The separate task never published the expected state.")
        XCTAssertEqual(tester.state.text, "ready")
    }
}

private struct LoadFailure: Error {}

@Action
private enum LoadAction {
    case load
    case startSeparateTask

    var triggerMode: TriggerMode { .async }
}

@MainActor
@ViewModel(action: LoadAction.self)
private final class LoadModel {
    var state = MockState(value: 0, text: "initial")
    var load: @MainActor () async throws -> String = { "ready" }

    func triggerAsync(action: LoadAction.AA) async {
        switch action {
        case .load:
            await update()
        case .startSeparateTask:
            Task { await update() }
        }
    }

    private func update() async {
        do {
            state.text = try await load()
        } catch {
            state.text = "failed"
        }
    }
}
