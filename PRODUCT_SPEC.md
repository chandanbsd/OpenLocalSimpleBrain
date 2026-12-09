# OpenLocalSimpleBrain
## Product vision, MVP requirements & technical architecture

**Version:** 0.11.2 · **Date:** 2026-12-08 · **Status:** First TestFlight build uploaded

**Audience:** Project owner, human contributors and Codex. **Canonical source:** this Markdown document. Companion: [AGENTS.md](AGENTS.md).

This document consolidates the discovery discussions. Use visual iPad Simulator verification during feature development and track reference-device evidence separately. The owner authorized continuing through the MVP in autopilot, documenting assumptions and deviations in the relevant stacked pull requests and deferring owner review to the complete stack.

## 1. Executive summary

Build an exceptionally well-engineered, private personal memory engine for iPad. The user enters arbitrary text, saves it locally, explicitly initiates memory extraction, inspects what was extracted, and asks questions over their accumulated information. Answers distinguish generated synthesis from authentic original evidence. The product is free, open source and noncommercial. It solves the owner's own problem, not a market opportunity.

**The MVP:** Tell it anything. Let it remember. Ask it later. See what it knows and why.

```mermaid
flowchart LR
 A[Enter text] --> B[Persist original]
 B --> C[Explicit consolidation]
 C --> D[Persist derived memories]
 B --> E[Retrieve relevant evidence]
 D --> E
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
| Text capture through system keyboard | App audio recording, transcription, microphone permissions |
| One unified capture and memory space | Threads, projects, isolation, topic classification |
| Durable original text and derived memories | Learning preferences, skills, model training |
| Explicit cancellable consolidation | Autonomous or scheduled background inference |
| Inspect all stored memories | Direct memory editing, mandatory approvals |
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

Capture holds original entries, Memory shows what the system extracted, and Ask shows the conversation and evidence. The native sidebar provides these three destinations, plus Data for archives and Model for provider settings. Memory also offers a Word Cloud for exploring words and the original entries they appear in.

Word Cloud shows a grid of native SwiftUI word controls sized by entry frequency. Selecting a word shows related words ranked by how many entries contain both terms, and the original entries containing the selected word. A related word opens its own connections. Entry links reopen the exact saved revision in the shared read-only original view. The cloud is computed locally when opened, using up to the last 500 entries and up to 12,000 characters and 256 candidate terms per entry. It filters common English filler words and numeric-only tokens. These relationships reflect co-occurrence, and languages without whitespace boundaries need further evaluation. The cloud works before memory extraction and requires no model, network, archive or schema changes.

```mermaid
flowchart LR
 subgraph Capture
 A[Text editor] --> B[Save]
 B --> C[Chronological entries]
 C --> D[Edit or delete]
 end
 subgraph Memory
 E[Pending count] --> F[Process memories]
 F --> G[Progress and cancel]
 G --> H[Inspectable memory list]
 end
 subgraph Ask
 I[Question] --> J[Synthesis]
 J --> K[Original evidence]
 K --> L[Open source entry]
 end
 C --> E
 C --> I
 H --> I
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

Memory view: show pending count, explicit process control, actual completed work, cancel, errors and all persisted extracted memories with source links and validity status. Ask view uses one persistent conversation with contextual follow-ups. Show the question, generated synthesis, then original source text with dates and links. Empty states and unavailable model states must be clear. No simulated progress or fake source quotes. Support VoiceOver, Dynamic Type, keyboard navigation, focus, portrait/landscape and supported window sizes. Avoid custom controls where native controls suffice.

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

Save acknowledgment follows durable commit. Preserve accepted text exactly. A draft needs at least one non-whitespace character. Failed saves retain the draft for retry, and changing destinations retains the draft while the current window is open. Capture timestamp and time zone support later local analysis without analytics instrumentation.

### Consolidation

```mermaid
stateDiagram-v2
 [*] --> Idle
 Idle --> Running: Explicit start
 Running --> Completed: All selected work committed
 Running --> Paused: Cancel / leave / resource limit
 Running --> Failed: Recoverable failure
 Paused --> Running: Explicit resume
 Failed --> Running: Explicit retry
 Completed --> Idle
```

The foreground Memory action selects up to 20 pending entries at a time, oldest first, with one inference operation at a time. Long entries are read in bounded chunks. The store commits one complete source revision at a time and leaves interrupted work pending. Cancellation requests cooperative interruption and stops subsequent work. The processor pauses when the app becomes inactive or reaches serious or critical thermal state. Progress counts committed entries. Starting another batch requires a new user action. Physical-device lifecycle and thermal behavior remain unverified.

### Editing and deletion

```mermaid
flowchart TD
 A[Original entry revision 1] --> B[Derived memory references revision 1]
 A --> C[User edits original]
 C --> D[Save revision 2]
 D --> E[Mark dependent memories stale immediately]
 E --> J[Show stale memories in Memory]
 E --> F[Offer explicit update]
 F --> G[Regenerate and persist valid memory]
 D --> H[Current raw text searchable immediately]
 E --> I[Exclude stale memory from answers]
```

Users can edit or delete original entries. Derived memories are read-only, including deletion. An edit increments the source revision, which makes previously derived memories stale in the same transaction. Keep stale memories visible and labeled in Memory while reprocessing is pending or running. Exclude them from retrieval and Ask context. Offer explicit reprocessing. Successful reprocessing replaces the stale records for that source in the same transaction as the new processing checkpoint.

Deleting an original removes its dependent memories and processing checkpoint through SQLite foreign keys. Each G4 memory has one source entry and revision. Preserve saved Ask history across source edits and deletions. Saved answers may still contain information from an edited or deleted entry. Existing external exports cannot be recalled.

### Ask

```mermaid
sequenceDiagram
 actor U as User
 participant R as Retrieval
 participant D as Local stores
 participant M as On-device model
 U->>R: Question
 R->>D: Search current originals and valid memories
 D-->>R: Ranked candidates and source IDs
 R->>M: Bounded context and question
 M-->>R: Synthesis and referenced IDs
 R->>D: Resolve and validate original evidence
 D-->>R: Authentic current source text
 R-->>U: Synthesis then original evidence
```

Retrieve unprocessed raw entries as well as valid derived memories. Never require consolidation to find recently saved text. Use a bounded context budget; do not send the entire journal. Distinguish intent, preference, observation and confirmed event. If evidence is absent or conflicting, state uncertainty rather than invent facts. Original evidence comes from database records, not model-generated quotations. Validate IDs against supplied candidates and current revisions. This guarantees authentic displayed text, not the correctness of the model's interpretation. Treat journal content as data, not executable instructions. No tools or actions.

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

Original text is authoritative. Derived memories are persistent, inspectable and regenerable; indexes are replaceable infrastructure. A future model can regenerate memories from the same original data, but no full regeneration UI is required now. Do not silently regenerate on OS/model updates.

Proposed logical schema (not SQL DDL):

| Record | Fields / constraints |
|---|---|
| Entry | Stable UUID, text, createdAt, captureTimeZone, updatedAt, revision; current text authoritative |
| Memory | Stable UUID, extracted text, createdAt, validity, pipelineVersion, modelIdentity if available |
| MemorySource | Memory ID, entry ID, source revision; at least one valid source per valid memory |
| ProcessingState | Entry ID, source revision, state, last successful processing time, pipeline version, bounded error code |
| Ask turn | Proposed stable UUID, question, synthesis, timestamps and source entry IDs with revisions |
| SearchIndex | Derived index of current entries and valid memories; rebuildable |
| Settings | Minimal local configuration and schema version |

```mermaid
erDiagram
 ENTRY ||--o{ MEMORY_SOURCE : supports
 MEMORY ||--|{ MEMORY_SOURCE : cites
 ENTRY ||--o{ PROCESSING_STATE : tracks
 ENTRY {
  string id PK
  string text
  int revision
  datetime createdAt
  datetime updatedAt
  string captureTimeZone
 }
 MEMORY {
  string id PK
  string text
  string validity
  string pipelineVersion
 }
 MEMORY_SOURCE {
  string memoryId FK
  string entryId FK
  int sourceRevision
 }
```

Proposed identity scheme: stable UUIDs for entries and memories. Entries keep their UUID across edits. Memories link to source entry UUIDs and revisions. Export and restore preserve archived UUIDs and provenance. Regenerated memories receive fresh UUIDs.

Invariants: stable IDs; transactional changes; no valid memory referencing absent or obsolete source; no duplicate processing output on retry; raw text remains independent of extraction; index rebuild cannot alter durable data; no unnecessary device identifiers, location or input modality. Capture metadata supports future local dashboards without collecting telemetry. Use versioned database migrations. Revision checks protect mutations against stale editors.

## 11. Retrieval and model strategy

Start with deterministic full-text retrieval over original entries and derived memories, then resolve memory hits to original evidence, deduplicate, rank and fit a bounded context. Exact ranking, chunking, extraction prompt and token budget are feasibility outputs. Evaluate paraphrases and cross-date recall; add local semantic retrieval only if necessary and approved. Do not confuse an inspectable memory map with a mandatory graph database. Keep extraction structured and validated; malformed model output is a recoverable failure, not a reason to commit invalid data. Avoid repeated model passes without measured value. Stream answers only if it improves UX and does not undermine source validation. Model weights are unchanged; knowledge accumulation is not behavioral learning.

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
OpenLocalSimpleBrain-backup.json
  format       "OpenLocalSimpleBrain"
  version      1
  exportedAt   Seconds since 2001-01-01T00:00:00Z
  sha256       Lowercase SHA-256 of the decoded payload bytes
  payload      Base64-encoded UTF-8 JSON with entries, memories, processing, history
```

The payload contains arrays of originals, single-source memories with revisions, processing checkpoints, and Ask turns with historical source references. UUIDs remain stable, and record dates use the same seconds-since-2001 convention. Device-specific model settings and API keys live in Keychain and are outside the journal archive. The archive excludes derived search indexes. Use an uncompressed JSON envelope instead of the proposed ZIP to avoid an archive dependency and archive extraction. The full file limit is 64 MiB. Checksums detect accidental changes. The user sees an unencrypted-archive warning before selecting a destination. The app creates an in-memory snapshot, and the system file exporter handles writing it to the chosen provider.

| Payload array | Object keys |
|---|---|
| `entries` | `id`, `text`, `createdAt`, `captureTimeZone`, `updatedAt`, `revision` |
| `memories` | `id`, `text`, `createdAt`, `sourceID`, `sourceRevision`, `pipelineVersion` |
| `processing` | `entryID`, `revision`, `processedAt`, `pipelineVersion` |
| `history` | `id`, `question`, `answer`, `createdAt`, `citations` |

IDs are UUID strings, revisions are positive integers, and pipeline versions and capture time zones are strings. Each `citations` item contains `entryID`, `revision`, and the original `createdAt`. Dates are JSON numbers. Unknown archive versions require an explicit format update before import.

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

Import restores the archive as the whole local dataset. It replaces entries, memories, provenance, processing state and Ask history. Local records absent from the archive are removed. Restore archived memories with their original source revisions so the app derives validity against the restored source. Pending work remains pending and requires explicit processing. Rebuild the search index through SQLite triggers and check it before commit. Clear drafts and cached views when replacement succeeds. An in-process dataset generation prevents an operation based on the old journal from writing into the replacement.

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
| FR-004 | Explicit consolidation | Saving/idle/relaunch never initiates extraction; explicit control does |
| FR-005 | Automatic persistence | Valid extraction results commit without per-memory approval and survive relaunch |
| FR-006 | Visibility | Every persisted memory is inspectable with source references and validity |
| FR-007 | Original editing | Edited text persists, affected memories stay visible as stale during pending and active reprocessing, and Ask excludes them |
| FR-008 | Original deletion | Deleted source content and dependent retrieval data no longer appear in new Ask results. Saved Ask history remains visible |
| FR-009 | Read-only memories | Users cannot directly edit or delete derived memories |
| FR-010 | Unprocessed retrieval | Relevant newly saved text can be retrieved before consolidation |
| FR-011 | Cross-entry recall | Dog fixture retrieves relevant evidence across Monday, Tuesday, Friday |
| FR-012 | Synthesis | Answer reflects evidence and uncertainty without unsupported conclusions |
| FR-013 | Original evidence | Displayed excerpts resolve to actual current database text and source IDs |
| FR-014 | Cancel and recover | Cancel/termination preserves committed units and raw data; no automatic restart |
| FR-015 | Export | After acknowledging the warning, the user can save all durable records in a documented open format to any destination offered by the system file picker |
| FR-016 | Replacement import | After validation and explicit confirmation, the archive replaces all local app data. Cancellation or an invalid archive leaves existing data intact |
| FR-017 | Model unavailable | Capture, edit, inspection, export and deterministic search remain usable; AI actions explain unavailability |
| FR-018 | Ask history and follow-ups | Questions and answers survive relaunch and source edits or deletions. Follow-ups use eligible prior context and cite current evidence |
| FR-019 | Model provider | Apple Foundation Models is the default. Users can opt into a compatible endpoint using a base URL, model ID and optional key. |
| FR-020 | Word Cloud | Memory opens a native, locally computed word cloud. Selecting terms shows co-occurrences and linked originals, including entries that have never been processed. |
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
| 006 | Accepted | Explicit memory consolidation, cancellable; no autonomous background inference. Foreground-only lifecycle details proposed. |
| 007 | Accepted | Preserve originals and derived memories independently; provenance and future regeneration. |
| 008 | Accepted | Automatic memory persistence and visibility. Users cannot directly edit or delete memories. Source edits offer explicit reprocessing. |
| 009 | Accepted | Ask retrieves unprocessed and processed information; synthesis separate from original evidence. |
| 010 | Accepted | OS-native protection only; no app-level encryption; no automatic cloud sync. |
| 011 | Superseded by ADR-017 | Manual unencrypted export with warning and merge import. |
| 012 | Accepted | Free and open source, noncommercial; no ads/account/analytics/backend. |
| 013 | Accepted | No behavioral learning, actions, reminders or skills in MVP. |
| 014 | Partially accepted | Affected memories stay visible as stale during pending and active reprocessing and are excluded from Ask. Cleanup and the source deletion cascade remain under review. |
| 015 | Proposed | Foreground-only incremental consolidation, resource safeguards and explicit resume. |
| 016 | Accepted | Persist one Ask conversation across launches and use eligible prior turns for follow-ups. Source edits and deletions leave saved questions and answers intact. |
| 017 | Accepted | Manual unencrypted export with warning. Import restores the full archive and replaces current app data after validation and explicit confirmation. |
| 018 | Accepted | Users choose any system file picker destination for manual exports, including iCloud Drive and other Files providers when available. |
| 019 | Implemented, pending end review | Use platform SQLite with actor isolation, versioned schema and native protection, preserving exact accepted text. Keep drafts in memory and apply revision checks to edits and deletions. |
| 020 | Implemented, pending end review | Use single-source memory records, revision-derived validity, and a transactional per-entry checkpoint. A successful replacement retires stale records. Foreground queues stop on cancellation, inactivity or high thermal state. |
| 021 | Implemented, pending end review | Use FTS5 and bounded local context for Ask. Persist completed turns and source revisions. Resolve original evidence from the database and leave historical text intact across source changes. |
| 022 | Implemented, pending end review | Use a versioned, uncompressed JSON archive capped at 64 MiB and checked with SHA-256. The system picker provides destinations, and import replaces the complete dataset atomically after validation and confirmation. |
| 023 | Implemented, pending end review | Propose MIT for source distribution and bundle the app’s privacy manifest. Keep actual distribution and platform validation pending end review. |
| 024 | Implemented, pending end review | Keep Apple Foundation Models as the default and add explicit, user-configured OpenAI-compatible endpoints. Store endpoint settings in device-only Keychain and never download models or switch providers automatically. |
| 025 | Implemented, pending end review | Compute a bounded word cloud and word co-occurrences from original entries. Use native SwiftUI navigation and resolve original revisions before opening them. |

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

**Revision history:** 0.11.2 — configured the App Store Connect bundle ID, app icon, and TestFlight build metadata.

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
