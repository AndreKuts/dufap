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

@MainActor
final class AnyViewModelTests: XCTestCase {
    private let state = MockState(value: 10, text: "Ten")

    func testIdentifiableUsesCurrentStateIDOnMainActor() {
        @MainActor
        func identity<Model: Identifiable>(_ model: Model) -> Model.ID {
            model.id
        }

        let model = MockViewModel(state: state)
        let wrapper = AnyViewModel(model)
        XCTAssertEqual(identity(wrapper), state.id)

        let newID = UUID()
        model.state.id = newID
        XCTAssertEqual(identity(wrapper), newID)
    }

    func testObservableObjectConformanceIsNotActorIsolated() {
        nonisolated func observe<Model: ObservableObject>(
            _ model: Model, onChange: @escaping () -> Void
        ) -> AnyCancellable {
            model.objectWillChange.sink { _ in onChange() }
        }

        let wrapper = AnyViewModel(MockViewModel(state: state))
        var notifications = 0
        let subscription = observe(wrapper) { notifications += 1 }
        defer { subscription.cancel() }
        wrapper.trigger(action: .increment)
        XCTAssertEqual(notifications, 1)
        XCTAssertEqual(wrapper.value, state.value + 1)
    }

    func testEachWrapperForwardsChangesIndependentlyOfBagLifetime() {
        let model = MockViewModel(state: state)
        let first = AnyViewModel(model)
        var second: AnyViewModel<MockState, MockAction>? = AnyViewModel(model)
        let released = { [weak second] in second == nil }
        var firstChanges = 0
        var secondChanges = 0
        let subscriptions = [
            first.objectWillChange.sink { firstChanges += 1 },
            second!.objectWillChange.sink { secondChanges += 1 },
        ]
        defer { subscriptions.forEach { $0.cancel() } }

        first.trigger(action: .increment)
        XCTAssertEqual(firstChanges, 1)
        XCTAssertEqual(secondChanges, 1)

        second = nil
        XCTAssertTrue(released())

        first.trigger(action: .increment)
        XCTAssertEqual(firstChanges, 2)
        XCTAssertEqual(secondChanges, 1)

        model.bag.cancelAll()
        first.trigger(action: .increment)
        XCTAssertEqual(firstChanges, 3)
        XCTAssertEqual(secondChanges, 1)
    }

    func testBindingAvoidsDuplicateActionsAndUpdatesInline() {
        let model = MockViewModel(state: state)
        let wrapper = AnyViewModel(model)
        let binding = wrapper.binding(\.value, onChange: MockAction.sync)

        binding.wrappedValue = 42
        binding.wrappedValue = 42

        XCTAssertEqual(binding.wrappedValue, 42)
        XCTAssertEqual(model.syncMutationCount, 1)
    }

    func testSnapshotReplacementAndResubscriptionForwardOneChangePerObserver() {
        let model = MockViewModel(state: state)
        let first = AnyViewModel(model)
        let second = AnyViewModel(model)
        var publications: [MockState] = []
        var directChanges = 0
        var firstChanges = 0
        var secondChanges = 0
        let publisher = model.statePublisher.sink { publications.append($0) }
        let direct = model.objectWillChange.sink { directChanges += 1 }
        let primary = first.objectWillChange.sink { firstChanges += 1 }
        var secondary = second.objectWillChange.sink { secondChanges += 1 }
        defer {
            publisher.cancel()
            direct.cancel()
            primary.cancel()
            secondary.cancel()
        }

        let snapshot = MockState(value: 20, text: "Twenty")
        model.state = snapshot
        XCTAssertEqual([directChanges, firstChanges, secondChanges], [1, 1, 1])
        XCTAssertEqual(publications, [state, snapshot])
        XCTAssertEqual(first.state, snapshot)
        XCTAssertEqual(second.state, snapshot)

        secondary.cancel()
        first.trigger(action: .increment)
        XCTAssertEqual([directChanges, firstChanges, secondChanges], [2, 2, 1])
        XCTAssertEqual(second.value, 21)
        secondary = second.objectWillChange.sink { secondChanges += 1 }
        second.trigger(action: .increment)

        XCTAssertEqual([directChanges, firstChanges, secondChanges], [3, 3, 2])
        XCTAssertEqual(publications.map(\.value), [10, 20, 21, 22])
        XCTAssertEqual(first.state, model.state)
        XCTAssertEqual(second.state, model.state)
    }

    func testConcurrentCallersProduceOneMainThreadChangePerIncrement() async {
        let wrapper = AnyViewModel(MockViewModel(state: state))
        var changes = 0
        let subscription = wrapper.objectWillChange.sink {
            XCTAssertTrue(Thread.isMainThread)
            changes += 1
        }
        defer { subscription.cancel() }

        await withTaskGroup(of: Void.self) { group in
            for _ in 0..<200 {
                group.addTask { await wrapper.trigger(action: .increment) }
            }
        }
        XCTAssertEqual(wrapper.value, state.value + 200)
        XCTAssertEqual(changes, 200)
    }

    func testDynamicMembersExposeCurrentState() {
        let wrapper = AnyViewModel(MockViewModel(state: state))

        XCTAssertEqual(wrapper.value, state.value)
        XCTAssertEqual(wrapper.text, state.text)
        XCTAssertEqual(wrapper.id, state.id)
    }

    func testSyncActionOnMainUpdatesStateImmediately() {
        let viewModel = AnyViewModel(MockViewModel(state: state))
        var values: [Int] = []

        for value in 1...100 {
            viewModel.trigger(action: .sync(value))
            values.append(viewModel.value)
        }
        XCTAssertEqual(values, Array(1...100))
    }

    func testWrapperReadsDirectChangesToModelState() {
        let model = MockViewModel(state: state)
        let wrapper = AnyViewModel(model)

        model.state.value = 77

        XCTAssertEqual(wrapper.value, 77)
    }

    func testAsyncActionFromBackgroundPublishesOnMain() async {
        let tester = ViewModelTester(MockViewModel(state: state))
        var changes = 0
        let subscription = tester.erasedViewModel.objectWillChange.sink {
            XCTAssertTrue(Thread.isMainThread)
            changes += 1
        }
        defer { subscription.cancel() }

        await Task.detached {
            _ = await tester.send(.async("updated"))
        }.value
        XCTAssertEqual(tester.state.text, "updated")
        XCTAssertEqual(changes, 1)
    }
}
