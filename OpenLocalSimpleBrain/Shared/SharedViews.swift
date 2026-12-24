import SwiftUI

/// The round button that starts something new, floating over the bottom corner of a list.
struct FloatingButton: View {
    let title: LocalizedStringKey
    let systemImage: String
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Label(title, systemImage: systemImage)
                .labelStyle(.iconOnly)
                .font(.title2.weight(.semibold))
                .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
                .frame(width: 44, height: 44)
        }
        .buttonStyle(.glassProminent)
        .buttonBorderShape(.circle)
        .hoverEffect()
        .padding(24)
    }
}

extension View {
    /// Places a floating button over a list and leaves room for it below the last row.
    func floatingButton(
        _ title: LocalizedStringKey, systemImage: String, action: @escaping () -> Void
    ) -> some View {
        safeAreaPadding(.bottom, 88)
            .overlay(alignment: .bottomTrailing) {
                FloatingButton(title: title, systemImage: systemImage, action: action)
            }
    }
}

/// Shown when data could not be read, with a way to try again.
struct LoadFailureView: View {
    let title: LocalizedStringKey
    let retry: () async -> Void

    var body: some View {
        ContentUnavailableView {
            Label(title, systemImage: "exclamationmark.triangle")
        } actions: {
            Button("Try Again") { Task { await retry() } }
        }
    }
}

/// A note in a compact list: its headline and date.
struct NoteSummary: View {
    let note: JournalEntry

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(note.headline)
                .lineLimit(2)
                .multilineTextAlignment(.leading)
            Text(note.createdAt, format: .dateTime.month().day().year())
                .font(.caption)
                .foregroundStyle(.secondary)
        }
        .foregroundStyle(.primary)
        .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
        .contentShape(.rect)
    }
}
