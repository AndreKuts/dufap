import Combine
import Dufap
import Foundation

typealias Library = AnyViewModel<LibraryState, LibraryAction>

struct Story: Identifiable, Equatable {
    let id: String
    let section: String
    let title: String
    let summary: String
    let text: String
    let symbol: String

    static let catalog: [Story] = [
        Story(
            id: "blue", section: "Photography", title: "Before the city wakes",
            summary: "A short walk in the half hour before sunrise.",
            text: """
                At 5:12 the station clock is almost the same colour as the sky. The bakery is the only shop \
                with its lights on. I put the camera away for a block to let my eyes adjust.

                At the bridge the river holds two cities. One is a row of grey roofs. The other breaks into \
                strips every time a tram passes. I wait for the next tram.

                The frame I keep is the last one, when the sky is bright enough to see the baker leaning out \
                of his window.
                """, symbol: "sun.horizon"),
        Story(
            id: "type", section: "Design", title: "The spacing between letters",
            summary: "Why a sign painter carries a roll of tracing paper.",
            text: """
                The first thing Vera paints is the space around the name. She marks the middle of the window \
                with a scrap of tape, then shifts it a little to the left.

                We try laying the letters out with a ruler. The two round ones look stranded. Vera traces \
                their outlines, cuts the paper and slides the shapes together until the gaps look equal from \
                across the street.
                """, symbol: "textformat"),
        Story(
            id: "islands", section: "Travel", title: "Three stops by water",
            summary: "A ferry timetable makes a surprisingly good itinerary.",
            text: """
                A return ticket leaves enough time for three stops. At the first we borrow a pencil and draw \
                the shape of the harbour on the back of the schedule.

                At the second a shower sends us into the post office. We buy stamps and send the drawing \
                home. By the third stop the rain has cleared and the only plan left is the last boat back.
                """, symbol: "ferry"),
        Story(
            id: "sound", section: "Sound", title: "A room in four seconds",
            summary: "Listening for the shape of an empty hall.",
            text: """
                In an empty theatre a clap lasts almost four seconds. The first reflection comes back from \
                the balcony. Then the sound gathers at the ceiling and falls away in a low rustle.

                After the seats fill, the room shrinks. The same clap barely reaches the far wall. We move \
                the microphones closer and start the recording again.
                """, symbol: "waveform"),
        Story(
            id: "print", section: "Design", title: "The last proof",
            summary: "Making a two-colour poster on a hand press.",
            text: """
                First comes the yellow. We hang the sheets overhead to dry and clean the rollers twice \
                before mixing the blue.

                A fraction of a millimetre separates the second impression from the first. The tiny line of \
                bare paper looks like light along the edge of a hill. We keep the mistake.
                """, symbol: "printer"),
    ]
}

@Pathable(.value)
enum Route {
    case story(String)
    case timeline
}

enum Shelf: String, CaseIterable { case library = "Library", saved = "Saved" }

struct LibraryState: StateProtocol {
    var path: [Route] = []
    var shelf: Shelf = .library
    var query = ""
    var stories = Story.catalog
    var saved: Set<String> = []
    var loading = false
    var emptyTitle = ""
}

@Action
enum LibraryAction {
    case search(String)
    case select(Shelf)
    case bookmark(String)
    case navigate([Route])
    case refresh

    var triggerMode: TriggerMode {
        switch self {
        case .refresh: .async
        default: .sync
        }
    }
}

@MainActor
@ViewModel(action: LibraryAction.self)
final class LibraryModel {
    var state = LibraryState()
    private let defaults: UserDefaults
    private let key = "Fieldnotes.bookmarks"
    private var generation = 0
    private var catalog = Story.catalog

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        state.saved = Set(defaults.stringArray(forKey: key) ?? [])
    }

    func trigger(action: LibraryAction.SyncAction) {
        var next = state
        switch action {
        case .search(let text):
            next.query = text
        case .select(let shelf):
            next.shelf = shelf
        case .bookmark(let id):
            if !next.saved.insert(id).inserted { next.saved.remove(id) }
            defaults.set(Array(next.saved), forKey: key)
        case .navigate(let path):
            state.path = path
            return
        }
        state = filtered(next)
    }

    func triggerAsync(action: LibraryAction.AsyncAction) async {
        generation += 1
        let request = generation
        state.loading = true
        defer {
            if generation == request { state.loading = false }
        }

        // Simulate latency locally so refresh and cancellation work offline.
        do { try await Task.sleep(nanoseconds: 600_000_000) } catch { return }
        guard !Task.isCancelled else { return }
        let first = catalog.removeFirst()
        catalog.append(first)
        state = filtered(state)
    }

    private func filtered(_ input: LibraryState) -> LibraryState {
        var state = input
        let query = state.query.trimmingCharacters(in: .whitespacesAndNewlines)
        state.stories = catalog.filter { story in
            (state.shelf == .library || state.saved.contains(story.id))
                && (query.isEmpty || story.title.localizedCaseInsensitiveContains(query)
                    || story.section.localizedCaseInsensitiveContains(query))
        }
        state.emptyTitle = query.isEmpty ? "No saved stories" : "No matching stories"
        return state
    }
}
