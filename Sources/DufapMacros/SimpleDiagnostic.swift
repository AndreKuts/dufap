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

private struct SimpleDiagnostic: DiagnosticMessage {
    let message: String

    var severity: DiagnosticSeverity { .error }
    var diagnosticID: MessageID { MessageID(domain: "Dufap", id: message) }
}

extension MacroExpansionContext {
    func reportError(_ message: String, at node: some SyntaxProtocol) {
        diagnose(Diagnostic(node: node, message: SimpleDiagnostic(message: message)))
    }
}

extension MemberBlockItemListSyntax {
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
