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

import SwiftSyntax
import SwiftSyntaxBuilder
import SwiftSyntaxMacros

public enum ViewStateActionMacro: ExtensionMacro {
    public static func expansion(
        of node: AttributeSyntax,
        attachedTo declaration: some DeclGroupSyntax,
        providingExtensionsOf type: some TypeSyntaxProtocol,
        conformingTo protocols: [TypeSyntax],
        in context: some MacroExpansionContext
    ) throws -> [ExtensionDeclSyntax] {
        guard declaration.is(StructDeclSyntax.self) else {
            context.reportError(
                .viewTarget,
                "`@ViewWith` can only be applied to a struct. "
                    + "Use `@ViewWith(state: MyState.self, action: MyAction.self)` on a SwiftUI view.",
                at: node)
            return []
        }
        guard let args = node.arguments?.as(LabeledExprListSyntax.self),
            args.map({ $0.label?.text }) == ["state", "action"]
        else {
            context.reportError(
                .viewArguments,
                "`@ViewWith` requires state and action types. "
                    + "Use `@ViewWith(state: MyState.self, action: MyAction.self)`.",
                at: node)
            return []
        }
        guard let state = args.first?.metatypeName, let action = args.last?.metatypeName else {
            context.reportError(
                .viewMetatype,
                "`@ViewWith` arguments must use `.self`. "
                    + "Use `@ViewWith(state: MyState.self, action: MyAction.self)`.",
                at: node)
            return []
        }
        let access = declaration.witnessAccess
        let declared = declaration.declaredAliases
        let aliases = [("S", state), ("A", action)].compactMap { name, value -> String? in
            guard name != value, !declared.contains(name) else { return nil }
            return "\(access)typealias \(name) = \(value)"
        }
        return [
            try ExtensionDeclSyntax(
                """
                extension \(type.trimmed): ViewProtocol {
                    \(raw: aliases.joined(separator: "\n"))
                }
                """)
        ]
    }
}
