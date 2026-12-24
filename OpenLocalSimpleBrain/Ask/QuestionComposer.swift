import SwiftUI

/// The question field with its Search and Send buttons.
struct QuestionComposer: View {
    @Bindable var session: AskSession
    let prompt: LocalizedStringKey

    var body: some View {
        VStack(spacing: 6) {
            if session.isDraftTooLong {
                explanation("Shorten your question to continue.")
            }
            if let reason = session.unavailableReason {
                explanation(reason)
            }
            HStack(alignment: .bottom, spacing: 10) {
                TextField(prompt, text: $session.draft, axis: .vertical)
                    .lineLimit(1...5)
                    .onKeyPress(.return, phases: .down) { press in
                        // A hardware Return sends. Shift-Return adds a line.
                        guard !press.modifiers.contains(.shift) else { return .ignored }
                        session.ask()
                        return .handled
                    }
                    .accessibilityLabel("Question")
                    .padding(.horizontal, 16)
                    .padding(.vertical, 11)
                    .background(.fill.tertiary, in: .rect(cornerRadius: 22, style: .continuous))

                Button("Search Notes", systemImage: "magnifyingglass") { session.search() }
                    .font(.title2)
                    .frame(width: 44, height: 44)
                    .disabled(!session.canSearch)

                if session.isAnswering {
                    Button("Stop", systemImage: "stop.circle.fill") { session.stop() }
                        .font(.largeTitle)
                        .frame(width: 44, height: 44)
                } else {
                    Button("Send", systemImage: "arrow.up.circle.fill") { session.ask() }
                        .font(.largeTitle)
                        .frame(width: 44, height: 44)
                        .disabled(!session.canAsk)
                }
            }
            .labelStyle(.iconOnly)
        }
        .frame(maxWidth: 900)
        .padding(.horizontal)
        .padding(.vertical, 10)
        .frame(maxWidth: .infinity)
        .background(.bar)
    }

    private func explanation(_ text: String) -> some View {
        Text(text)
            .font(.footnote)
            .foregroundStyle(.secondary)
            .multilineTextAlignment(.center)
    }
}
