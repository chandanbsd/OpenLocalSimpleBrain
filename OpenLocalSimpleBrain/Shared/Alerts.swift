import SwiftUI

extension Binding where Value == Bool {
    /// True while `item` has a value. Setting false clears it.
    static func presence<Item: Sendable>(of item: Binding<Item?>) -> Self {
        Binding { item.wrappedValue != nil } set: { if !$0 { item.wrappedValue = nil } }
    }
}

extension View {
    /// An alert that explains why something failed and offers nothing but OK.
    func problemAlert(_ title: LocalizedStringKey, message: Binding<String?>) -> some View {
        alert(title, isPresented: .presence(of: message), presenting: message.wrappedValue) { _ in
            Button("OK", role: .cancel) {}
        } message: { text in
            Text(text)
        }
    }
}
