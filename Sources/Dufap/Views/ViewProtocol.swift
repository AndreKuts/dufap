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

import SwiftUI

/// A SwiftUI view that receives a view model with matching state and actions.
public protocol ViewProtocol where Self: View {
    associatedtype S: StateProtocol
    associatedtype A: ActionProtocol

    var viewModel: AnyViewModel<S, A> { get }
    init(_ viewModel: AnyViewModel<S, A>)
}

public extension ViewProtocol {
    /// Wraps an existing view model. Keep its ownership stable across redraws.
    @MainActor
    init<V: ViewModelProtocol>(viewModel: V) where V.A == A, V.S == S {
        self.init(AnyViewModel(viewModel))
    }
}
