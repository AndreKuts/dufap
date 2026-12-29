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

private extension EnumDeclSyntax {
    var actionIsolation: String {
        modifiers.contains { $0.name.text == "nonisolated" } ? "nonisolated " : ""
    }
}

public enum ActionMacro: MemberMacro, ExtensionMacro {
    public static func expansion(
        of node: AttributeSyntax,
        providingMembersOf declaration: some DeclGroupSyntax,
        conformingTo protocols: [TypeSyntax],
        in context: some MacroExpansionContext
    ) throws -> [DeclSyntax] {
        guard let action = declaration.as(EnumDeclSyntax.self) else {
            context.reportError(
                .actionTarget,
                "`@Action` can only be applied to an enum. Use `@Action enum MyAction { ... }`.", at: node)
            return []
        }
        guard node.arguments?.as(LabeledExprListSyntax.self)?.isEmpty != false else {
            context.reportError(
                .actionArguments,
                "`@Action` does not take arguments. Use `@Action enum MyAction { ... }`.", at: node)
            return []
        }

        let members = action.memberBlock.members
        if let block = members.conditionalCases {
            context.reportError(
                .actionConditionalCases,
                "Move `#if` outside the `@Action` enum to select its cases.", at: block)
            return []
        }
        let cases = members.compactMap { $0.decl.as(EnumCaseDeclSyntax.self) }.flatMap(\.elements)
        let names = Set(cases.map { $0.name.caseName })
        guard names.count == cases.count else {
            context.reportError(
                .actionOverload,
                "`@Action` requires distinct case names. Rename overloaded cases.", at: node)
            return []
        }

        for name in ["triggerMode", "actionName"] {
            if let block = members.propertyInEveryBranch(name) {
                context.reportError(
                    .actionConditionalProperty,
                    "Declare `\(name)` once in the enum body or move `#if` outside the `@Action` enum.",
                    at: block)
                return []
            }
        }

        let triggerMode = members.instanceProperty("triggerMode")
        var asyncNames: Set<String> = []
        if let mode = triggerMode {
            guard let parsed = asyncCases(in: mode, names: names) else {
                context.reportError(
                    .actionMode,
                    "Use `.sync`, `.async` or an exhaustive `switch self` in `triggerMode`. "
                        + "Match each case by name without conditions.",
                    at: mode)
                return []
            }
            asyncNames = parsed
        }

        let access = declaration.witnessAccess
        var result: [DeclSyntax] = []
        // Reserve the default witness so a separate extension cannot silently change the mode.
        if triggerMode == nil {
            result.append("\(raw: access)var triggerMode: TriggerMode { .sync }")
        }
        if members.instanceProperty("actionName") == nil {
            let labels = cases.map { element in
                let name = element.name.text
                let label = element.name.caseName
                return "case .\(name): return \"\(label)\""
            }
            result.append(
                """
                \(raw: access)var actionName: String {
                    switch self {
                    \(raw: labels.joined(separator: "\n"))
                    }
                }
                """)
        }

        let sync = cases.filter { !asyncNames.contains($0.name.caseName) }
        let async = cases.filter { asyncNames.contains($0.name.caseName) }
        for (type, elements) in [("SyncAction", sync), ("AsyncAction", async)] where !elements.isEmpty {
            let conversions = elements.map(conversion).joined(separator: "\n")
            let fallback = elements.count == cases.count ? "" : "\ndefault: return nil"
            let declarations = elements.map {
                "case \($0.name.text)\($0.parameterClause?.trimmedDescription ?? "")"
            }
            result.append(
                """
                \(raw: access)\(raw: action.actionIsolation)enum \(raw: type): \(raw: type)Protocol {
                    \(raw: access)init?(from original: any ActionProtocol) {
                        guard let original = original as? \(action.name.trimmed) else { return nil }
                        switch original {
                        \(raw: conversions + fallback)
                        }
                    }

                    \(raw: declarations.joined(separator: "\n"))
                }
                """)
        }
        result.append("\(raw: access)typealias SA = \(raw: sync.isEmpty ? "Never" : "SyncAction")")
        result.append("\(raw: access)typealias AA = \(raw: async.isEmpty ? "Never" : "AsyncAction")")
        return result
    }

    public static func expansion(
        of node: AttributeSyntax,
        attachedTo declaration: some DeclGroupSyntax,
        providingExtensionsOf type: some TypeSyntaxProtocol,
        conformingTo protocols: [TypeSyntax],
        in context: some MacroExpansionContext
    ) throws -> [ExtensionDeclSyntax] {
        guard let action = declaration.as(EnumDeclSyntax.self),
            action.memberBlock.members.conditionalCases == nil,
            action.memberBlock.members.propertyInEveryBranch("triggerMode") == nil,
            action.memberBlock.members.propertyInEveryBranch("actionName") == nil,
            node.arguments?.as(LabeledExprListSyntax.self)?.isEmpty != false
        else { return [] }
        // A client with default MainActor isolation can infer an isolated conformance.
        return [
            try ExtensionDeclSyntax(
                "extension \(type.trimmed): \(raw: action.actionIsolation)ActionProtocol { }")
        ]
    }

    private static func conversion(_ element: EnumCaseElementSyntax) -> String {
        let name = element.name.text
        guard let params = element.parameterClause?.parameters else {
            return "case .\(name): self = .\(name)"
        }
        // Positional bindings avoid collisions with keywords, labels and repeated underscores.
        let pattern = params.enumerated().map { "let value\($0.offset)" }.joined(separator: ", ")
        let args = params.enumerated().map { index, param in
            let label = param.firstName?.text ?? "_"
            return label == "_" ? "value\(index)" : "\(label): value\(index)"
        }.joined(separator: ", ")
        return "case .\(name)(\(pattern)): self = .\(name)(\(args))"
    }

    private static func asyncCases(in property: PatternBindingSyntax, names: Set<String>) -> Set<String>? {
        guard let body = property.accessorBlock?.accessors.as(CodeBlockItemListSyntax.self),
            let expression = singleExpression(body)
        else { return nil }
        if let async = mode(expression) { return async ? names : [] }
        guard let selection = expression.as(SwitchExprSyntax.self),
            selection.subject.trimmedDescription == "self"
        else { return nil }

        var remaining = names
        var asyncNames: Set<String> = []
        for branch in selection.cases {
            guard let clause = branch.as(SwitchCaseSyntax.self),
                let value = singleExpression(clause.statements),
                let async = mode(value)
            else { return nil }
            if let label = clause.label.as(SwitchCaseLabelSyntax.self) {
                for item in label.caseItems {
                    guard item.whereClause == nil,
                        let member = item.pattern.as(ExpressionPatternSyntax.self)?.expression.as(
                            MemberAccessExprSyntax.self),
                        let name = remaining.remove(member.declName.baseName.caseName)
                    else { return nil }
                    if async { asyncNames.insert(name) }
                }
            } else {
                if async { asyncNames.formUnion(remaining) }
                remaining.removeAll()
            }
        }
        return remaining.isEmpty ? asyncNames : nil
    }

    private static func singleExpression(_ body: CodeBlockItemListSyntax) -> ExprSyntax? {
        guard body.count == 1, let item = body.first?.item else { return nil }
        return item.as(ExprSyntax.self)
            ?? item.as(ExpressionStmtSyntax.self)?.expression
            ?? item.as(ReturnStmtSyntax.self)?.expression
    }

    private static func mode(_ expression: ExprSyntax) -> Bool? {
        guard let member = expression.as(MemberAccessExprSyntax.self),
            member.base == nil || member.base?.trimmedDescription == "TriggerMode"
        else { return nil }
        switch member.declName.baseName.text {
        case "async": return true
        case "sync": return false
        default: return nil
        }
    }
}

private extension TokenSyntax {
    var caseName: String { identifier?.name ?? text }
}
