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

import SwiftDiagnostics
import SwiftSyntax
import SwiftSyntaxMacros

// Keep these identifiers stable across changes to the diagnostic wording.
enum DiagnosticKind: String {
    case actionTarget = "action.target"
    case actionArguments = "action.arguments"
    case actionConditionalCases = "action.conditional-cases"
    case actionConditionalProperty = "action.conditional-property"
    case actionOverload = "action.overload"
    case actionMode = "action.mode"
    case modelTarget = "model.target"
    case modelMainActor = "model.main-actor"
    case modelState = "model.state"
    case modelProperty = "model.property"
    case modelArguments = "model.arguments"
    case modelMetatype = "model.metatype"
    case viewTarget = "view.target"
    case viewArguments = "view.arguments"
    case viewMetatype = "view.metatype"
    case pathTarget = "path.target"
    case pathConditionalCases = "path.conditional-cases"
    case pathOverload = "path.overload"
    case pathIdentity = "path.identity"
}

private struct SimpleDiagnostic: DiagnosticMessage {
    let kind: DiagnosticKind
    let message: String

    var severity: DiagnosticSeverity { .error }
    var diagnosticID: MessageID { MessageID(domain: "Dufap", id: kind.rawValue) }
}

extension MacroExpansionContext {
    func reportError(
        _ kind: DiagnosticKind, _ message: String, at node: some SyntaxProtocol, fixIts: [FixIt] = []
    ) {
        let detail = SimpleDiagnostic(kind: kind, message: message)
        diagnose(Diagnostic(node: node, message: detail, fixIts: fixIts))
    }
}

extension MemberBlockItemListSyntax {
    func instanceProperty(_ name: String) -> PatternBindingSyntax? {
        for member in self {
            guard let variable = member.decl.as(VariableDeclSyntax.self),
                !variable.modifiers.contains(where: { ["class", "static"].contains($0.name.text) })
            else { continue }
            for binding in variable.bindings {
                if binding.pattern.as(IdentifierPatternSyntax.self)?.identifier.text == name {
                    return binding
                }
            }
        }
        return nil
    }

    // An incomplete conditional may be inactive in a valid client build.
    func propertyInEveryBranch(_ name: String) -> IfConfigDeclSyntax? {
        for member in self {
            guard let block = member.decl.as(IfConfigDeclSyntax.self),
                block.clauses.last?.poundKeyword.text == "#else"
            else { continue }
            let alwaysDeclared = block.clauses.allSatisfy { clause in
                guard case .decls(let members) = clause.elements else { return false }
                return members.instanceProperty(name) != nil || members.propertyInEveryBranch(name) != nil
            }
            if alwaysDeclared { return block }
        }
        return nil
    }

    /// A macro sees every branch, not the compiler's active configuration.
    var conditionalCases: IfConfigDeclSyntax? {
        for member in self {
            guard let block = member.decl.as(IfConfigDeclSyntax.self) else { continue }
            for clause in block.clauses {
                guard case .decls(let members) = clause.elements else { continue }
                if members.contains(where: { $0.decl.is(EnumCaseDeclSyntax.self) })
                    || members.conditionalCases != nil
                {
                    return block
                }
            }
        }
        return nil
    }
}

extension DeclGroupSyntax {
    // Default MainActor isolation can otherwise affect macro-generated conformances.
    var explicitNonisolated: String {
        modifiers.contains { $0.name.text == "nonisolated" } ? "nonisolated " : ""
    }

    var declaredAliases: [String] {
        memberBlock.members.compactMap { $0.decl.as(TypeAliasDeclSyntax.self)?.name.text }
    }

    var witnessAccess: String {
        for modifier in modifiers {
            switch modifier.name.text {
            case "public", "open": return "public "
            case "package": return "package "
            default: continue
            }
        }
        return ""
    }
}

extension LabeledExprSyntax {
    var metatypeName: String? {
        guard let member = expression.as(MemberAccessExprSyntax.self),
            member.declName.baseName.text == "self"
        else { return nil }
        return member.base?.trimmedDescription
    }
}
