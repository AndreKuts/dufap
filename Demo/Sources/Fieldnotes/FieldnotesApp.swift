import Dufap
import SwiftUI

@main
struct FieldnotesApp: App {
    @StateObject
    private var library = Library(LibraryModel())
    private let tracer = ActionTracer(limit: 120)

    init() {
        ActionPluginRegistry.register(tracer)
    }

    var body: some Scene {
        WindowGroup("Fieldnotes") {
            LibraryView(model: library, tracer: tracer)
                .tint(.teal)
                #if os(macOS)
                    .frame(minWidth: 460, idealWidth: 620, minHeight: 520, idealHeight: 700)
                    .onAppear {
                        NSApp.setActivationPolicy(.regular)
                        NSApp.activate(ignoringOtherApps: true)
                    }
                #endif
        }
        #if os(macOS)
            .commands { CommandGroup(replacing: .newItem) {} }
        #endif
    }
}
