import AppKit
import SwiftUI

#if DUFAP
    import Dufap
#endif

struct Input: Equatable {
    var text = "Morning"
}

#if DUFAP
    extension Input: StateProtocol {}

    @Action
    enum Edit { case change(String) }

    @MainActor
    @ViewModel(action: Edit.self)
    final class Editor {
        var state = Input()

        func trigger(action: Edit.SyncAction) {
            switch action {
            case .change(let value): state.text = value
            }
        }
    }

    typealias Model = AnyViewModel<Input, Edit>

    @MainActor
    func makeModel() -> Model { Model(Editor()) }

    @MainActor
    func update(_ model: Model, _ text: String) { model.trigger(action: .change(text)) }
#else
    @MainActor
    final class Model: ObservableObject {
        @Published
        var state = Input()

        func change(_ text: String) { state.text = text }
    }

    @MainActor
    func makeModel() -> Model { Model() }

    @MainActor
    func update(_ model: Model, _ text: String) { model.change(text) }
#endif

struct Screen: View {
    @ObservedObject
    var model: Model

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Schedule").font(.title.bold())
            ForEach(1...8, id: \.self) { index in
                HStack {
                    Text("Session \(index)")
                    Spacer()
                    Text(model.state.text).foregroundStyle(.secondary)
                }
            }
        }
        .padding(20)
        .frame(width: 340, height: 320)
        .background(Color.white)
        .environment(\.colorScheme, .light)
    }
}

@main
struct ScreenBench {
    @MainActor
    static func main() {
        let app = NSApplication.shared
        app.setActivationPolicy(.prohibited)
        app.finishLaunching()
        let model = makeModel()
        let values = ["Evening", "Morning"]
        var changes = 0
        let subscription = model.objectWillChange.sink { _ in changes += 1 }
        defer { subscription.cancel() }

        var samples = [UInt64]()
        for _ in 0..<8 {
            let start = DispatchTime.now().uptimeNanoseconds
            for i in 0..<50_000 { update(model, values[i % 2]) }
            samples.append((DispatchTime.now().uptimeNanoseconds - start) / 50_000)
        }
        precondition(changes == 400_000)
        print("median ns per state change:", samples.dropFirst().sorted()[3])

        let host = NSHostingView(rootView: Screen(model: model))
        let rect = NSRect(x: 0, y: 0, width: 340, height: 320)
        let window = NSWindow(contentRect: rect, styleMask: .borderless, backing: .buffered, defer: false)
        window.contentView = host
        defer { withExtendedLifetime(window) {} }
        let bitmap = host.bitmapImageRepForCachingDisplay(in: rect)!

        func frame(_ text: String) {
            update(model, text)
            host.layoutSubtreeIfNeeded()
            host.cacheDisplay(in: rect, to: bitmap)
        }

        func pixels() -> Data {
            Data(bytes: bitmap.bitmapData!, count: bitmap.bytesPerRow * bitmap.pixelsHigh)
        }

        for i in 0..<20 { frame(values[i % 2]) }
        let before = pixels()
        frame(values[0])
        let after = pixels()
        frame(values[1])
        precondition(before != after && before == pixels(), "SwiftUI did not render alternating frames")

        var render = [UInt64]()
        for i in 0..<300 {
            let start = DispatchTime.now().uptimeNanoseconds
            autoreleasepool { frame(values[i % 2]) }
            render.append(DispatchTime.now().uptimeNanoseconds - start)
        }
        let sorted = render.sorted()
        print("render us p50:", sorted[150] / 1000, "p95:", sorted[284] / 1000)
        precondition(model.state.text == "Morning")
    }
}
