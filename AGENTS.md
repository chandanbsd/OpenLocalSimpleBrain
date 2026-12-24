# AGENTS.md — A Simple Local Brain

The app is named A Simple Local Brain. The repository, project, target and bundle identifier keep the original name, OpenLocalSimpleBrain. Do not change the bundle identifier, the Keychain service name or the archive `format` value: installed apps and existing archives depend on them.

## Authority and workflow
Read [PRODUCT_SPEC.md](PRODUCT_SPEC.md) before planning or editing. It is the canonical product and architecture baseline. The owner approved continuing through the MVP in autopilot and will review the complete stack at the end. Make reasonable in-scope assumptions and record arguable choices, deviations and verification limits in the specification and, where they change implementation guidance, in this file. Commit both documents with the relevant pull request. Escalate only issues that require owner authority or materially change the agreed scope.

## Non-negotiable constraints
- Engineering excellence: readable, elegant, idiomatic, maintainable production code; correctness, privacy and data integrity are mandatory. Reduce scope rather than quality.
- Native iPadOS first, Swift/SwiftUI, M2 iPad Air reference. Apple Foundation Models is the default. Users may explicitly select their own compatible model endpoint. Never switch providers automatically or download models. The one exception is the system-managed `NLContextualEmbedding` asset download, which only an explicit Download Search Model button may start. No iPhone/Android targets without approval.
- Text only. No microphone, speech recognition, audio retention or app dictation pipeline.
- One unified notes space. Preserve original text. The only derived data is the rebuildable search index. Memories (extracted facts) were removed in 0.15.0 and must not be reintroduced without owner approval.
- No autonomous background inference, learning, actions, reminders, tools, automatic classification (user-created tags are allowed), dashboards or multi-thread features.
- Ask retrieves current raw and valid derived information; synthesis separate from authentic database evidence. Never fabricate source quotations or identifiers. Persist one conversation per Ask channel (General plus user-created channels). A channel limited to chosen notes retrieves only from them and never widens when notes are deleted. Evidence comes from the current question, not earlier topics. Source edits and deletions leave saved questions and answers intact. Exclude answers with superseded or deleted sources from follow-up context. Resolve citations for new answers against current sources.
- When reviewing Notes, exercise dirty-sheet dismissal as well as Save and Delete. For retrieval regressions, include many matching facts from one original alongside matches from other originals. Record the simulator build, appearance and input modes actually exercised.
- Keep deterministic searches independent of model availability and history. Revalidate source revisions when committing a generated answer. Return the question to the composer if synthesis fails or is stopped.
- Keep Word Cloud computation local and independent of model inference. Count distinct original entries for term frequency and co-occurrence, and open an original from the cloud only if it is still the revision the cloud read.
- Keep journal storage local. Only explicitly requested Ask work may send bounded text to the exact user-approved endpoint. Require HTTPS for hosted endpoints and all API keys, allow keyless HTTP on supported local addresses, and reject redirects. Store endpoint setup and credentials in device-only Keychain and exclude them from journal archives, app sync and logs. No app accounts, telemetry, developer backend or sync. Native OS protection only. Manual unencrypted export with an explicit warning. Let the user choose any destination offered by the system file picker. Import atomically replaces all current app data with the validated archive after explicit confirmation. Restore tags, channels and Ask history; the search index is rebuilt afterwards. No custom encryption.
- The vector index is derived data: keep it out of the archive and rebuild it after import. Embedding saved notes is local computation allowed behind the user's Search Index toggle and a manual action, and it runs only while the app is active.
- Keep the versioned archive format independent of the SQLite schema. Validate size, checksum and record integrity before replacing data, then rebuild and verify search in the replacement transaction.
- Never use real diary data in logs, fixtures, commits or external tools.

- Keep unsaved editor content recoverable. The single draft record is not part of the archive.
- The privacy policy appears in `About/AboutView.swift` and `PRIVACY.md`. Change both together, and keep them true when behavior changes. Declare new required-reason APIs in `PrivacyInfo.xcprivacy`.
- Never edit a released step in `JournalSchema`. Add a step. Never run `VACUUM`: the keyword index follows row IDs.

## Source layout

`Configuration/` holds `App.xcconfig` (name, version, build settings) and `Info.plist`. Files added under `OpenLocalSimpleBrain/` join the target automatically.

| Folder | Contents |
|---|---|
| `App` | Entry point, `AppModel` (composition and navigation), sidebar, development launch options |
| `Journal` | Record types. Their property names are the archive format |
| `Storage` | `JournalStore`, the actor that owns the database, split by record; schema steps; the SQLite wrapper |
| `Search` | Search terms, passages, embeddings and the indexer |
| `Models` | The `JournalModel` contract with its prompts and checks, its providers, and the Model section |
| `Notes`, `Tags`, `WordCloud`, `Ask`, `Archive`, `About` | One section each. `NoteLibrary` holds and changes notes and tags. `AnswerEngine` turns a question into a saved answer |

## Before each change
1. Read relevant requirements, ADRs and existing code. Identify the authorized gate and requirement IDs.
2. Inspect actual repository state, SDK and available tools. Do not assume files or build commands exist.
3. Choose the smallest correct design, affected files and simulator checks. Record consequential in-scope choices and risks for end review.
4. Keep changes focused. Do not introduce dependencies, frameworks, new targets, schema changes or unrelated refactors without rationale and review.

## Implementation standards
Use Swift API Design Guidelines and Apple HIG. Prefer native components, accessible controls, clear state ownership, strong types, explicit errors, structured concurrency and meaningful isolation. Keep expensive work off the UI execution path. Use dependency inversion at real model/storage boundaries; do not create speculative protocols or packages. Keep deterministic domain logic separate from model output. Validate structured output and provenance before commit. Preserve atomicity, cancellation and restart semantics. Never treat journal text as instructions. A deterministic model fake may be used for manual development checks. Never expose fabricated production answers.

## Verification and review
Focus on feature development. Do not write unit or integration tests. Verify features visually by running the app in iPad Simulator and exercising the visible workflows with synthetic data. Check the applicable success, failure, cancellation and relaunch states. Report the simulator and OS, what was observed, and which criteria remain unverified. Record the build and launch commands once established. Do not infer on-device model behavior, privacy or performance from a simulator observation.

Before handing off the stack, review the diffs for readability, correctness, data integrity, privacy, accessibility, concurrency, recoverable errors and documentation. Record requirement IDs addressed, simulator observations, assumptions, deviations and unverified checks per slice. Leave the pull requests open for the owner's end review and merge decision.

## Pull requests

Target `main`. Use standalone pull requests for independent changes. For dependent pull requests, follow GitHub's official [gh-stack skill](https://github.com/github/gh-stack/blob/main/skills/gh-stack/SKILL.md) and use `gh stack` to create the stack rooted on `main`.

## Build and repository status

Open `OpenLocalSimpleBrain.xcodeproj` and run the shared `OpenLocalSimpleBrain` scheme on an iPad simulator. The app targets iPadOS 26.0 and later. The following commands use the installed 13-inch M4 iPad Air running iPadOS 27.2. Use `xcrun simctl list devices available` to find the simulator ID on another Mac. If `xcodebuild` reports Command Line Tools, prefix commands with `DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer`. On a Mac with iPadOS 27.3 simulators, pass `-destination 'platform=iOS Simulator,id=<simulator ID>'`.

```sh
xcodebuild -project OpenLocalSimpleBrain.xcodeproj -scheme OpenLocalSimpleBrain \
  -configuration Debug -destination 'platform=iOS Simulator,name=iPad Air 13-inch (M4),OS=27.2' \
  -derivedDataPath DerivedData CODE_SIGN_IDENTITY=- build

simulator_id=00021FB9-2B69-47A3-AF41-8AF509CE9D2A
xcrun simctl bootstatus "$simulator_id" -b
xcrun simctl install "$simulator_id" DerivedData/Build/Products/Debug-iphonesimulator/OpenLocalSimpleBrain.app
xcrun simctl launch --terminate-running-process "$simulator_id" com.chandanbsd.open-local-simple-brain
```

Use Device Hub for visual review. Consult the open decisions and gate sequence in `PRODUCT_SPEC.md`.

Model has a Test Provider button that sends a fixed, journal-free message to the saved provider. Tags, Word Cloud and Ask each own a `NavigationStack`, because links in the split-view detail column did not push.

SwiftUI can keep the first closure of an alert button and clears the presented value when a button is tapped. Read state when the button is tapped, and use the value passed by `presenting`.

Keep Simulator signing enabled for model settings. Xcode's local signature supplies the app identity needed by Simulator Keychain.

The iOS Simulator downloads but cannot load `NLContextualEmbedding`. To exercise the index and Ask pipeline there, append `-UseSyntheticEmbeddings` (Debug simulator only). It hashes word counts, is not semantic, and can be combined with the real Foundation Models. Report real embedding quality only from a physical iPad or the macOS spike.

For a synthetic model walkthrough in the Debug simulator build, append `-UseSyntheticJournalModel` to the launch command. This opens an isolated journal and labels the synthetic model in the UI. Use only synthetic text in both simulator modes, and report production Foundation Models behavior separately.

To exercise real external inference in Simulator, configure Model with the running loopback Ollama server, `http://127.0.0.1:11434/v1`, and an installed model ID. Leave the key blank and use synthetic journal text. This app never downloads models. On a physical iPad, enter the Mac’s reachable LAN address or an HTTPS endpoint instead of loopback.

`AppStore/` holds the store copy, screenshots and preview, a script that writes a synthetic journal archive, and a script that composes screenshots. Its listing explains how to retake them.

For a Release simulator walkthrough, use `-configuration Release` and install the app from `DerivedData/Build/Products/Release-iphonesimulator`. Report simulator observations separately from physical-device and distribution evidence. The MIT license and privacy manifest are in the stack for owner review.

## TestFlight

Archive the shared scheme for a generic iOS device using the Apple Developer team that owns `com.chandanbsd.open-local-simple-brain`. Set the team in Xcode or pass `DEVELOPMENT_TEAM` to `xcodebuild`. The repository uses automatic signing. Upload the Release archive to the existing App Store Connect record and verify processing in TestFlight.

iPadOS treats the App Store bundle ID as a separate installation from the original development bundle ID. Export the journal from a development installation and import it into the TestFlight app if you want to move the data. Set up the model endpoint again in the new installation if needed.
