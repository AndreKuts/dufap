import Combine
import Dufap
import XCTest

@MainActor
final class MacroCompatibilityTests: XCTestCase {
    func testGeneratedConversionsAgreeWithEachDeclaredMode() {
        func check<Event: ActionProtocol>(_ event: Event) {
            let acceptsSync = Event.SA(from: event) != nil
            let acceptsAsync = Event.AA(from: event) != nil
            XCTAssertEqual(acceptsSync, event.triggerMode == .sync)
            XCTAssertEqual(acceptsAsync, event.triggerMode == .async)
        }

        check(Immediate.increment)
        check(Deferred.load)
        check(Mixed.update)
        check(Mixed.load)
        check(Mixed.refresh)
        check(Mixed.save)
        XCTAssertTrue(Immediate.AA.self == Never.self)
        XCTAssertTrue(Deferred.SA.self == Never.self)
        XCTAssertTrue(EmptyEvent.SA.self == Never.self)
        XCTAssertTrue(EmptyEvent.AA.self == Never.self)
    }

    func testConversionPreservesPositionsDefaultsNestedValuesAndClosures() {
        let omitted = Submission.repeat(1, 2, default: .init(id: 3), transform: { $0 * 2 })
        let explicit = Submission.repeat(4, 5, value0: 6, default: .init(id: 8), transform: { $0 + 1 })

        func values(_ event: Submission) -> [Int] {
            guard case let .repeat(first, second, third, item, transform)? = Submission.SA(from: event)
            else { return [] }
            return [first, second, third, item.id, transform(third)]
        }

        XCTAssertEqual(values(omitted), [1, 2, 7, 3, 14])
        XCTAssertEqual(values(explicit), [4, 5, 6, 8, 7])
        XCTAssertEqual(omitted.actionName, "repeat")
    }

    func testObserversAndExplicitPublishedEachPublishOncePerWrite() {
        let observed = ObservedModel()
        let explicit = ExplicitModel()
        var observedValues: [Int] = []
        var explicitValues: [Int] = []
        let first = observed.statePublisher.sink { observedValues.append($0.value) }
        let second = explicit.statePublisher.sink { explicitValues.append($0.value) }
        defer {
            first.cancel()
            second.cancel()
        }

        observed.state = MockState(value: 1, text: "")
        explicit.state = MockState(value: 1, text: "")

        XCTAssertEqual(observedValues, [0, 1])
        XCTAssertEqual(explicitValues, [0, 1])
        XCTAssertEqual(observed.writes, ["willSet", "didSet"])
    }

    func testManualConversionsAcceptOneBothOrNeitherMode() {
        func check<Event: ActionProtocol>(_ event: Event, sync: Bool, async: Bool) {
            XCTAssertEqual(Event.SA(from: event) != nil, sync)
            XCTAssertEqual(Event.AA(from: event) != nil, async)
        }

        check(ManualEvent<ManualInput, Never>(triggerMode: .sync), sync: true, async: false)
        check(ManualEvent<Never, ManualInput>(triggerMode: .async), sync: false, async: true)
        check(ConflictingEvent(triggerMode: .async), sync: true, async: true)
        // Dispatching an unroutable action asserts in Debug. Inspect only the two conversions here.
        check(ManualEvent<Never, Never>(triggerMode: .sync), sync: false, async: false)
    }

    func testManualDispatchPrefersSyncWhenBothConversionsAcceptTheEvent() async {
        let wrapper = AnyViewModel(ManualModel())

        await wrapper.send(ConflictingEvent(triggerMode: .async))

        XCTAssertEqual(wrapper.text, "sync")
    }
}

@Action
private enum EmptyEvent {}

@Action
private enum Immediate {
    case increment
}

@Action
private enum Deferred {
    case load

    var triggerMode: TriggerMode { .async }
}

@Action
private enum Mixed {
    case update, load, refresh, save

    var triggerMode: TriggerMode {
        switch self {
        case Mixed.load, .refresh: .async
        case Self.save: .sync
        default: .sync
        }
    }
}

@Action
private enum Submission {
    struct Item {
        let id: Int
    }

    case `repeat`(_ first: Int, _ second: Int, value0: Int = 7, default: Item, transform: (Int) -> Int)
}

@MainActor
@ViewModel(action: EmptyEvent.self)
private final class ObservedModel {
    var writes: [String] = []
    var state = MockState(value: 0, text: "") {
        willSet { writes.append("willSet") }
        didSet { writes.append("didSet") }
    }
}

@MainActor
@ViewModel(action: EmptyEvent.self)
private final class ExplicitModel {
    @Combine.Published
    var state = MockState(value: 0, text: "")
}

private protocol ManualEventProtocol: ActionProtocol {}

private struct ManualEvent<Sync: SyncActionProtocol, Async: AsyncActionProtocol>: ManualEventProtocol {
    typealias SA = Sync
    typealias AA = Async

    let triggerMode: TriggerMode
}

private struct ManualInput: SyncActionProtocol, AsyncActionProtocol {
    init?(from original: any ActionProtocol) {
        guard original is any ManualEventProtocol else { return nil }
    }
}

private typealias ConflictingEvent = ManualEvent<ManualInput, ManualInput>

@MainActor
@ViewModel(action: ConflictingEvent.self)
private final class ManualModel {
    var state = MockState(value: 0, text: "")

    func trigger(action: ManualInput) { state.text = "sync" }

    func triggerAsync(action: ManualInput) async { state.text = "async" }
}
