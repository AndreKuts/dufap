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

final class CancellationTests: XCTestCase {
    func testCancellationCanReenterTheBagWithoutRemovingNewEntries() {
        let bag = CancellableBag()
        let replacement = CancellationProbe()
        let callback = CancellationCallback { [weak bag] in
            bag?.add(id: "load", replacement)
        }
        bag.add(id: "load", callback)

        bag.cancelAll()

        XCTAssertEqual(replacement.count, 0)
        bag.cancelAll()
        XCTAssertEqual(replacement.count, 1)
    }

    func testConcurrentReplacementsCancelEachEntryExactlyOnce() {
        let bag = CancellableBag()
        let probe = CancellationProbe()

        DispatchQueue.concurrentPerform(iterations: 200) { _ in
            bag.add(id: "load", probe)
        }

        XCTAssertEqual(probe.count, 199)
        bag.cancelAll()
        XCTAssertEqual(probe.count, 200)
    }

    @MainActor
    func testBackgroundCancellationCleansUpSubscriptionOnMainActor() async {
        let bag = CancellableBag()
        let finished = expectation(description: "The subscription is cancelled on the main actor.")
        finished.assertForOverFulfill = true
        AnyCancellable {
            MainActor.assertIsolated()
            finished.fulfill()
        }.store(in: bag, as: "subscription")

        await Task.detached {
            bag.cancelAll()
            bag.cancelAll()
        }.value

        let result = await XCTWaiter.fulfillment(of: [finished], timeout: 2)
        XCTAssertEqual(result, .completed)
    }

    @MainActor
    func testRepeatedBackgroundCancellationPreservesEntryAddedByCleanup() async {
        let bag = CancellableBag()
        let finished = expectation(description: "Cleanup stores a replacement under the original key.")
        finished.assertForOverFulfill = true
        let replacement = CancellationProbe()
        AnyCancellable { [weak bag] in
            MainActor.assertIsolated()
            bag?.add(id: "subscription", replacement)
            finished.fulfill()
        }.store(in: bag, as: "subscription")

        await Task.detached {
            let removed = bag.cancel(id: "subscription")
            removed?.dufapCancel()
        }.value

        let result = await XCTWaiter.fulfillment(of: [finished], timeout: 2)
        XCTAssertEqual(result, .completed)
        XCTAssertEqual(replacement.count, 0)
        bag.cancelAll()
        XCTAssertEqual(replacement.count, 1)
    }

    @MainActor
    func testSubscriptionReplacementAndBagReleaseCancelRetainedTokensOnce() {
        let previous = CancellationProbe()
        let current = CancellationProbe()
        let first = AnyCancellable {
            MainActor.assertIsolated()
            previous.dufapCancel()
        }
        let second = AnyCancellable {
            MainActor.assertIsolated()
            current.dufapCancel()
        }

        withExtendedLifetime((first, second)) {
            do {
                let bag = CancellableBag()
                first.store(in: bag, as: "subscription")
                second.store(in: bag, as: "subscription")
                XCTAssertEqual(previous.count, 1)
                withExtendedLifetime(bag) { XCTAssertEqual(current.count, 0) }
            }
            XCTAssertEqual(previous.count, 1)
            XCTAssertEqual(current.count, 1)
        }
    }

    @MainActor
    func testObservationReplacementAndBagReleaseInvalidateRetainedKVOTokens() {
        let source = ObservableCounter()
        let previous = CancellationProbe()
        let current = CancellationProbe()
        let first = source.observe(\.value) { _, _ in previous.dufapCancel() }

        source.value = 1
        let second = source.observe(\.value) { _, _ in current.dufapCancel() }
        withExtendedLifetime((first, second)) {
            do {
                let bag = CancellableBag()
                first.store(in: bag, as: "counter")
                second.store(in: bag, as: "counter")
                withExtendedLifetime(bag) { source.value = 2 }
            }
            source.value = 3
            XCTAssertEqual(previous.count, 1)
            XCTAssertEqual(current.count, 1)
        }
    }

    @MainActor
    func testReplacingObserverRemovesItFromItsOriginalCenter() {
        let first = NotificationCenter()
        let second = NotificationCenter()
        let name = Notification.Name("update")
        let previous = CancellationProbe()
        let current = CancellationProbe()
        let bag = CancellableBag()
        let old = first.addObserver(forName: name, object: nil, queue: nil) { _ in
            previous.dufapCancel()
        }
        old.store(in: bag, as: "observer", center: first)
        first.post(name: name, object: nil)
        let new = second.addObserver(forName: name, object: nil, queue: nil) { _ in
            current.dufapCancel()
        }
        new.store(in: bag, as: "observer", center: second)

        first.post(name: name, object: nil)
        second.post(name: name, object: nil)
        bag.cancelAll()
        second.post(name: name, object: nil)

        XCTAssertEqual(previous.count, 1)
        XCTAssertEqual(current.count, 1)
    }

    @MainActor
    func testBagRemovesObserverFromItsOriginalCenterOnRelease() {
        let center = NotificationCenter()
        let name = Notification.Name("update")
        let probe = CancellationProbe()
        let token = center.addObserver(forName: name, object: nil, queue: nil) { _ in
            probe.dufapCancel()
        }
        do {
            let bag = CancellableBag()
            token.store(in: bag, as: "observer", center: center)
            withExtendedLifetime(bag) { center.post(name: name, object: nil) }
        }
        center.post(name: name, object: nil)
        XCTAssertEqual(probe.count, 1)
    }

    func testSameIDCancelsPreviousTask() {
        let bag = CancellableBag()
        let first = makeTask()
        first.store(in: bag, as: "load")
        let replacement = makeTask()
        replacement.store(in: bag, as: "load")

        XCTAssertTrue(first.isCancelled)
        XCTAssertFalse(replacement.isCancelled)
        bag.cancelAll()
        XCTAssertTrue(replacement.isCancelled)
    }

    func testCancelAllRemovesTasksSynchronously() {
        let bag = CancellableBag()
        let task = makeTask()
        task.store(in: bag, as: "load")
        bag.cancelAll()

        XCTAssertTrue(task.isCancelled)
        XCTAssertNil(bag.cancel(id: "load"))
    }

    func testBagReleaseCancelsPendingWork() {
        let task = makeTask()
        do {
            let bag = CancellableBag()
            task.store(in: bag, as: "load")
        }
        XCTAssertTrue(task.isCancelled)
    }

    private func makeTask() -> Task<Void, Never> {
        // Keep the task pending until the bag cancels it, independent of clock speed.
        Task {
            let stream = AsyncStream<Void> { _ in }
            for await _ in stream {}
        }
    }
}

private final class ObservableCounter: NSObject {
    @objc
    dynamic var value = 0
}

private final class CancellationProbe: DufapCancellable, @unchecked Sendable {
    private let lock = NSLock()
    private var calls = 0

    var count: Int { lock.withLock { calls } }

    func dufapCancel() { lock.withLock { calls += 1 } }
}

private struct CancellationCallback: DufapCancellable {
    let callback: @Sendable () -> Void

    func dufapCancel() { callback() }
}
