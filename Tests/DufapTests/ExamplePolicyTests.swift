import Combine
import Dufap
import XCTest

@testable import DufapExamples

@MainActor
final class ExamplePolicyTests: XCTestCase {
    override func tearDown() {
        ActionPluginRegistry.removeAll()
        super.tearDown()
    }

    func testLoginKeepsTypedTextOutOfDescriptionsAndTraces() {
        let tracer = ActionTracer()
        let logger = LoggerActionPlugin()
        ActionPluginRegistry.register(tracer)
        let wrapper = AnyViewModel(LoginExampleViewModel())
        let values = [" a@b@site.test ", "🧗🏻‍♀️\n名@例.test", String(repeating: "z", count: 4096)]

        for text in values {
            tracer.removeAll()
            let email = LoginExampleAction.emailChanged(text)
            let password = LoginExampleAction.passwordChanged(text)
            wrapper.trigger(action: email)
            wrapper.trigger(action: password)

            XCTAssertEqual(logger.actionDescription(for: email), "emailChanged")
            XCTAssertEqual(logger.actionDescription(for: password), "passwordChanged")
            XCTAssertEqual(
                tracer.traces.map(\.actionDescription),
                ["emailChanged", "emailChanged", "passwordChanged", "passwordChanged"])
        }
    }

    func testDefaultKeyFollowsTheLabelWhileExplicitKeysCanSeparateItems() {
        XCTAssertEqual(LabeledPreviewAction.show.cancelID, "cancel_preview")
        XCTAssertEqual(LabeledPreviewAction.show.cancelID, LabeledPreviewAction.retry.cancelID)
        XCTAssertEqual(DraftAction.save(1).actionName, DraftAction.save(2).actionName)
        XCTAssertNotEqual(DraftAction.save(1).cancelID, DraftAction.save(2).cancelID)
        XCTAssertEqual(DraftAction.preview(1).cancelID, DraftAction.retryPreview(2).cancelID)
    }

    func testTwoDraftsCanSaveBeforeEitherHandlerStarts() async {
        let model = DraftModel()
        let wrapper = AnyViewModel(model)
        let saved = expectation(description: "Both drafts are saved.")
        let observation = model.statePublisher.first { $0.saved.count == 2 }.sink { _ in saved.fulfill() }
        defer { observation.cancel() }

        wrapper.trigger(action: .save(1))
        wrapper.trigger(action: .save(2))
        let result = await XCTWaiter.fulfillment(of: [saved], timeout: 2)

        XCTAssertEqual(result, .completed)
        XCTAssertEqual(wrapper.saved, [1, 2])
    }

    func testDifferentPreviewCommandsShareOneSlotBeforeTheHandlerStarts() async {
        let tracer = ActionTracer()
        ActionPluginRegistry.register(tracer)
        let wrapper = AnyViewModel(DraftModel())

        wrapper.trigger(action: .preview(1))
        await wrapper.send(.retryPreview(2))

        XCTAssertEqual(wrapper.preview, 2)
        XCTAssertEqual(tracer.traces.map(\.phase), [.willTrigger, .willTrigger, .didCancel, .didTrigger])
    }
}
