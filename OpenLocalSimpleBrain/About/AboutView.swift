import SwiftUI

/// What the app is, how it treats the user's notes, and where to get help.
struct AboutView: View {
    private static let repository = URL(string: "https://github.com/chandanbsd/OpenLocalSimpleBrain")!

    private var version: String {
        let info = Bundle.main.infoDictionary
        let version = info?["CFBundleShortVersionString"] as? String ?? ""
        let build = info?["CFBundleVersion"] as? String ?? ""
        return "\(version) (\(build))"
    }

    var body: some View {
        List {
            Section {
                VStack(alignment: .leading, spacing: 6) {
                    Text(AppModel.name)
                        .font(.title2.weight(.bold))
                    Text("Write anything down, then ask about it later. Your notes stay on this iPad.")
                        .foregroundStyle(.secondary)
                }
                .padding(.vertical, 6)
                LabeledContent("Version", value: version)
            }
            Section("Privacy Policy") {
                ForEach(PrivacyPolicy.sections, id: \.title) { section in
                    VStack(alignment: .leading, spacing: 4) {
                        Text(section.title).font(.headline)
                        Text(section.text).foregroundStyle(.secondary)
                    }
                    .padding(.vertical, 4)
                }
            }
            Section {
                Link(destination: Self.repository) {
                    Label("Source Code", systemImage: "chevron.left.forwardslash.chevron.right")
                }
                Link(destination: Self.repository.appending(path: "issues")) {
                    Label("Help and Feedback", systemImage: "questionmark.bubble")
                }
            } footer: {
                Text("Free and open source under the MIT License. These links open in your browser.")
            }
        }
        .textSelection(.enabled)
        .navigationTitle("About")
    }
}

/// The privacy policy. `PRIVACY.md` publishes the same text, so change both together.
enum PrivacyPolicy {
    static let sections: [(title: String, text: String)] = [
        (
            "No data collection",
            "The developer receives nothing from this app. It has no accounts, analytics, advertising or tracking."
        ),
        (
            "Your notes stay on this iPad",
            "Notes, tags, channels and Ask history are stored on this iPad, protected by iPadOS while it is locked. They are left out of iCloud and computer backups, so export an archive if you want a copy."
        ),
        (
            "Answers",
            "By default, questions are answered by Apple’s model on this iPad. If you set up a custom endpoint and approve it, each question you ask, passages from related notes and recent answers in that channel are sent to the address you entered. Its operator decides how that data is used. You can switch back or forget the endpoint at any time."
        ),
        (
            "Search model",
            "If you choose to download Apple’s search model, iPadOS fetches it from Apple. No notes are sent."
        ),
        (
            "Archives",
            "An exported archive is not encrypted. It is saved only where you choose, and anyone who can open that place can read it."
        ),
        (
            "Deleting your data",
            "Deleting a note removes its text and search data. Saved answers can still quote it until you clear that conversation. Deleting the app removes the whole journal. Forget a saved endpoint first, because iPadOS can keep its settings in Keychain."
        )
    ]
}
