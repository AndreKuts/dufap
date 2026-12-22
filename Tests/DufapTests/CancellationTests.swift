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
