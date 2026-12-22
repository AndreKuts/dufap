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

/// Controls whether a screen is visible without requiring `T` to conform to `Hashable`.
///
/// Identity, equality and hashing depend only on the case, not the associated value.
@frozen
public enum ScreenVisibility<T>: Hashable, Equatable, Identifiable {
    public static func == (lhs: ScreenVisibility<T>, rhs: ScreenVisibility<T>) -> Bool {
        lhs.id == rhs.id
    }

    public func hash(into hasher: inout Hasher) {
        hasher.combine(id)
    }

    public var id: Int {
        switch self {
        case .show:
            return 0
        case .hide:
            return 1
        }
    }

    /// Shows the screen with the supplied view model or state.
    case show(T)

    /// Hides the screen.
    case hide
}
