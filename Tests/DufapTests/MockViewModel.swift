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

@MainActor
@ViewModel(action: MockAction.self)
final class MockViewModel {
    var state: MockState
    var syncMutationCount = 0
    var started: [String] = []
    var onStart: ((String) async -> Void)?

    init(state: MockState) { self.state = state }

    func trigger(action: MockAction.SA) {
        syncMutationCount += 1
        switch action {
        case .sync(let value): state.value = value
        case .increment: state.value += 1
        }
    }

    func triggerAsync(action: MockAction.AA) async {
        let value: String
        switch action {
        case .async(let text), .refresh(let text): value = text
        }
        started.append(value)
        await onStart?(value)
        guard !Task.isCancelled else { return }
        state.text = value
    }
}
