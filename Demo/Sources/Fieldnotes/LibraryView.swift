import Dufap
import SwiftUI

@available(macOS 13, iOS 16, macCatalyst 16, tvOS 16, watchOS 9, *)
struct LibraryView: View {
    @ObservedObject
    var model: Library
    let tracer: ActionTracer

    var body: some View {
        NavigationStack(path: model.binding(\.path, onChange: LibraryAction.navigate)) {
            VStack(spacing: 0) {
                Picker("Collection", selection: model.binding(\.shelf, onChange: LibraryAction.select)) {
                    ForEach(Shelf.allCases, id: \.self) { shelf in
                        Text(shelf.rawValue).tag(shelf)
                    }
                }
                .labelsHidden()
                .pickerStyle(.segmented)
                .padding()

                List(model.stories) { story in
                    NavigationLink(value: Route.story(story.id)) {
                        HStack(spacing: 16) {
                            Image(systemName: story.symbol)
                                .font(.title2).foregroundStyle(.teal)
                                .frame(width: 50, height: 62)
                                .background(.teal.opacity(0.1), in: RoundedRectangle(cornerRadius: 6))
                            VStack(alignment: .leading, spacing: 5) {
                                Text(story.section).font(.caption.bold()).foregroundStyle(.secondary)
                                Text(story.title).font(.system(.headline, design: .serif))
                                Text(story.summary).font(.callout).foregroundStyle(.secondary)
                            }
                            Spacer()
                            if model.saved.contains(story.id) {
                                Image(systemName: "bookmark.fill").foregroundStyle(.orange)
                            }
                        }
                        .padding(.vertical, 10)
                    }
                }
                .listStyle(.plain)
                .overlay {
                    if model.stories.isEmpty { Text(model.emptyTitle).foregroundStyle(.secondary) }
                }
                .refreshable { await model.send(.refresh) }
            }
            .navigationTitle("Fieldnotes")
            .searchable(
                text: model.binding(\.query, onChange: LibraryAction.search), prompt: "Title or topic"
            )
            .toolbar {
                if model.loading { ProgressView().controlSize(.small) }
                Button {
                    model.trigger(action: .refresh)
                } label: {
                    Label("Refresh", systemImage: "arrow.clockwise")
                }
                .help("Refresh")
                Button {
                    model.trigger(action: .navigate([.timeline]))
                } label: {
                    Label("Activity", systemImage: "waveform.path.ecg")
                }
                .help("Activity")
            }
            .navigationDestination(for: Route.self) { route in
                switch route {
                case .story(let id):
                    if let story = Story.catalog.first(where: { $0.id == id }) {
                        ReaderView(model: model, story: story)
                    }
                case .timeline:
                    ActivityView(tracer: tracer)
                }
            }
        }
    }
}

@available(macOS 13, iOS 16, macCatalyst 16, tvOS 16, watchOS 9, *)
struct ReaderView: View {
    @ObservedObject
    var model: Library
    let story: Story

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                Image(systemName: story.symbol).font(.largeTitle).foregroundStyle(.teal)
                Text(story.title).font(.system(.largeTitle, design: .serif).bold())
                Text(story.summary).font(.title3).foregroundStyle(.secondary)
                Divider()
                Text(story.text).font(.system(.title3, design: .serif)).lineSpacing(6)
                    .textSelection(.enabled)
            }
            .frame(maxWidth: 550, alignment: .leading)
            .padding(28)
        }
        .navigationTitle(story.section)
        .toolbar {
            Button {
                model.trigger(action: .bookmark(story.id))
            } label: {
                if model.saved.contains(story.id) {
                    Label("Remove from Saved", systemImage: "bookmark.fill")
                } else {
                    Label("Save story", systemImage: "bookmark")
                }
            }
            .help("Toggle bookmark")
        }
    }
}

@available(macOS 13, iOS 16, macCatalyst 16, tvOS 16, watchOS 9, *)
struct ActivityView: View {
    let tracer: ActionTracer

    var body: some View {
        TimelineView(.periodic(from: .now, by: 1)) { _ in
            let snapshot = tracer.traces
            List(snapshot.indices.reversed(), id: \.self) { index in
                let event = snapshot[index]
                HStack {
                    Text(event.timestamp, style: .time).foregroundStyle(.secondary)
                    Text(event.actionDescription).bold()
                    Spacer()
                    Text(String(describing: event.phase))
                    if let duration = event.duration {
                        Text("\(duration * 1000, specifier: "%.1f") ms").monospacedDigit()
                    }
                }
                .font(.callout)
            }
            .overlay { if snapshot.isEmpty { Text("No activity") } }
        }
        .navigationTitle("Activity")
        .toolbar {
            Button {
                tracer.removeAll()
            } label: {
                Label("Clear activity", systemImage: "trash")
            }
            .help("Clear activity")
        }
    }
}
