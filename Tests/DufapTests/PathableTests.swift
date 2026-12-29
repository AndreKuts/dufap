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
import XCTest

final class PathableTests: XCTestCase {
    func testCaseIdentityIgnoresAssociatedValuesAndAllowsNonHashablePayloads() {
        let first = CaseRoute.details(NonHashablePayload(value: "1"))
        let second = CaseRoute.details(NonHashablePayload(value: "2"))

        XCTAssertEqual(first, second)
        XCTAssertEqual(first.id, second.id)
    }

    func testValueIdentityUsesAssociatedValues() {
        let first = ValueRoute.details(id: "1")
        let second = ValueRoute.details(id: "2")

        XCTAssertNotEqual(first, second)
        XCTAssertNotEqual(first.id, second.id)
    }

    @MainActor
    func testBindingUsesRouteEqualityForPathsAndOptionalSelections() {
        let wrapper = AnyViewModel(RouteModel())
        let byCase = wrapper.binding(\.casePath, onChange: RouteAction.casePath)
        let byValue = wrapper.binding(\.valuePath, onChange: RouteAction.valuePath)
        let caseSelection = wrapper.binding(\.caseSelection, onChange: RouteAction.caseSelection)
        let valueSelection = wrapper.binding(\.valueSelection, onChange: RouteAction.valueSelection)

        for _ in 0..<2 {
            byCase.wrappedValue = [.details(NonHashablePayload(value: "2"))]
            byValue.wrappedValue = [.details(id: "2")]
            caseSelection.wrappedValue = .details(NonHashablePayload(value: "2"))
            valueSelection.wrappedValue = .details(id: "2")
        }

        // Equality alone cannot tell us which payload survived.
        guard case let .details(caseID)? = wrapper.casePath.first,
            case let .details(valueID)? = wrapper.valuePath.first,
            case let .details(selectedCase)? = wrapper.caseSelection,
            case let .details(selectedValue)? = wrapper.valueSelection
        else { return XCTFail("Expected four detail routes.") }
        XCTAssertEqual([caseID.value, selectedCase.value], ["1", "1"])
        XCTAssertEqual([valueID, selectedValue], ["2", "2"])
        XCTAssertEqual(wrapper.changes, 2)

        caseSelection.wrappedValue = nil
        caseSelection.wrappedValue = nil
        XCTAssertNil(wrapper.caseSelection)
        XCTAssertEqual(wrapper.changes, 3)
    }
}

private final class NonHashablePayload {
    let value: String

    init(value: String) {
        self.value = value
    }
}

@Pathable(.case)
private enum CaseRoute {
    case home
    case details(NonHashablePayload)
}

@Pathable(.value)
private enum ValueRoute {
    case home
    case details(id: String)
}

private struct RouteState: StateProtocol {
    var casePath = [CaseRoute.details(NonHashablePayload(value: "1"))]
    var valuePath = [ValueRoute.details(id: "1")]
    var caseSelection: CaseRoute? = .details(NonHashablePayload(value: "1"))
    var valueSelection: ValueRoute? = .details(id: "1")
    var changes = 0
}

@Action
private enum RouteAction {
    case casePath([CaseRoute])
    case valuePath([ValueRoute])
    case caseSelection(CaseRoute?)
    case valueSelection(ValueRoute?)
}

@MainActor
@ViewModel(action: RouteAction.self)
private final class RouteModel {
    var state = RouteState()

    func trigger(action: RouteAction.SA) {
        state.changes += 1
        switch action {
        case .casePath(let path): state.casePath = path
        case .valuePath(let path): state.valuePath = path
        case .caseSelection(let route): state.caseSelection = route
        case .valueSelection(let route): state.valueSelection = route
        }
    }
}
