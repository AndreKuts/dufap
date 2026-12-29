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
final class ActionPluginRegistryTests: XCTestCase {
    override func setUp() {
        super.setUp()
        ActionPluginRegistry.removeAll()
    }

    override func tearDown() {
        ActionPluginRegistry.removeAll()
        super.tearDown()
    }

    func testConcurrentRegistrationsAreVisibleAfterReturning() {
        DispatchQueue.concurrentPerform(iterations: 100) { _ in
            ActionPluginRegistry.register(ActionTracer())
            _ = ActionPluginRegistry.all()
        }
        XCTAssertEqual(ActionPluginRegistry.all().count, 100)
    }

    func testRegisteringTheSameInstanceTwiceDoesNotDuplicateEvents() {
        let tracer = ActionTracer()
        ActionPluginRegistry.register(tracer)
        ActionPluginRegistry.register(tracer)

        AnyViewModel(MockViewModel(state: MockState(value: 0, text: ""))).trigger(action: .increment)

        XCTAssertEqual(tracer.traces.map(\.phase), [.willTrigger, .didTrigger])
    }

    func testConcurrentRegistrationDeduplicatesAnInstanceAndAValueType() async {
        let tracer = ActionTracer()
        await withTaskGroup(of: Void.self) { group in
            for _ in 0..<50 {
                group.addTask {
                    ActionPluginRegistry.register(tracer)
                    ActionPluginRegistry.register(LoggerActionPlugin())
                }
            }
        }

        let plugins = ActionPluginRegistry.all()
        XCTAssertEqual(plugins.count, 2)
        XCTAssertTrue(plugins.contains { ($0 as? ActionTracer) === tracer })
        XCTAssertTrue(plugins.contains { $0 is LoggerActionPlugin })
    }

    func testValuePluginsRegisterOncePerTypeUntilRemoved() {
        ActionPluginRegistry.register(LoggerActionPlugin())
        ActionPluginRegistry.register(LoggerActionPlugin(logsDidTrigger: false))
        XCTAssertEqual(ActionPluginRegistry.all().count, 1)

        ActionPluginRegistry.removeAll()
        ActionPluginRegistry.register(LoggerActionPlugin())
        XCTAssertEqual(ActionPluginRegistry.all().count, 1)
    }

    func testRegisteredPluginReceivesSyncActionBeforeTriggerReturns() {
        let plugin = RecordingActionPlugin()
        let viewModel = AnyViewModel(MockViewModel(state: MockState(value: 0, text: "")))

        ActionPluginRegistry.register(plugin)
        viewModel.trigger(action: .sync(777))

        XCTAssertEqual(plugin.values, [777])
    }

    func testFormattingIsSkippedWithoutPluginsAndSharedAcrossEvents() {
        let wrapper = AnyViewModel(FormattingViewModel())
        let probe = FormatProbe()

        wrapper.trigger(action: .edit(probe))
        XCTAssertEqual(probe.calls, 0)

        let tracer = ActionTracer()
        ActionPluginRegistry.register(tracer)
        ActionPluginRegistry.register(ActionTracer())
        wrapper.trigger(action: .edit(probe))
        XCTAssertEqual(probe.calls, 1)
        XCTAssertEqual(tracer.traces.map(\.actionDescription), ["masked", "masked"])
    }

    func testEventOnlyObserverCanRemoveItselfAndStillReceiveCompletion() {
        let observer = ClearingObserver()
        ActionPluginRegistry.register(observer)
        let wrapper = AnyViewModel(MockViewModel(state: MockState(value: 0, text: "")))

        wrapper.trigger(action: .increment)
        wrapper.trigger(action: .increment)

        XCTAssertEqual(observer.events, [.willTrigger, .didTrigger])
    }

    func testRemovingPluginAllowsRegistryAccessFromDeinit() {
        ActionPluginRegistry.register(RegistryReader())
        ActionPluginRegistry.removeAll()
        XCTAssertTrue(ActionPluginRegistry.all().isEmpty)
    }
}

private final class RegistryReader: ActionPlugin {
    func receive(_ event: ActionLifecycleEvent) {}

    deinit { XCTAssertTrue(ActionPluginRegistry.all().isEmpty) }
}

@MainActor
private final class ClearingObserver: ActionPlugin {
    var events: [ActionLifecyclePhase] = []

    func receive(_ event: ActionLifecycleEvent) {
        events.append(event.phase)
        if event.phase == .willTrigger { ActionPluginRegistry.removeAll() }
    }
}

private final class FormatProbe {
    var calls = 0
}

@Action
private enum FormattingAction: LoggableAction {
    case edit(FormatProbe)

    var logDescription: String {
        switch self {
        case .edit(let probe):
            probe.calls += 1
            return "masked"
        }
    }
}

@MainActor
@ViewModel(action: FormattingAction.self)
private final class FormattingViewModel {
    var state = MockState(value: 0, text: "")

    func trigger(action: FormattingAction.SA) { state.value += 1 }
}

@MainActor
private final class RecordingActionPlugin: ActionPlugin {
    private(set) var values: [Int] = []

    func receive(_ event: ActionLifecycleEvent) {
        guard event.phase == .didTrigger, let action = event.action as? MockAction,
            case .sync(let value) = action
        else { return }
        values.append(value)
    }
}
