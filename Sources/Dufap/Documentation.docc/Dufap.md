# ``Dufap``

Dufap is a lightweight macro-powered View-Action-State architecture for SwiftUI.

Views send typed actions to a view model on the main actor. The view model owns state, and the wrapper forwards changes to SwiftUI.

## Topics

### Getting Started

- <doc:Architecture>
- <doc:Macros>
- <doc:Runtime>

### Core Types

- ``AnyViewModel``
- ``ViewModelProtocol``
- ``ActionProtocol``
- ``StateProtocol``

### Plugins and Testing

- ``ActionPlugin``
- ``ActionTracer``
- ``CancellableBag``
- ``ViewModelTester``
