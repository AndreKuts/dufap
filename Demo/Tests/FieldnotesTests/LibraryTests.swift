import Combine
import Dufap
import XCTest

@testable import Fieldnotes

@MainActor
final class LibraryTests: XCTestCase {
    func testSearchPublishesOneConsistentSnapshot() {
        let model = LibraryModel()
        let library = Library(model)
        var changes: [LibraryState] = []
        let subscription = model.statePublisher.dropFirst().sink { changes.append($0) }
        defer { subscription.cancel() }

        library.trigger(action: .search("design"))

        XCTAssertEqual(changes, [library.state])
        XCTAssertEqual(changes.first?.stories.map(\.id), ["type", "print"])
    }

    func testSavedStoriesPersistAcrossViewModels() throws {
        let suite = UUID().uuidString
        let store = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { store.removePersistentDomain(forName: suite) }
        let library = Library(LibraryModel(defaults: store))

        library.binding(\.query, onChange: LibraryAction.search).wrappedValue = "design"
        XCTAssertEqual(library.stories.map(\.id), ["type", "print"])

        library.trigger(action: .navigate([.story("print")]))
        library.trigger(action: .bookmark("print"))
        library.trigger(action: .navigate([]))
        library.trigger(action: .select(.saved))
        XCTAssertEqual(library.stories.map(\.id), ["print"])

        let reopened = Library(LibraryModel(defaults: store))
        reopened.trigger(action: .select(.saved))
        XCTAssertEqual(reopened.stories, library.stories)

        reopened.trigger(action: .bookmark("print"))
        XCTAssertTrue(reopened.stories.isEmpty)
    }

    func testRefreshAndTracingExcludeSearchText() async {
        let tracer = ActionTracer()
        ActionPluginRegistry.register(tracer)
        defer { ActionPluginRegistry.removeAll() }
        let library = Library(LibraryModel())

        library.trigger(action: .search("private query"))
        XCTAssertEqual(tracer.traces.last?.actionDescription, "search")

        library.trigger(action: .search(""))
        library.trigger(action: .refresh)
        await library.send(.refresh)

        XCTAssertFalse(library.loading)
        XCTAssertEqual(library.stories.first?.id, Story.catalog[1].id)
        XCTAssertEqual(tracer.traces.filter { $0.phase == .didCancel }.count, 1)
    }
}
