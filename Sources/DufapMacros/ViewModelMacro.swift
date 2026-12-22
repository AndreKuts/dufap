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

public enum ViewModelMacro: ExtensionMacro, MemberMacro, MemberAttributeMacro, PeerMacro {
    public static func expansion(
        of node: AttributeSyntax,
        providingPeersOf declaration: some DeclSyntaxProtocol,
        in context: some MacroExpansionContext
    ) throws -> [DeclSyntax] {
        // Resolve A outside the model, where the generated associated type cannot shadow it.
        guard let model = declaration.as(ClassDeclSyntax.self), actionType(node) == "A",
            !model.declaredAliases.contains("A")
        else { return [] }
        let fileScoped = model.modifiers.contains { ["private", "fileprivate"].contains($0.name.text) }
        let access = fileScoped ? "fileprivate " : model.witnessAccess
        return ["\(raw: access)typealias \(raw: model.name.text)DufapAction = A"]
    }

    public static func expansion(
        of node: AttributeSyntax,
        attachedTo declaration: some DeclGroupSyntax,
        providingExtensionsOf type: some TypeSyntaxProtocol,
        conformingTo protocols: [TypeSyntax],
        in context: some MacroExpansionContext
    ) throws -> [ExtensionDeclSyntax] {
        guard declaration.is(ClassDeclSyntax.self), actionType(node) != nil else { return [] }
        return [try ExtensionDeclSyntax("extension \(type.trimmed): ViewModelProtocol { }")]
    }

    public static func expansion(
        of node: AttributeSyntax,
        providingMembersOf declaration: some DeclGroupSyntax,
        conformingTo protocols: [TypeSyntax],
        in context: some MacroExpansionContext
    ) throws -> [DeclSyntax] {
        guard let model = declaration.as(ClassDeclSyntax.self) else {
            context.reportError(
                "Apply `@ViewModel` to a class annotated with `@MainActor`.", at: node)
            return []
        }
        guard let action = actionType(node, context: context) else { return [] }
        guard declaration.attributes.containsAttribute("MainActor") else {
            context.reportError("Add `@MainActor` to the class annotated with `@ViewModel`.", at: node)
            return []
        }
        guard declaration.memberBlock.members.contains(where: { isState($0.decl) }) else {
            context.reportError(
                "`@ViewModel` requires a stored state property. Declare `var state = MyState()`.", at: node)
            return []
        }

        let access = declaration.witnessAccess
        var members: [DeclSyntax] = []
        if !declaration.declaredAliases.contains("A") {
            let name = action == "A" ? model.name.text + "DufapAction" : action
            members.append("\(raw: access)typealias A = \(raw: name)")
        }
        return members + [
            "\(raw: access)let bag = CancellableBag()",
            "\(raw: access)var statePublisher: Published<S>.Publisher { $state }",
        ]
    }

    public static func expansion(
        of node: AttributeSyntax,
        attachedTo declaration: some DeclGroupSyntax,
        providingAttributesFor member: some DeclSyntaxProtocol,
        in context: some MacroExpansionContext
    ) throws -> [AttributeSyntax] {
        guard isState(member), declaration.is(ClassDeclSyntax.self), actionType(node) != nil,
            member.as(VariableDeclSyntax.self)?.attributes.containsAttribute("Published") == false
        else { return [] }
        return ["@Published"]
    }

    private static func isState(_ member: some DeclSyntaxProtocol) -> Bool {
        guard let variable = member.as(VariableDeclSyntax.self),
            variable.bindingSpecifier.text == "var", variable.bindings.count == 1,
            !variable.modifiers.contains(where: { ["class", "static"].contains($0.name.text) }),
            let binding = variable.bindings.first, binding.pattern.trimmedDescription == "state"
        else { return false }
        guard let block = binding.accessorBlock else { return true }
        return block.accessors.as(AccessorDeclListSyntax.self)?.allSatisfy {
            ["willSet", "didSet"].contains($0.accessorSpecifier.text)
        } == true
    }

    private static func actionType(
        _ node: AttributeSyntax, context: (any MacroExpansionContext)? = nil
    ) -> String? {
        guard let args = node.arguments?.as(LabeledExprListSyntax.self), args.count == 1,
            let argument = args.first, argument.label?.text == "action"
        else {
            context?.reportError(
                "`@ViewModel` requires an action type. Use `@ViewModel(action: MyAction.self)`.", at: node)
            return nil
        }
        guard let name = argument.metatypeName else {
            context?.reportError(
                "`@ViewModel` action argument must use `.self`. Use `@ViewModel(action: MyAction.self)`.",
                at: argument)
            return nil
        }
        return name
    }
}

private extension AttributeListSyntax {
    func containsAttribute(_ name: String) -> Bool {
        contains {
            $0.as(AttributeSyntax.self)?.attributeName.lastToken(viewMode: .sourceAccurate)?.text == name
        }
    }
}
