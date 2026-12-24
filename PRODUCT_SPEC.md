# A Simple Local Brain
## Product vision, MVP requirements & technical architecture

**Version:** 0.16.0 · **Date:** 2026-12-23 · **Status:** Launch candidate, app version 1.0.0

**Audience:** Project owner, human contributors and Codex. **Canonical source:** this Markdown document. Companion: [AGENTS.md](AGENTS.md).

This document consolidates the discovery discussions. Use visual iPad Simulator verification during feature development and track reference-device evidence separately. The owner authorized continuing through the MVP in autopilot, documenting assumptions and deviations in the relevant stacked pull requests and deferring owner review to the complete stack.

> **Update 0.16.0 — launch audit (ADRs 034–040).** The app is named A Simple Local Brain. The repository, project and bundle identifier keep the original name. The source was reorganized around one app model and one note library, notes gained search and draft recovery, titles became searchable, and the app carries its privacy policy. Older passages that conflict with this update are design history.

> **Update 0.15.0 — memories removed (ADR 033).** The app no longer extracts, stores or shows derived memories, and the Memory section and processing checkpoints are gone. Ask finds notes with keyword and on-device vector search and cites the notes' own text. Sections and requirements below that describe consolidation, the Memory view, derived memories or processing state are kept as design history and are superseded unless they are marked current.

## 1. Executive summary

Build an exceptionally well-engineered, private personal memory engine for iPad. The user enters arbitrary text, saves it locally, organizes it with optional titles and tags, and asks questions over their accumulated information. Answers distinguish generated synthesis from authentic original evidence. The product is free, open source and noncommercial. It solves the owner's own problem, not a market opportunity.

**The MVP:** Tell it anything. Let it remember. Ask it later. See what it knows and why.

```mermaid
flowchart LR
 A[Enter text] --> B[Persist original]
  B --> C[Index on device]
 C --> E[Retrieve relevant evidence]
 B --> E
 E --> F[On-device synthesis]
 F --> G[Answer and original sources]
```

## 2. Engineering constitution

Engineering excellence is a governing constraint, not a cleanup phase. Readable, maintainable, elegant, idiomatic production code and native Apple UX take precedence over feature breadth, AI sophistication and delivery speed. Privacy, correctness and data integrity are non-negotiable alongside engineering quality. Prefer the simplest correct implementation; avoid both expedient hacks and speculative abstractions.

```mermaid
flowchart TD
 A[Privacy, correctness, data integrity] --> B[Engineering excellence]
 B --> C[Native UX and accessibility]
 C --> D[Measured performance and efficiency]
 D --> E[AI quality]
 E --> F[Feature breadth and delivery speed]
```

The ordering is a proposed review aid, not permission to compromise any required guarantee. Reduce scope before reducing quality. Apply Swift API design guidelines, Apple Human Interface Guidelines, structured concurrency, clear ownership, explicit error handling, visual simulator verification and minimal dependencies. Use abstractions at real boundaries, not around every function. No architecture framework is mandated. AI-generated code receives the same scrutiny as human code. Human review is mandatory before acceptance.

## 3. Product discovery and lifecycle

| Stage | Deliverable | Current state |
|---|---|---|
| Ideation | Personal problem and product hypothesis | Established |
| Discovery | Scope, constraints, alternatives | Baseline captured here |
| Requirements | Testable functional and quality requirements | Draft in this document |
| UX design | Native workflows, accessible prototypes | Conceptual only |
| Architecture | Boundaries, contracts, ADRs | Proposed design here |
| Feasibility | Simulator launch and platform probes | Initial results recorded under G1 |
| Planning | Approved vertical slices and backlog | Proposed gates below |
| Implementation | Stacked feature pull requests | G2–G7 delivered for end review |
| Validation | Visual iPad Simulator verification | Slice observations recorded in §17 |
| Release | Open-source repository and free App Store build | TestFlight build uploaded. App Store release awaits owner review and device evidence |
| Maintenance | Reviewed fixes and evidence-driven improvements | Deferred |

```mermaid
flowchart TD
 V[Vision] --> R[Requirements and acceptance criteria]
 R --> U[UX and architecture]
 U --> H{Human approves baseline?}
 H -->|No| R
 H -->|Yes| P[Simulator-first feasibility]
 P --> I[Small implementation slice]
 I --> T[Visual simulator verification and documentation]
 T --> N{MVP stack ready?}
 N -->|No| I
 N -->|Yes| Q[Owner reviews the complete stack]
```

A PRD describes what and why; an SRS makes requirements testable; high-level design defines system boundaries; low-level design specifies implementation details; ADRs record decisions and rationale; a backlog breaks approved work into slices. This master document combines the early versions of these artifacts. Split out detailed designs only when justified; link them back to requirement IDs. Do not create parallel conflicting specifications.

## 4. Product motivation and ecosystem

The original inspiration was a Hermes-like personal agent with accumulating knowledge and eventual self-improvement. Discovery narrowed this to retrieval and synthesis, not agent autonomy. The owner wants a frictionless personal thought dump without scheduled routines or categorization. The product has no monetization, advertising, subscriptions, account system, telemetry or backend.

Earlier competitor discovery identified diary/memory products including DayTape, AllYourMemory, Memex AI Journal, Memora, Thinkdown, Day One and local-model tools such as PocketPal AI. The useful lesson is that capture, recall and local inference are not unique; focus on the owner's workflow, transparent evidence, privacy and engineering quality rather than differentiation. Earlier findings were based on public descriptions, not hands-on tests or network audits; current features, pricing and availability are not independently reverified here. No competitive feature parity requirement exists.

## 5. Scope and non-goals

| Included in MVP | Explicitly excluded |
|---|---|
| Native iPadOS, Swift/SwiftUI | iPhone, Android, cross-platform UI |
| Text notes (optional title, optional user-assigned tag) through system keyboard | App audio recording, transcription, microphone permissions |
| One unified capture and memory space, with user-created tags as labels | Threads, projects, isolation, automatic topic classification |
| Durable original text with a derived, rebuildable search index | Learning preferences, skills, model training |
| Explicit cancellable consolidation | Autonomous or scheduled background inference |
| Open the original note behind every answer | Extracted or editable derived memories, mandatory approvals |
| Edit/delete original entries; offer reprocessing | Task management, reminders, actions, tools |
| Retrieve processed and unprocessed information | Time-of-day workflows, dashboards |
| Generated synthesis and original evidence | Automatic provider fallback, sync, backend, analytics |
| Apple Foundation Models or a user-configured model endpoint | App-managed model downloads, autonomous agents, model tool execution |
| Manual unencrypted export and full replacement import | Custom encryption, automatic backup service |
| Persistent Ask history and contextual follow-ups | Multiple Ask threads |

No placeholders for excluded features. Deferred ideas are not roadmap commitments. A single memory space does not mean an unbounded LLM session. The user accepts lack of project isolation for MVP. The app accepts only text; system keyboard dictation is outside its speech-processing responsibility.

## 6. Platform and reference hardware

Accepted: native iPad-first, M2 13-inch iPad Air as the reference device, Apple Foundation Models as the default production provider, with an explicit user-configured endpoint as an alternative. iPhone 14 lacks Apple Intelligence eligibility; no independent runtime to accommodate it. iPhone and Android are deferred, not universal targets. Build and launch on an available iPad simulator and exercise feature workflows visually. Track Apple Intelligence availability, model assets and actual model behavior on the M2 iPad Air as reference-device questions. Foundation Models requires the iPadOS 26 generation or later. Confirm the app deployment target and SDK during project setup. The app never switches providers automatically. Model unavailable must not prevent text capture, inspection, editing, export or deterministic search.

Native modular design preserves understandable contracts, not speculative cross-platform code. A future native implementation may share data format, semantics, prompts and evaluation fixtures rather than source code. Use a development-only deterministic model fake; never expose fabricated AI answers as production results.

## 7. UX and interaction design

Notes holds the original entries, Tags groups them by user-created labels, Word Cloud explores words across notes, and Ask holds conversations in channels with their evidence. The native sidebar lists these destinations in that order, plus Data for archives and Model for provider settings.

Notes lists saved notes (title or opening text, a preview, date and tag). A search field filters by words in titles and text, and a filter menu narrows the list to one tag or to untagged notes. Swiping or holding a note offers Ask and Delete. A floating pencil button at the bottom right opens a full-screen editor with an optional title, an optional tag menu and a text area with room for long notes. A note needs a title or some text. Tapping a saved note opens the same full-screen editor, with confirmed deletion. Cancel on a modified editor asks before discarding. Every section opens notes in this same editor, over whatever is on screen, so closing it returns to where the user was. A tag can be created from the editor. If the app closes with unsaved content, the next launch reopens the editor with it.

Ask lists a built-in General channel, which asks across every note, and the user's own channels. A new channel has a name and, optionally, a chosen set of notes. A channel limited to chosen notes only ever retrieves from them, and it still offers those notes to the model when no question word matches. If every chosen note is later deleted the channel says so and asks the user to choose notes. It never widens to all notes. A conversation reads like a chat. Questions sit on the right and answers on the left. Each answer has a Sources accordion. Expanded, it shows the saved excerpt of every note that supported the answer, with an Open Note action that opens the note over the conversation. A source whose note was edited after the answer says so, and a deleted note says it was deleted. Search remains a model-free button in the composer, and its results appear as a left-hand message. Each saved note has an Ask button in its editor that creates a new channel limited to that note and opens it. Channels can be renamed, re-scoped and deleted, and deleting a channel deletes its conversation but not its notes. Any conversation, General included, can be cleared after confirmation. Sending empties the composer. If the question fails or is stopped, its text returns to the composer.

Ask finds notes in three steps. Keyword search and similarity search over an on-device vector index each rank the notes, and the two rankings are merged into up to ten candidates. The model then picks which candidates actually help, and answers from only those, citing verbatim passages. Short candidate lists are filled with recent notes, or the chosen notes of a limited channel, so the model can judge them. If the model picks none, the reply says no note answers the question and cites nothing. Model > Search Index shows whether Apple's search model is available, offers an explicit download button, shows how many notes are indexed, and has a toggle for indexing notes after they are saved plus a manual Index Notes Now button.

Tags lets the user create tags (names are unique ignoring case and diacritics, up to 64 bytes) and shows each tag with its note count. A tag opens the notes using it. Tags can be renamed. Deleting a tag, after confirmation, leaves its notes untagged. Tags are labels the user assigns. The app never assigns or infers them.

Word Cloud is its own sidebar destination and shows native SwiftUI word controls in centred rows, in alphabetical order, sized by entry frequency. Titles count as part of a note. Once enough words recur, words found in only one note are left out. Selecting a word shows related words ranked by how many entries contain both terms, and the original entries containing the selected word. A related word opens its own connections. A note opens in the editor if it is still the revision the cloud read. The cloud is computed locally when opened, using up to the last 500 entries and up to 12,000 characters and 256 candidate terms per entry. It filters common English filler words and numeric-only tokens. These relationships reflect co-occurrence, and languages without whitespace boundaries need further evaluation. The cloud works before memory extraction and requires no model, network, archive or schema changes.

```mermaid
flowchart LR
 subgraph Capture
 A[Text editor] --> B[Save]
 B --> C[Chronological entries]
 C --> D[Edit or delete]
 end
 subgraph Ask
 I[Question] --> J[Synthesis]
 J --> K[Original evidence]
 K --> L[Open source entry]
 end
 C --> I
```

Illustrative iPad wireframe (not final UI):

```text
┌──────────────────┬──────────────────────────────────────────────────┐
│ Capture          │ Capture                                          │
│ Memory           │ ┌──────────────────────────────────────────────┐ │
│ Ask              │ │ Write anything…                              │ │
│                  │ └──────────────────────────────────────────────┘ │
│                  │                                           Save   │
│                  │ Recent entries                                   │
│                  │ Nov 27  •  Original text…                        │
│                  │ Nov 26  •  Original text…                        │
└──────────────────┴──────────────────────────────────────────────────┘
```

Ask view uses one persistent conversation per channel, as described above.

## 8. Workflows and state transitions

### Capture

```mermaid
sequenceDiagram
 actor U as User
 participant UI as Capture UI
 participant S as Entry store
 U->>UI: Submit text
 UI->>S: Save original and metadata transactionally
 S-->>UI: Commit success
 UI-->>U: Show saved entry and pending state
 Note over UI,S: No inference on capture
```

Save acknowledgment follows durable commit. Preserve accepted text exactly. A note needs a non-blank title or at least one non-whitespace character of text. Failed saves keep the full-screen editor open with the draft for retry. While the editor is open, unsaved content is written to a single draft record a second after typing pauses and when the app stops being active. Saving clears it in the same transaction, and discarding deletes it. Capture timestamp and time zone support later local analysis without analytics instrumentation.

### Search index

The app keeps a derived vector index of the notes, built on device with Apple's contextual embedding. With the Index notes after saving toggle on, a changed note is indexed shortly after it is saved while the app is active. The Index Notes Now button does the same work on demand, and an import triggers a rebuild. Indexing never sends text anywhere, can be stopped, and pauses when the app becomes inactive or the iPad is hot. A question keeps running while the app is inactive, because a system alert such as the local network prompt also makes it inactive, and stops in the background. A note's vectors are valid only while its revision and update time are unchanged, so an edited note is not matched by vector until it is indexed again. Keyword search always sees current text immediately.

### Editing and deletion

Users can edit or delete notes. A text edit increments the revision. A title or tag edit does not. Deleting a note removes its vectors and its place in any channel scope through SQLite foreign keys. Saved Ask history survives source edits and deletions. Citations to a superseded revision keep their saved excerpt, say the note changed or was deleted, and are excluded from follow-up context.

### Ask

```mermaid
sequenceDiagram
 actor U as User
 participant R as Retrieval
 participant D as Local stores
 participant M as On-device model
 U->>R: Question
 R->>D: Search current notes by keyword and by vector
 D-->>R: Ranked candidates and source IDs
 R->>M: Bounded context and question
 M-->>R: Synthesis and referenced IDs
 R->>D: Resolve and validate original evidence
 D-->>R: Authentic current source text
 R-->>U: Synthesis then original evidence
```

Retrieve from the current notes. Never require indexing to find recently saved text. Use a bounded context budget; do not send the entire journal. Distinguish intent, preference, observation and confirmed event. If evidence is absent or conflicting, state uncertainty rather than invent facts. Original evidence comes from database records, not model-generated quotations. Validate IDs against supplied candidates and current revisions. This guarantees authentic displayed text, not the correctness of the model's interpretation. Treat journal content as data, not executable instructions. No tools or actions.

Persist completed questions and answers across launches in one Ask conversation. Preserve previously saved questions, answers and citation references when a source is edited or deleted. Mark citations whose revisions no longer exist as unavailable. Follow-ups use at most two eligible previous turns drawn from the latest five, with shortened text. A previous answer is eligible only if all cited revisions still exist. Each new answer retrieves current evidence and validates every source revision again before save. Failed or cancelled attempts leave the draft for retry. Keyword search is available independently of model availability and does not add to the Ask history.

## 9. High-level architecture

```mermaid
flowchart TD
 subgraph UI[Native SwiftUI presentation]
 C[Capture]
 M[Memory]
 A[Ask]
 X[Data management]
 end
 subgraph App[Application use cases]
 CE[Capture and edit]
 ME[Consolidation coordinator]
 RE[Retrieval and synthesis]
 IE[Import and export]
 end
 C --> CE
 M --> ME
 A --> RE
 X --> IE
 CE --> D[Domain models and contracts]
 ME --> D
 RE --> D
 IE --> D
 subgraph Infra[Native infrastructure adapters]
 DB[SQLite persistence and search]
 FM[Apple Foundation Models]
 FS[Protected local files]
 RS[Lifecycle and resource monitoring]
 end
 DB -. implements .-> D
 FM -. implements .-> D
 FS -. implements .-> D
 RS -. implements .-> D
```

Proposed boundaries: presentation owns view state; use cases coordinate transactions and operations; domain defines invariants and contracts; adapters implement storage/model/files/resource capabilities. Composition root wires dependencies. No generic agent framework, local HTTP server, embedded Python/JS, tool runtime or skill engine. Swift actors and structured concurrency where ownership demands them; avoid blocking main actor with database work or inference preparation. Keep modules as folders/types initially unless a real package boundary is justified.

```mermaid
flowchart TD
 E[Extraction and synthesis use cases] --> P[LanguageModel contract]
 F[Apple Foundation Models adapter] -. conforms .-> P
 T[Deterministic test fake] -. conforms .-> P
```

Proposed stack: Swift, SwiftUI, Foundation Models, SQLite with FTS5 if supported, native file APIs and resource monitoring. GRDB versus direct SQLite is an open dependency decision; evaluate migration support, testability and maintenance. Semantic embeddings are optional only if keyword baseline fails evaluation; no model download or independent LLM in MVP. Model adapter should expose availability, bounded generation and cancellation semantics without pretending all providers have identical capabilities. Record observable model identity and pipeline version; do not invent a model build identifier if Apple does not expose one.

## 10. Data architecture and provenance

```mermaid
flowchart TD
 A[Durable original entries] --> B[Durable derived memories]
 A --> C[Replaceable search indexes]
 B --> C
 A --> E[Logical export]
 B --> E
 A --> H[Ask history with source references]
 H --> E
 E --> F[Validated replacement import]
 F --> A
 F --> B
```

Original text is authoritative. Indexes are replaceable infrastructure and can be rebuilt from the notes.

Proposed logical schema (not SQL DDL):

| Record | Fields / constraints |
|---|---|
| Entry | Stable UUID, text (may be empty when a title exists), optional title, optional tag ID, createdAt, captureTimeZone, updatedAt, revision; current text authoritative |
| Passage vector | Derived and rebuildable: entry ID, revision, ordinal, verbatim passage text, embedding model identity and revision, float32 vector. An entry's vectors are valid only while its revision and updatedAt match its embedding record |
| Draft | At most one: the unsaved title, text and tag in the editor, and the note being edited if any. Removed by saving, discarding, deleting that note or importing. Not in archives |
| Tag | Stable UUID, name unique by case- and diacritic-insensitive key, createdAt; deleting a tag untags its entries |
| Ask turn | Proposed stable UUID, question, synthesis, timestamps, optional channel ID (none means General) and source citations. A citation holds an entry ID, a revision and, for new answers, the verbatim excerpt shown to the model |
| Channel | Stable UUID, name, createdAt, and either no scope or a set of entry IDs. Deleting an entry removes it from channel scopes, and deleting a channel deletes its turns |
| SearchIndex | Derived keyword and vector indexes of current notes; rebuildable |
| Settings | Minimal local configuration and schema version |

```mermaid
erDiagram
 ENTRY ||--o{ PASSAGE_VECTOR : indexes
 TAG ||--o{ ENTRY : labels
 CHANNEL }o--o{ ENTRY : limits
 ENTRY {
  string id PK
  string title
  string text
  int revision
  datetime createdAt
  datetime updatedAt
 }
 PASSAGE_VECTOR {
  string entryId FK
  int revision
  string passage
  blob vector
 }
```

Identity scheme: stable UUIDs for notes, tags, channels and Ask turns. Notes keep their UUID across edits. Citations name a note UUID and revision. Export and restore preserve archived UUIDs and provenance. Regenerated memories receive fresh UUIDs.

Invariants: stable IDs; transactional changes; vectors never outlive or contradict their note's revision; raw text remains independent of indexing; index rebuild cannot alter durable data; no unnecessary device identifiers, location or input modality. Capture metadata supports future local dashboards without collecting telemetry. Use versioned database migrations. Revision checks protect mutations against stale editors.

## 11. Retrieval and model strategy

Combine deterministic full-text retrieval over notes with on-device vector similarity, merge the rankings, let the model choose the helpful candidates, deduplicate and fit a bounded context. Exact ranking, chunking, extraction prompt and token budget are feasibility outputs. Evaluate paraphrases and cross-date recall; add local semantic retrieval only if necessary and approved. Do not confuse an inspectable memory map with a mandatory graph database. Keep extraction structured and validated; malformed model output is a recoverable failure, not a reason to commit invalid data. Avoid repeated model passes without measured value. Stream answers only if it improves UX and does not undermine source validation. Model weights are unchanged; knowledge accumulation is not behavioral learning.

### User-configured models

The Model destination accepts a base URL, model ID and optional bearer API key for an OpenAI-compatible Chat Completions endpoint with JSON Schema structured outputs. This contract supports Ollama and other implementations of those API capabilities. Native provider-specific APIs and tool execution are outside this slice. The app requests only text and validates structured output using the same limits and provenance rules as the Apple adapter.

The app requires HTTPS for hosted endpoints or any API key. Plain HTTP is available without credentials on loopback or RFC 1918 IPv4 addresses for a user-owned server. The app refuses redirects, avoids persistent HTTP cookies and caching, and caps response size and time. Local connections on physical iPad rely on iPadOS local-network permission. Users can switch back to Apple or forget the saved endpoint. Model settings and credentials are stored in a device-only Keychain item. Archives do not carry provider settings, consent, or keys.

Changing providers applies to future requests. Existing memories and Ask history are retained, and changing provider does not reprocess saved entries. The source revision and pipeline version remain the durable provenance, while the chosen model ID is configuration metadata. Plain HTTP on a LAN is an explicit trust assumption and provides no transport encryption.

## 12. Privacy, security and data ownership

```mermaid
flowchart LR
 K[System keyboard outside app boundary] --> A
 subgraph Device[App-controlled device-only boundary]
 A[Text input] --> D[Protected local storage]
 D --> M[Default on-device inference]
 M --> D
 D --> E[Explicit export staging]
 end
 E -->|User chooses destination| F[Unencrypted archive outside app control]
 D -->|Opt-in bounded inference request| G[User-configured endpoint]
```

Apple Foundation Models is the default and requires no configured server. The app sends bounded journal excerpts and relevant Ask context to a custom endpoint only after the user approves its address and explicitly starts Memory or Ask. The endpoint operator controls its processing and retention. There is no automatic provider fallback, app account, developer backend, analytics, remote logging or automatic sync. System keyboard/dictation and third-party keyboards have independent privacy behavior; do not promise their processing is local. Enforce native iPadOS sandbox and file protection on databases, sidecars, indexes and temporary files. No app-level encryption, SQLCipher, custom key management or encrypted export. OS storage/transport may itself be encrypted; export payload is not app-encrypted. Exclude private app data from automatic cloud backups and verify behavior; exact protection class and locked-device implications require testing. No personal text in logs, crash attachments, test fixtures or repository. Verify App Store export compliance classification against actual dependencies and Apple requirements; no legal determination made here.

Threat boundaries: OS compromise, unlocked-device access, keyboard providers, user-shared archives and prior external copies are outside the app's full control. Privacy promises must accurately reflect those limits. The user controls where a manual export is saved. The selected provider governs storage and any subsequent sync of that archive.

## 13. Portability and recovery

Manual unencrypted export and full replacement import live in the Data destination. After acknowledging the export warning, the user can choose any destination offered by the system file picker, including iCloud Drive and other configured Files providers. The app imposes no destination restrictions and performs no automatic transfers or sync.

```text
A Simple Local Brain 2026-12-23.json
  format       "OpenLocalSimpleBrain"
  version      1
  exportedAt   Seconds since 2001-01-01T00:00:00Z
  sha256       Lowercase SHA-256 of the decoded payload bytes
  payload      Base64-encoded UTF-8 JSON with entries, tags, channels, history
```

The payload contains arrays of notes, tags, channels, and Ask turns with historical source references. Archives written before 0.15.0 also hold `memories` and `processing` arrays. They are read and ignored. Archives written from 0.15.0 omit them, so an older build cannot import them. UUIDs remain stable, and record dates use the same seconds-since-2001 convention. Device-specific model settings and API keys live in Keychain and are outside the journal archive. The archive excludes derived search indexes. Use an uncompressed JSON envelope instead of the proposed ZIP to avoid an archive dependency and archive extraction. The full file limit is 64 MiB. Checksums detect accidental changes. The user sees an unencrypted-archive warning before selecting a destination. The app creates an in-memory snapshot, and the system file exporter handles writing it to the chosen provider.

| Payload array | Object keys |
|---|---|
| `entries` | `id`, `text`, `createdAt`, `captureTimeZone`, `updatedAt`, `revision`, optional `title`, optional `tagID` |
| `tags` | `id`, `name`, `createdAt`. Optional. Archives from before tags import with no tags |
| `history` | `id`, `question`, `answer`, `createdAt`, `citations`, optional `channelID` |
| `channels` | `id`, `name`, `createdAt`, `noteIDs`. `noteIDs` is null for a channel without a scope. Optional, and General is implicit |

IDs are UUID strings, revisions are positive integers, and pipeline versions and capture time zones are strings. Each `citations` item contains `entryID`, `revision`, the original `createdAt` and an optional `excerpt`. An excerpt must be a byte-exact substring of the note when the archive still holds that revision. Dates are JSON numbers. Unknown archive versions require an explicit format update before import.

```mermaid
flowchart TD
 A[User selects archive] --> B[Validate archive and stage replacement]
 B --> C{Valid and supported?}
 C -->|No| D[Reject without changing existing data]
 C -->|Yes| E[Warn that import replaces all current app data]
 E --> F{User confirms?}
 F -->|No| D
 F -->|Yes| G[Commit complete replacement atomically]
```

Import restores the archive as the whole local dataset. It replaces notes, tags, channels and Ask history, and the search index is rebuilt afterwards. Local records absent from the archive are removed. Restore each note's saved revision so citations resolve against the restored notes.

Before committing, show the replacement record counts and require explicit confirmation. Read the chosen file with security-scoped access and validate the format version, size, checksum, IDs, references and records before modifying local data. Historical Ask citations may reference source revisions that are no longer present. Replacement uses one SQLite transaction with foreign-key and search-index checks so an interrupted or failed commit can roll back. Archive format is independently versioned from the SQLite schema and model.

## 14. Performance and resource management

Capture responsiveness is independent of inference. Save first; no automatic extraction. Explicit processing can take as long as necessary but must remain cancellable and report real progress. Foreground-only is proposed for MVP; pause on leaving app or locking device, resume only explicitly. Use lifecycle signals, ProcessInfo thermal state and low power state, memory pressure handling; serious thermal state should pause, critical stop, with exact policy validated. Do not compete with other system workloads unnecessarily. No autonomous inference while idle.

| Metric | Initial proposed target / gate |
|---|---|
| Input interaction | Under 100 ms perceived response on reference device |
| Typical local save | Under 50 ms measured, excluding exceptional storage conditions |
| Indexed retrieval | Under 100 ms typical corpus; define corpus and percentile in feasibility |
| Semantic retrieval if needed | Under 300 ms excluding embedding generation, provisional |
| First answer token | Under 2 s aspirational, not a release promise |
| Lost acknowledged captures | Zero in tested interruption scenarios |
| App-initiated external personal-data requests | Zero |
| Idle inference | Zero |
| Cancellation | Measure actual latency; no new work after cancel |

Measure cold/warm latency, p50/p95, memory, CPU, energy and thermal state on physical M2 iPad, with synthetic small/medium/large corpora. Set final thresholds after measurements and owner review. Use Instruments and release-like builds. Do not claim native code alone guarantees faster inference. Avoid speculative optimization; profile first.

## 15. Requirements and acceptance criteria

All requirements below are proposed formalizations of accepted scope unless marked pending. Verification observations should trace to requirement IDs. Release criteria await end review.

| ID | Requirement | Acceptance criterion |
|---|---|---|
| FR-001 | Text capture | Submitted text is preserved exactly and survives relaunch; no microphone permission |
| FR-002 | Immediate persistence | Acknowledgment follows commit; failed save does not appear successful |
| FR-003 | Unified memory space | Entries from different dates are searchable without classification or thread selection |
| FR-004 | Explicit consolidation | Removed in 0.15.0 (ADR 033). Indexing is the only derived work. It is local computation behind a user toggle and a manual action (ADR 032) |
| FR-005 | Automatic persistence | Removed in 0.15.0 with memories |
| FR-006 | Visibility | Removed in 0.15.0 with memories. Every answer's sources are visible and open the original note |
| FR-028 | Find notes | Notes can be searched by any words in their titles and text, in any language, and filtered by tag, without a model or the search index |
| FR-029 | Draft recovery | Unsaved editor content survives the app being closed and is offered again at the next launch |
| FR-030 | Clear a conversation | The user can delete every turn of a channel, General included, after confirmation. Notes are unaffected |
| FR-031 | Privacy policy | The app shows its privacy policy without a network connection. `PRIVACY.md` publishes the same text |
| FR-007 | Original editing | Edited text persists. Ask uses current text and excludes superseded sources from follow-up context |
| FR-008 | Original deletion | Deleted source content and dependent retrieval data no longer appear in new Ask results. Saved Ask history remains visible |
| FR-009 | Read-only memories | Removed in 0.15.0 with memories |
| FR-010 | Unindexed retrieval | Relevant newly saved text can be retrieved by keyword before it is indexed |
| FR-011 | Cross-entry recall | Dog fixture retrieves relevant evidence across Monday, Tuesday, Friday |
| FR-012 | Synthesis | Answer reflects evidence and uncertainty without unsupported conclusions |
| FR-013 | Original evidence | Displayed excerpts resolve to actual current database text and source IDs |
| FR-014 | Cancel and recover | Cancel/termination preserves committed units and raw data; no automatic restart |
| FR-015 | Export | After acknowledging the warning, the user can save all durable records in a documented open format to any destination offered by the system file picker |
| FR-016 | Replacement import | After validation and explicit confirmation, the archive replaces all local app data. Cancellation or an invalid archive leaves existing data intact |
| FR-017 | Model unavailable | Capture, edit, inspection, export and deterministic search remain usable; AI actions explain unavailability |
| FR-018 | Ask history and follow-ups | Questions and answers survive relaunch and source edits or deletions. Follow-ups use eligible prior context and cite current evidence |
| FR-019 | Model provider | Apple Foundation Models is the default. Users can opt into a compatible endpoint using a base URL, model ID and optional key. |
| FR-020 | Word Cloud | The Word Cloud sidebar section opens a native, locally computed word cloud. Selecting terms shows co-occurrences and linked originals, including entries that have never been processed. |
| FR-021 | Notes and tags | A floating button opens a full-screen note editor with an optional title, optional text and an optional tag. Tags are created and deleted in their own section, which lists each tag's notes, and can be renamed. Changing only a title or tag keeps the revision. Changing text starts a new one. |
| FR-022 | Model test | Model can test the saved provider with a fixed message containing no journal text and reports success or a specific failure. Unsaved changes must be saved before testing. |
| FR-023 | Ask channels | Ask has a General channel and user-created channels. A channel limited to notes retrieves only from them. Conversations persist per channel and survive relaunch, export and import. |
| FR-024 | Conversation view | Questions appear on the right and answers on the left. An answer's sources expand to saved excerpts, and each opens the original note over the conversation. |
| FR-025 | Ask from a note | A note's editor has an Ask button that creates a channel limited to that note and opens it. |
| FR-026 | Semantic Ask | Ask retrieves with keyword and vector similarity, lets the model re-rank candidates, answers from the chosen notes with verbatim passages, and never fabricates sources. Without a usable search model it degrades to keyword search and model re-ranking. |
| FR-027 | Search index | Notes are embedded on device with Apple's contextual embedding. The user can toggle indexing after save, run it manually, and download the system model explicitly. Nothing is sent anywhere. The index is excluded from archives and rebuilt after import. |
| NFR-001 | Local storage and explicit transfer | Offline core workflows work. Only explicit inference requests use the selected endpoint after consent. |
| NFR-002 | OS security | Native protection and backup exclusion verified for private files and sidecars |
| NFR-003 | Native UX | Human review against HIG; accessibility and adaptive iPad layouts tested |
| NFR-004 | Maintainability | Definition of Done met and human review accepted |
| NFR-005 | Resource control | No autonomous inference; cancellation and thermal policy tested |
| NFR-006 | Portability | Export and restore preserve archived records, IDs, provenance and processing state independent of the model |
| NFR-007 | Performance | Approved measured budgets met on reference device |
| NFR-008 | Distribution | Free, open-source, no ads, subscriptions or account |

## 16. Visual simulator verification

During feature development, run the app in iPad Simulator and visually check the relevant user flows with synthetic data. Do not write unit or integration tests. Exercise the UI for success and failure paths, stale memory visibility, Ask follow-ups and history, restart behavior, cancellation, and archive replacement as those features become available. Record what was observed and identify requirements the Simulator cannot establish. Real-model quality and reference-device behavior remain open where evidence is unavailable.

### Foundational fixture: dog recall

| Date | Original text |
|---|---|
| Monday | I've been thinking about adopting a dog. |
| Tuesday | A smaller breed would probably be better for my apartment. |
| Friday | I visited a shelter and really liked one of the older dogs. |
| Saturday | Question: What have I been thinking about getting a dog? |

Expected: mention consideration, apartment preference and shelter visit, cite all three original entries; never assert adoption or final breed choice. Repeat with Friday unprocessed, with unrelated distractors, with paraphrased question, and with edited/deleted source. Additional fixtures: no evidence, conflicting dates, tentative vs confirmed statements, malicious instructions inside journal text, long entries exceeding context, invalid model source IDs, cancellation mid-batch, model unavailable. No real user diary data in fixtures.

## 17. Implementation plan and human gates

The owner authorized simulator-first feasibility and execution through the MVP. Each slice includes design, visual simulator verification and documented findings. The owner reviews the complete stack before merging.

| Gate | Deliverable | Exit evidence |
|---|---|---|
| G0 | Review this specification | Owner approves MVP scope and resolves decisions that block G1 |
| G1 | Simulator-first feasibility | Run the simulator probes and record results and limitations for owner review |
| G2 | Repository and minimal native shell | Native Xcode project, build and launch commands, and accessible navigation reviewed visually in iPad Simulator |
| G3 | Capture and durable store | FR-001–003, edit/delete transactions, migrations and visually verified capture flows |
| G4 | Consolidation and inspection | FR-004–009, FR-014; validated outputs, provenance, recovery |
| G5 | Recall and synthesis | FR-010–013, FR-017–018; real model evaluations and source rendering |
| G6 | Portability and privacy | FR-015–016, NFR-001–002/006; visually verified replacement, cancellation and error flows |
| G7 | Release review preparation | Reviewable repository, Release simulator smoke check, privacy manifest and recorded device and distribution gaps |
| G8 | User-configured inference | Explicit provider consent, unchanged default Apple route, and a simulator walkthrough using an already-installed Ollama model |
| G9 | Word Cloud | Visual iPad simulator walkthrough of frequent words, related terms and original entries |

```mermaid
flowchart LR
 G0[Approved MVP scope] --> G1[Feasibility]
 G1 --> G2[Native shell]
 G2 --> G3[Capture]
 G3 --> G4[Memory]
 G4 --> G5[Ask]
 G5 --> G6[Portability]
 G6 --> G7[Release review]
 G7 --> G8[User-configured models]
 G8 --> G9[Word Cloud]
```

Portability schema and privacy constraints influence G3 onward, not deferred design work. No calendar estimates before feasibility. Proposed repository: root README, LICENSE, AGENTS.md, PRODUCT_SPEC.md; native app under a reviewed Xcode layout; evaluations/ for synthetic fixtures; docs/decisions/ for later ADRs. Avoid empty modules and premature packages. Codex should report exact commands, results and unverified checks; Xcode 27.2 and the iPad Air 13-inch (M4) simulator with the 27.2 runtime are available. The owner can run a feasibility build on the physical M2 iPad Air.

### G1 simulator observations, 2026-11-27

- Compiled an iPad-only SwiftUI probe with `xcrun --sdk iphonesimulator swiftc`, targeting iPadOS 26.0, and installed and launched it with `xcrun simctl` on the 13-inch M4 iPad Air simulator running iPadOS 27.2. The product deployment target remains open.
- The system SQLite library created an in-memory FTS5 index and returned the one expected result for a keyword search over two synthetic entries.
- `SystemLanguageModel.default.availability` reported `available`. Structured generation on the synthetic dog-recall fixture failed with `FoundationModels.LanguageModelError` and underlying `com.apple.SensitiveContentAnalysisML` error 15. The probe produced no synthesis. Inference, cancellation and performance on the physical M2 iPad Air remain unverified.

### G2 native shell observations, 2026-11-28

- A single SwiftUI app target supports iPadOS 26.0 and later. It uses Swift 6 and has a shared Xcode scheme. Build and launch commands are in `AGENTS.md`.
- The shell provides Capture, Memory and Ask destinations with native empty states. The Capture workflow and durable storage begin in G3.
- The shell built with Xcode 27.2 and launched on the 13-inch M4 iPad Air simulator running iPadOS 27.2. In portrait, tapping Capture, Memory and Ask showed their matching empty states, and hiding and reopening the sidebar preserved the selection. Tapping Memory also worked in landscape. The sidebar labels fit at the maximum Dynamic Type setting in full-screen portrait. VoiceOver, hardware keyboard navigation and compact window sizes remain unverified.

### G3 capture and store decisions, 2026-11-28

- Use the platform SQLite library through one Swift actor per app process. The first schema holds original entries, timestamps, time zone, stable UUIDs and monotonic revisions. The database uses rollback journaling, foreign keys and SQLite secure deletion. Journal storage sits in a backup-excluded Application Support subdirectory with Complete File Protection. Lock behavior and backup exclusion require physical-device evidence.
- Capture uses an inline draft and a chronological list. Tapping a saved entry opens a sheet for editing or confirmed deletion. Text remains untrimmed. Drafts need a non-whitespace character and are held in memory while the window is open. The store rejects a write if the entry revision changed since the editor opened.
- This slice introduces the unified entry store and the Capture portions of FR-001, FR-002, FR-007 and FR-008. Search across entries, dependent memory invalidation and historical Ask behavior ship with G4 and G5.
- Visual verification on the 13-inch M4 iPad Air simulator running iPadOS 27.2 showed disabled Save for a blank draft, two successful saves in newest-first order, and draft clearing after each save. The edit survived relaunch. Cancelling the delete dialog preserved the entry, and confirming deletion removed it through the next relaunch. An initial fresh-launch storage failure was reproduced and corrected by giving SQLite the decoded filesystem path for Application Support. Injected save failures, physical file protection and visual accessibility checks beyond the shell remain unverified.

### G4 consolidation decisions, 2026-11-28

- Schema version 2 stores memories and processing checkpoints. Each model operation processes bounded text from a single entry. Each memory therefore carries a single source ID and revision. Related facts across entries are combined in Ask rather than storing multi-source memories in this slice.
- The production app uses Apple Foundation Models structured generation. It records pipeline version 1 and omits a model build identity because the adapter has no observable identifier for the system model build. Model and invalid-output errors leave the source pending and show a retry message. Failed attempts and task progress are transient UI state. A successful extraction with zero facts checkpoints the source normally.
- A Debug simulator-only launch argument enables a synthetic model and a separate storage directory with a visible indicator. It exercises commits, failure recovery and UI state using synthetic text. Real Apple model quality remains a separate check.
- On the iPad Air simulator, the G3 saved entry remained visible after migration. Explicit processing with Apple Foundation Models failed recoverably, leaving one pending entry and zero memories.
- With the isolated synthetic model, two captures remained pending until explicitly processed. Cancelling after one committed entry kept that memory and left the other source pending after relaunch. Explicit retry completed the remaining entry. The Memory Source sheet showed the extracted text and a dated, read-only original.
- Editing a source kept its stale memory visible before and during processing. The Capture shortcut opened Memory. A successful run replaced the stale record, and deleting a different source removed its memory through relaunch. The last run’s status remains visible until the next run alongside the current pending count. Production extraction quality, real-model cancellation, and thermal interruption remain unverified.

### G5 Ask and recall decisions, 2026-11-28

- Schema version 3 stores Ask turns and source references, and builds a transactional FTS5 index from current raw entries and valid memories. Editing or deleting a source removes previous text and stale memory hits from the index. Search resolves every hit to the current original, ranks keyword prefixes with FTS5, and deduplicates by source UUID. The keyword tokenizer and English stop list are deliberately simple. Paraphrase recall and multilingual retrieval quality remain unverified.
- Ask ranks up to four matching originals, adds up to two nearby entries between the earliest and latest hits within a seven-day range, and uses eligible previous sources if space remains. It sends at most six bounded excerpts with dates and request-local labels. Two historical turns can clarify the question. The app checks returned labels against supplied sources and checks every evidence revision before saving. A missing historical source retains its date and answer while showing that the cited revision is unavailable.
- Ask history is newest-first, with the composer above it. Full source text opens in a read-only sheet. Search stays available if the model fails, and generation cannot start while Memory is processing. Synthesis runtime or provenance errors keep the current draft and leave the completed history unchanged.
- The real-mode simulator opened the original green-pen entry from deterministic search. The Apple model failed recoverably, and the Ask draft remained available without an added history record.
- In isolated synthetic mode, an answer showed the dated original excerpt and opened its read-only source. A follow-up used one prior turn, and both answers survived relaunch. Editing the source kept both answers and marked their cited revisions unavailable. Searching for the removed term returned no matches, and searching for the replacement term found the current original. A fresh Ask about the edited text used zero prior turns and cited the current original while the two historic answers stayed visible. Real synthesis quality and cross-date recall with the real model remain unverified.

### G6 archive and privacy decisions, 2026-11-28

- Use the built-in system Files picker and a JSON envelope with a SHA-256 checksum. This supersedes the proposed ZIP layout. The supported archive size is up to 64 MiB. New archive versions will need an explicit decoder and migration policy.
- Import stages the validated archive in process memory and requires explicit replacement confirmation. Table changes, cascade deletes, FTS rebuild and checks occur in one transaction. Capture and model operations check the current dataset generation before writing. Complete File Protection and automatic-backup exclusion remain configured on journal storage. Physical enforcement, interrupted commits and cloud-provider behavior remain unverified.
- In the synthetic iPad Air simulator walkthrough, the warning preceded the native Files picker and an archive saved to On My iPad. Cancelling replacement preserved a post-export entry. Confirming replacement removed that entry through relaunch and restored the archived original, the stale memory and pending count, and three Ask turns with both current and unavailable citations.
- Selecting a synthetic copy with a corrupted checksum showed a validation error before replacement confirmation. The restored journal remained visible and unchanged.

### G7 review and distribution decisions, 2026-11-28

- Include the MIT license for owner review. The project remains free and noncommercial in its own operation, and MIT permits downstream commercial use. The repository remains private through review.
- The app bundles a privacy manifest declaring no tracking, collected data or direct use of required-reason APIs. This reflects the current source and system-framework choices. Validate the final privacy report and store disclosures against the actual signed distribution build.
- The Release build bundled the privacy manifest and launched on the 13-inch M4 iPad Air simulator running iPadOS 27.2. The Debug synthetic-model argument left the Release build in its default journal with no synthetic model indicator. Keyword search opened the dated original. The local archive preview showed the expected counts and cancelling kept the default journal intact. Xcode skipped App Intents metadata because the app has no App Intents dependency.
- Open release checks include successful Apple model extraction and synthesis on the M2 iPad Air, grouping and quality on real-model recall fixtures, reference-device performance and thermal behavior, end-to-end offline and network behavior, native file protection and backup behavior, VoiceOver and keyboard navigation, compact windows, production app icon, signing and App Store setup. The simulator cannot establish production model behavior or physical protections. Repository CI and dedicated formatter selection are deferred.

### G8 user-configured inference decisions, 2026-11-28

- Accept one saved endpoint configuration and retain it when switching to Apple Foundation Models. Forgetting the endpoint removes the configuration and selects Apple. Obtain approval before enabling or updating a custom destination. Present the active address in Memory and Ask.
- The compatibility target is a text model accepting OpenAI-compatible Chat Completions, JSON Schema output and a completion token limit. The app supplies no tools and makes no model download requests. The first adapter uses the Chat Completions `max_tokens` limit. Hosted-provider compatibility and App Store disclosure for third-party AI sharing remain subject to release review.
- Use the Mac’s installed Ollama server for development rather than changing macOS security or boot policy. External boot is a possible explanation for the original simulator failure. Its cause remains unconfirmed.
- The unsigned simulator build could display provider settings but could not save them to Keychain. Xcode’s locally signed simulator build supplied an app identity and saved the consented endpoint successfully.
- On the 13-inch M4 iPad Air simulator running iPadOS 27.2, the app used the Mac’s loopback Ollama server and installed `gemma3:4b` model to extract a fact from synthetic text. Memory showed the generated fact and its dated original. Model quality beyond the synthetic example and authenticated hosted endpoints remain unverified.
- Ask used the same live endpoint and correctly answered where the synthetic notebook was placed. The dated citation opened the exact saved entry. The provider survived a process relaunch and could be switched back to Apple. Both signed Simulator configurations built successfully. The physical iPad’s local-network permission and LAN access remain unverified.

### G9 Word Cloud observations, 2026-11-29

- On the 13-inch M4 iPad Air simulator running iPadOS 27.2, two unprocessed synthetic entries containing “willow” and “trail” appeared as two shared entries. A second hop to “river” opened its connections, and the dated entry link showed the exact saved original. Native controls and an explicit navigation path resolved an initial issue where the grid activated multiple links in a single tap.
- Very large journals, multilingual tokenization, and VoiceOver remain unverified.

### End-to-end iPad review, 2026-11-29 to 2026-12-07

The review covers the five sidebar destinations, Word Cloud, entry and source sheets, Files pickers and provider consent. Provider settings now keep the base URL, model ID and optional API key labels visible after entry. The previous populated form showed only the values. See Apple’s [text fields guidance](https://developer.apple.com/design/human-interface-guidelines/text-fields). The reference guidance also includes Apple's [iPad design](https://developer.apple.com/design/human-interface-guidelines/designing-for-ipados), [accessibility](https://developer.apple.com/design/human-interface-guidelines/accessibility), [layout](https://developer.apple.com/design/human-interface-guidelines/layout), [keyboards](https://developer.apple.com/design/human-interface-guidelines/keyboards), [sheets](https://developer.apple.com/design/human-interface-guidelines/sheets) and [alerts](https://developer.apple.com/design/human-interface-guidelines/alerts).

| Workflow | Finding and evidence |
| --- | --- |
| Capture | A modified entry editor previously allowed immediate dismissal by Cancel or a sheet gesture. In the simulator, tapping a saved row opened the editor. After a change, Cancel showed both choices. Keep Editing retained the draft. Discard Changes closed the sheet and preserved the saved original. An earlier walkthrough confirmed that a swipe left the modified sheet open. Earlier runs also covered blank input, ordering, editing, confirmed and cancelled deletion, and relaunch. |
| Search and Ask | A single original with many matching extracted memories could occupy the ranked row limit before deduplication. Search now ranks each distinct original by its best matching row, then limits originals. After importing a synthetic archive with three matching originals and 65 matching memories from one original, Search Entries for “orchard” returned all three originals exactly once. Earlier walkthroughs covered an empty result, exact sources, follow-ups, historical answers after edits, and recoverable model failure. |
| Memory and Word Cloud | Earlier simulator runs covered interrupted processing, pending counts, stale facts, source inspection, reprocessing and cloud navigation through related words to full original text. Memory loads the entire facts list and currently materializes the source text for each fact. Large-journal latency and peak memory still need measurement. |
| Data and Model | The Debug simulator walkthrough exported the synthetic journal, imported the search fixture, and restored the prior archive through Files. In Release, the base URL and model ID labels remained visible after entering sample values. The optional API key label stayed visible. The walkthrough left Apple Foundation Models active without sending a request. Earlier runs covered replacement cancellation, invalid checksum, and durable restored history. A real Ollama run exercised provider consent, extraction, cited synthesis, and persisted selection. Hosted endpoints, hardware LAN permission prompts, and third-party Files providers still need hands-on verification. |
| Platform interaction | On the 13-inch M4 iPad Air simulator running iPadOS 27.2, the five sidebar labels fit in portrait in Dark Mode at the largest Dynamic Type setting. The Release Model screen fit in landscape at standard Dynamic Type. Saved-entry dates were hard to read because the default list button tinted them blue. The updated Capture screenshot shows dates in the system secondary text color with an edit icon and wrapping dates. A hands-on accessibility pass is still needed for VoiceOver navigation order, Switch Control, external keyboard navigation, compact windows, and contrast in both appearances. Physical-device performance, thermal handling, locked-device protection and successful Apple inference remain open release checks. |

### G7 TestFlight build, 2026-12-08

- For NFR-008, use the owner's App Store Connect bundle ID, `com.chandanbsd.open-local-simple-brain`, in both build configurations. iPadOS installs it separately from the earlier development build. A manual archive can move the journal and Ask history between the apps. Configure model endpoints again because device-only Keychain settings are outside the archive.
- Add an open-journal icon to the Xcode asset catalog for TestFlight and the iPad Home Screen. The project uses automatic signing and accepts the distribution team at archive time, so simulator builds can use Xcode's local signature.
- Declare `ITSAppUsesNonExemptEncryption` as false for the current build. HTTPS and Keychain use Apple platform services, and the CryptoKit SHA-256 digest checks archive integrity. Revisit this declaration if the app's cryptography or dependencies change. See [Apple's encryption export guidance](https://developer.apple.com/documentation/security/complying-with-encryption-export-regulations).
- Xcode 27.2 built and signed the Release archive for iPadOS 26.0 and later. The archive passed local signature verification and contained the iPad icon and privacy manifest. Xcode skipped App Intents metadata because the app has no App Intents dependency.
- The Release build installed on the 13-inch M4 iPad Air simulator running iPadOS 27.2 and launched through Device Hub. Device Hub could not capture the screen after retry, and its snapshot request timed out. Appearance, input and in-app workflows were unverified in this run.
- App Store Connect accepted version `0.1.0` build `1` and reported processing at upload completion. The TestFlight page required a signed-in browser session to check later status. Tester availability and installation on a physical iPad remain unverified. See [TestFlight builds](https://appstoreconnect.apple.com/apps/6844815916/testflight/ios).

### Notes, Tags, Word Cloud and Model test review, 2026-12-18

- Simulator: iPad Air 13-inch (M4), iPadOS 27.3, Xcode Debug build, light appearance, software keyboard shown, and Foundation Models running through the host Mac. The synthetic-model launch argument was used for Memory processing, and a normal launch for the Model checks. Only synthetic text was used.
- Notes: the empty state, floating pencil, new-note editor with title, tag menu and body, dirty Cancel with Keep Editing, Save, relaunch persistence, a title-only edit that left Memory with no pending entry and no reprocessing prompt. Not exercised: Discard Changes, delete, title-only notes, long-note scrolling, landscape, Dark Mode, Dynamic Type and VoiceOver.
- Tags: creating a tag, rejecting a case-different duplicate, the note count, opening a tag to see its note and the memory extracted from it. Not exercised: tag deletion, large lists and archive export or import with tags.
- Word Cloud: opening it from the sidebar, a word with related words and an original note, and navigation from a multi-word grid. Navigation links in a split-view detail column did not push until each of Tags and Word Cloud had its own navigation stack, and the grid keeps explicit path navigation.
- Model test: a successful test in the synthetic model and with the Apple provider, and a clear “couldn’t reach” failure for a saved but unreachable loopback endpoint. Successful structured output from a real endpoint was not exercised because no local server was running. The simulator result says nothing about on-device Apple Intelligence on an iPad.
- Schema version 4 was exercised from an empty database through all migrations. Migrating a populated version 3 database, archive restore with tags, and an old archive import remain unverified.
- Deviation: title-only notes have empty text, so they are not searchable by Ask, are not extracted, and do not contribute to the Word Cloud. Saved titles also do not appear in Ask evidence.

### Ask channels review, 2026-12-18

- Simulator: iPad Air 13-inch (M4), iPadOS 27.3, Xcode Debug build, light appearance, software keyboard shown, Apple Foundation Models running through the host Mac. The simulator held the owner's existing notes and Ask history, so the version 4 to 5 migration ran on populated data and the old turns appeared in General.
- Cause of the wrong answer: a question such as “c#” had no search terms because one-letter terms were dropped. Retrieval then fell back to earlier questions, their citations and notes written near them in time, which brought back tomato notes. The old history in the simulator reproduced this before the change. After the change, “What do I think about c#?” returned the C# note with one source, and expanding it showed the excerpt and Open Note.
- Verified: General conversation layout, sources accordion, Open Note jumping to the note in Notes, the Ask button creating a one-note channel that opened at once, a question about tomatoes in that channel answering that there was not enough evidence, New Channel with a note picker, delete channel with confirmation, and the composer send button.
- Not verified: editing a channel, a channel after deleting its notes, archive export and import with channels or excerpts, importing an older archive, Dark Mode, landscape, Dynamic Type, VoiceOver, hardware-keyboard Return and Shift-Return, cancelling a request, switching channels during a request, and a hosted or loopback endpoint.
- Deviations: nearby-in-time notes were removed from evidence. A follow-up that includes words of its own, such as “how much does it cost?”, no longer inherits the earlier topic, so the user must name the subject. Answers written before this change have no saved excerpt, so their sources show the note’s current text.

### Semantic Ask spike and review, 2026-12-19

- Spike on a macOS host with Apple's frameworks, 30 synthetic notes and 24 questions that two people would plausibly ask, written by the implementer. Results: keyword search put a correct note first 46% of the time. `NLEmbedding` sentence vectors reached 42% and retrieved only 56% of correct notes in the top ten. `NLContextualEmbedding` mean-pooled and centred reached 42% first and 82% in the top ten. Keyword plus contextual reached 54% first and 81% in the top ten. Re-ranking the top ten with Foundation Models raised the correct note being first to 92–100%, with a mean reciprocal rank of 0.93–1.00. Apple’s own header recommends `NLEmbedding` for similarity, but it kept returning the same few unrelated notes in this test. Limits: small, self-written data, a corpus small enough that the top ten is a third of it, host rather than iPad speed. Large-journal behaviour is unmeasured. A hypothetical-answer query step added a few points of recall and is not implemented.
- `NLContextualEmbedding` downloads its model over the air from the system, one per script group (Latin covers English and about 20 languages). The header gives no size. The simulator downloaded it, but the iOS Simulator then failed to load it because the model's compile cache is not writable there. The app reports this and falls back to keyword search. Indexing with Apple's model is therefore unverified on a physical iPad.
- Verified in the simulator with `-UseSyntheticEmbeddings` (hashed word counts, development only) and the real Apple Foundation Models: schema version 5 to 6 migration on a populated database, indexing on launch (30 of 30), indexing after a save (31 of 31, including a title-only note), "What do I like?" answered from two notes with sources, and an unanswerable question replying that no note answers it with no sources. Not verified: the quality of real embeddings, the toggle being off, manual Index Notes Now with real embeddings, cancelling indexing, an edit invalidating vectors, import and rebuild, scoped channels with vectors, languages other than English, notes longer than one passage, and an endpoint provider's ranking.
- Deviations: the toggle's default is on. Indexing is foreground-only and pauses when the app is inactive. Only the model for a note's detected language is used, and notes in languages without a downloaded model stay keyword-only. The embedding pipeline version is a manual constant, so an operating-system change to the model is not detected.

### Memories removed, 2026-12-19

- Removed the Memory destination and its processor, the model's extraction method for Apple, endpoint and synthetic providers, memory sections in Tags, the Review Pending Memories shortcut, and busy states that waited on memory processing. Schema version 7 drops `memories` and `processing` and deletes memory rows from the search index.
- Simulator: iPad Air 13-inch (M4) and iPad Air 11-inch (M4), iPadOS 27.3. Both populated databases migrated to version 7 with notes and Ask history intact, no memory tables, and no memory search rows. The sidebar showed Notes, Tags, Word Cloud, Ask, Data and Model. Not verified: archive export and import after the change, importing an archive made before it, and the Ask section after the migration on the first simulator.

### Launch audit, 2026-12-23

**Findings and fixes**

| Finding | Resolution |
|---|---|
| The privacy manifest omitted `UserDefaults`, a required-reason API the app uses | Declared with reason CA92.1 |
| The app had no privacy policy inside it, which App Review Guideline 5.1.1(i) asks for | About section and `PRIVACY.md` |
| Opening another channel during a question left its conversation loading forever | A request is abandoned by identity, so the new channel loads at once |
| The local network prompt made the app inactive, which cancelled the request that caused it | Questions stop in the background, not when inactive |
| Indexing did not restart if it was stopped just before an import or before becoming active, and 50 unsupported notes hid all older ones | One pass over all pending notes, with a repeat when asked during a run |
| Ask on a note with a long Japanese title failed on the name's byte limit | Names are cut to bytes at character boundaries |
| Small local models answered with a bare label, or generated whitespace until the server gave up | Label-only answers are rejected, stray labels are removed, and endpoints are told to write JSON |
| Endpoints that accept only `max_completion_tokens` failed | One retry with that name when the server asks for it |
| An unreachable endpoint was tried twice, up to 90 seconds each | The request stops at the first connection failure |
| Opened sources of the newest answer stayed hidden behind the composer | The answer scrolls into view |
| Titles were not searchable, notes had no search, tags could not be renamed, General could not be cleared, and unsaved text was lost with the app | FR-021 and FR-028 to FR-030 |

**Observed.** iPad Pro 13-inch (M5) simulator, iPadOS 27.2, Debug build, software keyboard, synthetic text only.

- Upgrade: the previous build restored a 24-note archive and saved an answer. Installing this build over it migrated schema 7 to 8. Notes were byte-identical by hash, the integrity check passed, and history, the channel and the saved endpoint remained.
- Notes: create, edit, dirty Cancel with both choices, delete, search with two words, the tag filter, a draft recovered after the process was killed, and Return moving from title to text.
- Tags: create, refuse a duplicate in different case, create from the editor, rename, and delete with a note.
- Ask: answers with sources, no sources for a question the notes cannot answer, Stop, switching channels during a question, an edited source marked as edited, clearing, an unreachable server, and Ask on a note.
- Data: export, restore with identical records, cancelled restore, a damaged archive refused, and an archive with `memories` arrays restored. With `-UseSyntheticEmbeddings`, the index was rebuilt after the restore.
- Model: approve, forget and test an endpoint. A mock server confirmed the `max_completion_tokens` retry.
- Layout: dark appearance, landscape, the largest text size, and a window 375 points wide.
- A Release archive for iPadOS devices built without warnings from the app's code, and contained the unchanged bundle identifier, the new name, the privacy manifest and no synthetic model.

**Model used.** This Mac starts from an external drive and has no Apple model, so every answer came from Gemma 3 4B in Ollama. Most were accurate. One mixed an unrelated note into its answer and wrote “I” for the user. The sources made the error easy to see. The answer prompt was tuned against this model only.

**Not verified.** Apple Foundation Models with the new prompt, the search model and its download, any physical iPad, the local network prompt, a hosted endpoint, VoiceOver, hardware keyboard shortcuts, the pause when the iPad is hot, and journals beyond a few dozen notes.

## 18. Definition of Done and code review

A slice is ready for end review when the implementation is readable and idiomatic, ownership and concurrency are clear, dependencies justified, errors recoverable, applicable workflows reviewed visually in iPad Simulator, privacy and data integrity preserved, accessibility and HIG considered, documentation updated, and compiler warnings resolved or explained. Record each unmet or unverified acceptance criterion. The owner reviews the complete stack before merge. Keep diffs focused.

## 19. Architecture decision register

| ADR | Status | Decision and rationale / consequence |
|---|---|---|
| 000 | Accepted | Engineering excellence governs all code, including AI-generated code; scope reduced before quality. |
| 001 | Accepted, supersedes iPhone-first | Native iPad-first, M2 iPad Air reference; no iPhone/Android MVP. |
| 002 | Accepted | Native modular Swift/SwiftUI; no cross-platform runtime; meaningful contracts only. |
| 003 | Superseded by ADR-024 | Apple on-device Foundation Models as the sole production provider. |
| 004 | Accepted, supersedes voice capture | Text only; system dictation outside app responsibility; no audio pipeline. |
| 005 | Accepted | One unified memory space; no threads or classification; bounded context internally. |
| 006 | Superseded by ADR-033 | Explicit memory consolidation, cancellable; no autonomous background inference. |
| 007 | Superseded by ADR-033 | Preserve originals and derived memories independently. |
| 008 | Superseded by ADR-033 | Automatic memory persistence and visibility. |
| 009 | Accepted | Ask retrieves unprocessed and processed information; synthesis separate from original evidence. |
| 010 | Accepted | OS-native protection only; no app-level encryption; no automatic cloud sync. |
| 011 | Superseded by ADR-017 | Manual unencrypted export with warning and merge import. |
| 012 | Accepted | Free and open source, noncommercial; no ads/account/analytics/backend. |
| 013 | Accepted | No behavioral learning, actions, reminders or skills in MVP. |
| 014 | Superseded by ADR-033 | Stale memories stay visible and are excluded from Ask. |
| 015 | Proposed | Foreground-only incremental consolidation, resource safeguards and explicit resume. |
| 016 | Accepted | Persist one Ask conversation across launches and use eligible prior turns for follow-ups. Source edits and deletions leave saved questions and answers intact. |
| 017 | Accepted | Manual unencrypted export with warning. Import restores the full archive and replaces current app data after validation and explicit confirmation. |
| 018 | Accepted | Users choose any system file picker destination for manual exports, including iCloud Drive and other Files providers when available. |
| 019 | Implemented, pending end review | Use platform SQLite with actor isolation, versioned schema and native protection, preserving exact accepted text. Keep drafts in memory and apply revision checks to edits and deletions. |
| 020 | Superseded by ADR-033 | Single-source memory records and per-entry checkpoints. |
| 021 | Implemented, pending end review | Use FTS5 and bounded local context for Ask. Persist completed turns and source revisions. Resolve original evidence from the database and leave historical text intact across source changes. |
| 022 | Implemented, pending end review | Use a versioned, uncompressed JSON archive capped at 64 MiB and checked with SHA-256. The system picker provides destinations, and import replaces the complete dataset atomically after validation and confirmation. |
| 023 | Implemented, pending end review | Propose MIT for source distribution and bundle the app’s privacy manifest. Keep actual distribution and platform validation pending end review. |
| 024 | Implemented, pending end review | Keep Apple Foundation Models as the default and add explicit, user-configured OpenAI-compatible endpoints. Store endpoint settings in device-only Keychain and never download models or switch providers automatically. |
| 025 | Implemented, pending end review | Compute a bounded word cloud and word co-occurrences from original entries. Use native SwiftUI navigation and resolve original revisions before opening them. |
| 026 | Implemented, pending end review | Add notes with optional title and tag, and a user-managed `tags` table. Schema version 4 adds `title` and `tag_id` (`ON DELETE SET NULL`). Archive format version 1 gains optional fields so older archives still import. Only a text change bumps the revision. Titles are not indexed, extracted or counted in the Word Cloud. |
| 027 | Implemented, pending end review | Test a provider only when the user taps Test, only for the saved and consented configuration, and with a fixed journal-free message. |
| 028 | Implemented, pending end review | Replace the single Ask conversation with channels. Schema version 5 adds `channels`, `channel_notes` and `ask_turns.channel_id` (existing turns become General). Archive format version 1 gains optional `channels`, turn `channelID` and citation `excerpt` fields. Supersedes the single-conversation decision in ADR 021. |
| 029 | Implemented, pending end review | Make retrieval question-driven. Evidence comes from the current question alone. Earlier turns only help a follow-up with no searchable words. Drop nearby-in-time notes from evidence. Treat one-letter language names such as C# as terms, matched exactly. |
| 030 | Implemented, pending end review | Build a derived, on-device vector index with `NLContextualEmbedding` (mean-pooled and centred on the corpus mean at query time), stored as float32 blobs in SQLite and scanned brute-force with Accelerate. Apple providers are the default. A user-selected third-party embedding model would be an explicit Model setting and is not implemented. |
| 031 | Implemented, pending end review | Retrieve by merging keyword and vector rankings, then have the active model re-rank the top ten and answer from its picks. Supersedes the nearby-note retrieval in ADR 021. |
| 032 | Implemented, pending end review | Allow the OS-managed `NLContextualEmbedding` asset download only from an explicit button. Allow embedding of saved notes in the background of the UI (foreground app only) behind a user toggle that defaults on, plus a manual action. Embedding is local computation, not model inference, so it does not break the no-autonomous-inference rule. |
| 033 | Accepted, implemented | Remove derived memories entirely: the Memory section, model extraction, the `memories` and `processing` tables (schema version 7, which also deletes their search rows), the archive arrays, and memory sections under tags. Semantic retrieval over the notes replaces them. Old archives still import and their memory arrays are ignored. Supersedes ADRs 006, 007, 008, 014 and 020. |
| 034 | Implemented, pending end review | Name the app A Simple Local Brain. Keep the bundle identifier, the Keychain service, the archive's `format` value and the project name, because installed apps, saved settings and existing archives depend on them. |
| 035 | Implemented, pending end review | One `AppModel` composes the app, and one `NoteLibrary` holds the notes and tags every section shows and makes every change to them. Sections no longer load and refresh their own copies. The answer pipeline is a separate `AnswerEngine` without interface state. |
| 036 | Implemented, pending end review | Schema version 8 replaces the copied keyword index with one that reads the notes table and includes titles, weighted above text. It follows SQLite row IDs, so the database must never be vacuumed. |
| 037 | Implemented, pending end review | Keep one editor draft in the database. Supersedes the in-memory drafts of ADR 019. |
| 038 | Implemented, pending end review | Search in Notes compares words with the loaded notes instead of using the full-text index, so it also finds parts of words and languages without spaces. |
| 039 | Implemented, pending end review | Open every note in the one editor. The read-only original view is gone, and the Word Cloud offers only notes whose revision it read. |
| 040 | Implemented, pending end review | The dataset generation check protects only work that can span an import: answers and indexing. Edits are protected by the note's revision and update time, and other changes by foreign keys. |

ADR-000 alternatives: feature-first rapid prototyping, accepting generated code merely because it compiles, or introducing a heavyweight architecture upfront. Rejected because they undermine maintainability or simplicity. Consequences: human review, explicit quality gates, smaller scope, deliberate exceptions documented. For all future ADRs record context, decision, alternatives, rationale, consequences, status and superseded records. Do not silently rewrite accepted decisions.

## 20. Open decisions and risks

| ID | Open item | Resolution / gate |
|---|---|---|
| O-01 | Exact OS/SDK, Apple Intelligence availability and model quality | Simulator observations in G1, deployment target in G2, reference-device evidence tracked separately |
| O-02 | FTS ranking and context limits | G5 behavior recorded in ADR-021. Reference-device and retrieval quality thresholds remain open |
| O-03 | Stale memory cleanup and source deletion cascade | G4 implementation recorded in ADR-020 |
| O-04 | Foreground pause/cancel, thermal policy, atomic work unit | G1/G4 device experiments |
| O-05 | Native navigation and detailed UI | G2 shell established, review completed workflows at end |
| O-06 | Archive schema and validation limits | G6 behavior recorded in ADR-022 |
| O-07 | File protection class, backup exclusion, OS keyboard boundary | Verify G1/G6 |
| O-08 | Model identity availability, extraction schema, prompt and validation | G1/G4 |
| O-09 | Follow-up context bounds and unavailable historical citations | G5 behavior recorded in ADR-021 |
| O-10 | Performance and AI quality thresholds | Approve before release when reference-device evidence is available |
| O-11 | License, CI, formatter and App Store compliance | MIT proposed in ADR-023. CI, formatter and distribution verification remain open |

Key risks: limited model context and hallucination; inadequate retrieval of paraphrases; thermal throttling and OS interruption; stale derived data after edits; archive exposure and malformed imports; unavailable model; AI-generated complexity. Mitigate through bounded retrieval, authentic sources, explicit processing, transactional provenance, atomic replacement import, availability states and review gates. If a provider is unavailable or returns an invalid response, preserve the draft or pending source and show a recoverable error. Deterministic search remains usable.

## 21. Reference material and review protocol

Official references to consult during implementation (links are reference pointers, not claims of current verification): [Apple HIG](https://developer.apple.com/design/human-interface-guidelines/), [Swift API Design Guidelines](https://www.swift.org/documentation/api-design-guidelines/), [Foundation Models](https://developer.apple.com/documentation/foundationmodels), [Apple Intelligence requirements](https://support.apple.com/en-us/121115), [Background Tasks](https://developer.apple.com/documentation/backgroundtasks), [Apple platform security](https://support.apple.com/guide/security/welcome/web), [App Store review guidelines](https://developer.apple.com/app-store/review/guidelines/).

Review protocol: use this document and AGENTS.md while implementing each slice. Record assumptions, deviations, requirement changes and evidence with the relevant pull request. The owner reviews the complete stack and decides on merge and release.

**Revision history:** 0.16.0 — launch audit: new name, reorganized source, note search, draft recovery, searchable titles, privacy policy and App Store assets.

0.15.0 — removed memories and their processing.

0.14.0 — added an on-device vector index and a hybrid retrieve-and-re-rank Ask pipeline, with a Search Index section in Model.

0.13.0 — rebuilt Ask around channels with a chat layout, source excerpts that open the original note, note-scoped channels, an Ask button on notes, and question-driven retrieval.

0.12.0 — added Notes with optional title and tag, a Tags section, a standalone Word Cloud section, and a provider test in Model.

0.11.2 — configured the App Store Connect bundle ID, app icon, and TestFlight build metadata.

0.11.1 — protected unsaved entry edits, ranked distinct sources before limiting retrieval, retained visible provider field labels, and improved saved-entry legibility. 0.11.0 — added a native Word Cloud in Memory with term connections and original-entry links.

0.10.0 — added explicit user-configured model endpoints alongside Apple Foundation Models and updated the privacy boundary.

0.9.1 — recorded release review preparation, distribution assumptions and remaining physical-device evidence.

0.9.0 — recorded full archive replacement, the JSON portability format, and privacy verification limits.

0.8.0 — recorded local keyword search, Ask synthesis and historical source handling.

0.7.0 — recorded explicit Memory consolidation, schema migration, and model verification limits.

0.6.0 — recorded autopilot authorization, end review, and the Capture and durable storage implementation.

0.5.1 — recorded the G2 native shell, project tooling and visual simulator observations.

0.5.0 — set visual iPad Simulator verification as the feature development workflow and removed unit and integration tests from the plan.

0.4.0 — confirmed that users choose the destination for manual exports.

0.3.0 — changed import to full replacement and confirmed that saved Ask history remains intact after source edits or deletions.

0.2.0 — approved simulator-first feasibility, clarified stale and read-only memories, added persistent Ask history with follow-ups, and adopted merge import with memory regeneration.

0.1.0 — consolidated discovery, superseded iPhone-first and voice capture, narrowed to text-only iPad memory engine, established engineering constitution and human-controlled delivery. No code or tests executed.
