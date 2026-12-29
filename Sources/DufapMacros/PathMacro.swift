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

public enum PathMacro: ExtensionMacro {
    private enum IdentityMode {
        case `case`
        case value
        case invalid
    }

    public static func expansion(
        of node: AttributeSyntax,
        attachedTo declaration: some DeclGroupSyntax,
        providingExtensionsOf type: some TypeSyntaxProtocol,
        conformingTo protocols: [TypeSyntax],
        in context: some MacroExpansionContext
    ) throws -> [ExtensionDeclSyntax] {
        guard let enumDecl = declaration.as(EnumDeclSyntax.self) else {
            context.reportError(
                .pathTarget,
                "`@Pathable` can only be applied to enums.", at: node)
            return []
        }

        let access = declaration.witnessAccess
        let enumName = type.trimmedDescription
        let conformances = ["Hashable", "Equatable", "Identifiable"]
            .map { enumDecl.explicitNonisolated + $0 }
            .joined(separator: ", ")
        let header = "extension \(enumName): \(conformances)"

        switch identityMode(from: node) {
        case .case:
            if let block = enumDecl.memberBlock.members.conditionalCases {
                context.reportError(
                    .pathConditionalCases,
                    "Move `#if` outside the `@Pathable` enum or use `.value`.", at: block)
                return []
            }
            var names: Set<String> = []
            for member in enumDecl.memberBlock.members {
                guard let cases = member.decl.as(EnumCaseDeclSyntax.self) else { continue }
                for element in cases.elements {
                    let name = element.name.identifier?.name ?? element.name.text
                    if !names.insert(name).inserted {
                        context.reportError(
                            .pathOverload,
                            "Rename overloaded route `\(name)` for case identity or use `@Pathable(.value)`.",
                            at: element.name)
                        return []
                    }
                }
            }
            return [
                caseIdentityExtension(enumDecl: enumDecl, enumName: enumName, header: header, access: access)
            ]
        case .value:
            return [valueIdentityExtension(header: header, access: access)]
        case .invalid:
            context.reportError(
                .pathIdentity,
                "`@Pathable` supports `.case` and `.value` identity modes.", at: node)
            return []
        }
    }

    private static func identityMode(from node: AttributeSyntax) -> IdentityMode {
        guard let arguments = node.arguments?.as(LabeledExprListSyntax.self),
            let firstArgument = arguments.first
        else {
            return .case
        }

        guard arguments.count == 1, firstArgument.label == nil,
            let memberName = firstArgument.expression.as(MemberAccessExprSyntax.self)?.declName.baseName.text
        else {
            return .invalid
        }

        switch memberName {
        case "case":
            return .case
        case "value":
            return .value
        default:
            return .invalid
        }
    }

    private static func caseIdentityExtension(
        enumDecl: EnumDeclSyntax,
        enumName: String,
        header: String,
        access: String
    ) -> ExtensionDeclSyntax {
        let cases = enumDecl.memberBlock.members
            .compactMap { $0.decl.as(EnumCaseDeclSyntax.self)?.elements }
            .flatMap { $0 }
            .enumerated().map { "case .\($1.name.text): return \($0)" }
            .joined(separator: "\n")

        let extensionCode: DeclSyntax = """
            \(raw: header) {

                \(raw: access)static func == (lhs: \(raw: enumName), rhs: \(raw: enumName)) -> Bool {
                    lhs.index == rhs.index
                }

                \(raw: access)func hash(into hasher: inout Hasher) {
                    hasher.combine(index)
                }

                \(raw: access)var index: Int {
                    switch self {
            \(raw: cases)
                    }
                }

                \(raw: access)var id: Int { index }

            }
            """

        return extensionCode.cast(ExtensionDeclSyntax.self)
    }

    private static func valueIdentityExtension(
        header: String,
        access: String
    ) -> ExtensionDeclSyntax {
        let extensionCode: DeclSyntax = """
            \(raw: header) {

                \(raw: access)var id: Self { self }

            }
            """

        return extensionCode.cast(ExtensionDeclSyntax.self)
    }
}
