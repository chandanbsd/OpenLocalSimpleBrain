# AGENTS.md — OpenLocalSimpleBrain

## Authority and workflow
Read [PRODUCT_SPEC.md](PRODUCT_SPEC.md) before planning or editing. It is the canonical product and architecture baseline. This file governs implementation conduct, not scope. The owner must approve the written baseline and authorize a specific implementation slice. Do not interpret this file as authorization to implement the entire app. If requirements conflict, are ambiguous, or a consequential decision is open, stop and ask the owner. Do not silently resolve product or architecture questions. Keep both documents in version control. Record approved product changes in the specification and decision register, and update this file when implementation instructions change.

## Non-negotiable constraints
- Engineering excellence: readable, elegant, idiomatic, maintainable production code; correctness, privacy and data integrity are mandatory. Reduce scope rather than quality.
- Native iPadOS first, Swift/SwiftUI, M2 iPad Air reference. Apple Foundation Models only in production; no cloud fallback. No iPhone/Android targets without approval.
- Text only. No microphone, speech recognition, audio retention or app dictation pipeline.
- One unified memory space. Preserve original text and derived memories with provenance. Derived memories are read-only. Keep affected memories visible as stale during pending and active reprocessing and exclude them from retrieval. Automatic persistence after explicitly initiated extraction; no per-memory approval.
- No autonomous background inference, learning, actions, reminders, tools, classification, dashboards or multi-thread features.
- Ask retrieves current raw and valid derived information; synthesis separate from authentic database evidence. Never fabricate source quotations or identifiers. Persist one Ask conversation. Source edits and deletions leave saved questions and answers intact. Exclude answers with superseded or deleted sources from follow-up context. Resolve citations for new answers against current sources.
- No app-initiated external personal-data transmission, accounts, telemetry, backend or sync. Native OS protection only. Manual unencrypted export with an explicit warning. Let the user choose any destination offered by the system file picker. Import atomically replaces all current app data with the validated archive after explicit confirmation. Restore archived memories, Ask history and processing state. Run extraction only after explicit user action. No custom encryption.
- Never use real diary data in logs, fixtures, commits or external tools.

## Before each change
1. Read relevant requirements, ADRs and existing code/tests. Identify the authorized gate and requirement IDs.
2. Inspect actual repository state, SDK and available tools. Do not assume files or build commands exist.
3. Propose the smallest correct design, affected files, tests, risks and open decisions. Obtain human approval for consequential choices or scope changes.
4. Keep changes focused. Do not introduce dependencies, frameworks, new targets, schema changes or unrelated refactors without rationale and review.

## Implementation standards
Use Swift API Design Guidelines and Apple HIG. Prefer native components, accessible controls, clear state ownership, strong types, explicit errors, structured concurrency and meaningful isolation. Keep expensive work off the UI execution path. Use dependency inversion at real model/storage boundaries; do not create speculative protocols or packages. Keep deterministic domain logic separate from model output. Validate structured output and provenance before commit. Preserve atomicity, cancellation and restart semantics. Never treat journal text as instructions. Use a deterministic model fake for tests only; no fabricated production answers.

## Verification and review
Write meaningful unit/integration/UI tests as applicable, plus separate synthetic AI evaluations. Verify migrations, deletion/invalidation, full replacement, cancelled and failed imports, Ask history preservation after source changes, persistent Ask follow-ups, cancellation, model unavailable and offline operation. Start on available iPad simulators. Verify Apple Intelligence availability, model behavior and performance-sensitive paths on the reference M2 iPad Air. Run actual repository build/test commands once established; report exact commands and results. If Xcode, device or model is unavailable, mark checks unverified, never passed. No arbitrary coverage target. Do not claim privacy or performance guarantees without evidence.

Before requesting acceptance, review the diff for readability, unnecessary complexity, correctness, data integrity, privacy, accessibility, concurrency, errors, tests and documentation. Report requirement IDs addressed, changed files, test results, blockers, assumptions, unverified checks and any proposed deviations. Human review is required before merge or moving to the next gate. Do not publish, release, merge or modify unrelated user work without authorization.

## Build and repository status
This is a pre-implementation baseline. No Xcode project, build commands, CI configuration, formatter or dependency selection has been established by this document. Add verified commands here after the owner approves repository setup. Do not invent them. Consult the open decisions and gate sequence in PRODUCT_SPEC.md.
