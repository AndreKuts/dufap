import Dufap
import SwiftUI

nonisolated struct LoginExampleState: StateProtocol {
    var email = ""
    var password = ""
    var isLoading = false
    var message = ""

    var isSubmitEnabled: Bool { email.contains("@") && password.count >= 8 }
}

@Action
nonisolated enum LoginExampleAction {
    case emailChanged(String)
    case passwordChanged(String)
    case submitTapped

    var triggerMode: TriggerMode {
        switch self {
        case .submitTapped: return .async
        default: return .sync
        }
    }
}

extension LoginExampleAction: LoggableAction {
    var logDescription: String {
        switch self {
        case .emailChanged(let email):
            return "emailChanged(\(PrivacyMask.email(email)))"
        case .passwordChanged(let password):
            return "passwordChanged(\(PrivacyMask.password(password)))"
        case .submitTapped:
            return "submitTapped"
        }
    }
}

@MainActor
@ViewModel(action: LoginExampleAction.self)
final class LoginExampleViewModel {
    var state = LoginExampleState()
    private var attempt = 0

    func trigger(action: LoginExampleAction.SyncAction) {
        switch action {
        case .emailChanged(let email):
            state.email = email
        case .passwordChanged(let password):
            state.password = password
        }
    }

    func triggerAsync(action: LoginExampleAction.AsyncAction) async {
        guard state.isSubmitEnabled else { return }
        attempt += 1
        let current = attempt
        state.isLoading = true
        state.message = ""
        defer {
            if attempt == current { state.isLoading = false }
        }

        do {
            try await Task.sleep(nanoseconds: 300_000_000)
            try Task.checkCancellation()
            state.message = "Demo sign-in complete"
        } catch {
            guard !Task.isCancelled else { return }
            state.message = "Try again"
        }
    }
}

@ViewWith(state: LoginExampleState.self, action: LoginExampleAction.self)
struct LoginExampleView: View {
    @ObservedObject
    var viewModel: AnyViewModel<LoginExampleState, LoginExampleAction>

    init(_ viewModel: AnyViewModel<LoginExampleState, LoginExampleAction>) {
        self.viewModel = viewModel
    }

    var body: some View {
        Form {
            TextField("Email", text: viewModel.binding(\.email, onChange: LoginExampleAction.emailChanged))
            SecureField(
                "Password", text: viewModel.binding(\.password, onChange: LoginExampleAction.passwordChanged))
            Button(viewModel.isLoading ? "Signing In" : "Sign In") {
                viewModel.trigger(action: .submitTapped)
            }
            .disabled(!viewModel.isSubmitEnabled)
            Text(viewModel.message)
        }
        .disabled(viewModel.isLoading)
    }
}
