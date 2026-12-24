import SwiftUI

/// Asks for the name of a new tag, or a new name for an existing one.
enum TagNamePrompt {
    case create
    case rename(JournalTag)
}

extension View {
    /// Shows the prompt while it has a value, applies the name, and passes on the resulting tag.
    func tagNamePrompt(
        _ prompt: Binding<TagNamePrompt?>, onSave: @escaping (JournalTag) -> Void = { _ in }
    ) -> some View {
        modifier(TagNamePromptModifier(prompt: prompt, onSave: onSave))
    }
}

private struct TagNamePromptModifier: ViewModifier {
    @Environment(AppModel.self) private var app
    @Binding var prompt: TagNamePrompt?
    let onSave: (JournalTag) -> Void
    @State private var name = ""
    @State private var problem: String?

    private var isRenaming: Bool {
        if case .rename = prompt { true } else { false }
    }

    func body(content: Content) -> some View {
        content
            .onChange(of: prompt != nil) { _, isPresented in
                guard isPresented else { return }
                if case .rename(let tag) = prompt { name = tag.name } else { name = "" }
            }
            .alert(
                isRenaming ? "Rename Tag" : "New Tag", isPresented: .presence(of: $prompt), presenting: prompt
            ) { prompt in
                TextField("Tag name", text: $name)
                Button("Cancel", role: .cancel) {}
                // SwiftUI can keep an alert button's first closure, so read the name when it is tapped.
                Button(isRenaming ? "Rename" : "Create") { submit(prompt, name: name) }
                    .disabled(name.isBlank)
            }
            .problemAlert("Couldn’t Save Tag", message: $problem)
    }

    private func submit(_ prompt: TagNamePrompt, name: String) {
        Task {
            do {
                switch prompt {
                case .create: onSave(try await app.library.createTag(named: name))
                case .rename(let tag): try await app.library.rename(tag, to: name)
                }
            } catch StorageError.duplicateTag {
                problem = "A tag with that name already exists."
            } catch StorageError.invalidName {
                problem = "Use a shorter name."
            } catch {
                problem = "Try again."
            }
        }
    }
}
