import Dufap
import SwiftUI

@main
@MainActor
struct DufapClientApp: App {
    var body: some Scene {
        WindowGroup { ClientRoot() }
    }
}

@MainActor
private struct ClientRoot: View {
    @StateObject
    private var model = AnyViewModel(ClientModel())

    var body: some View { Editor(model) }
}

@MainActor
@ViewWith(state: ClientState.self, action: ClientAction.self)
private struct Editor: View {
    @ObservedObject
    var viewModel: AnyViewModel<ClientState, ClientAction>

    init(_ viewModel: AnyViewModel<ClientState, ClientAction>) {
        self.viewModel = viewModel
    }

    private var path: Binding<[ClientRoute]> {
        viewModel.binding(\.path, onChange: ClientAction.navigate)
    }

    var body: some View {
        NavigationStack(path: path) {
            Form {
                TextField("Draft", text: viewModel.binding(\.draft, onChange: ClientAction.edit))
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .submitLabel(.done)
                    .accessibilityIdentifier("draft")
                Text(verbatim: "Draft \(viewModel.draft)")
                Button("Open item") { path.wrappedValue = [.item(1)] }
                    .accessibilityIdentifier("open")
                Outcome(state: viewModel.state)
            }
            .navigationTitle("Dufap client")
            .navigationBarTitleDisplayMode(.inline)
            .navigationDestination(for: ClientRoute.self) { route in
                switch route {
                case .item(let id):
                    ItemView(viewModel: viewModel, id: id, path: path)
                }
            }
        }
    }
}

@MainActor
private struct ItemView: View {
    @ObservedObject
    var viewModel: AnyViewModel<ClientState, ClientAction>
    let id: Int
    @Binding
    var path: [ClientRoute]

    var body: some View {
        Form {
            Text(verbatim: "Item \(id)")
            Button("Replace item") { path = [.item(id == 1 ? 2 : 1)] }
                .accessibilityIdentifier("replace")
            ForEach(Request.allCases, id: \.self) { request in
                if viewModel.pending.contains(request) {
                    Button("Reply \(request.rawValue)") { viewModel.trigger(action: .reply(request)) }
                        .accessibilityIdentifier("reply-\(request.rawValue)")
                } else {
                    Button("Start \(request.rawValue)") { viewModel.trigger(action: .refresh(request)) }
                        .accessibilityIdentifier("start-\(request.rawValue)")
                }
            }
            Outcome(state: viewModel.state)
            Button("Close item") { path = [] }
                .accessibilityIdentifier("close")
        }
        .navigationTitle("Item details")
        .navigationBarTitleDisplayMode(.inline)
    }
}

private struct Outcome: View {
    let state: ClientState

    var body: some View {
        VStack(alignment: .leading) {
            Text(verbatim: "Result \(state.result?.rawValue ?? "none")")
            Text(verbatim: "Discarded \(state.discarded?.rawValue ?? "none")")
        }
        .accessibilityElement(children: .contain)
    }
}
