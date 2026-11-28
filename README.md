# OpenLocalSimpleBrain

An iPad app for saving original text, extracting memories when you ask it to, and revisiting what you wrote. Your journal and Ask history live in the app’s local store.

- **Capture** saves original text and lets you edit or delete it.
- **Memory** processes pending entries on request and shows each memory with its source.
- **Ask** searches current originals and valid memories. Generated answers cite original entries you can open.
- **Data** exports a portable archive to the Files destination you choose. Restoring an archive replaces the local journal after confirmation.

## Run locally

Open `OpenLocalSimpleBrain.xcodeproj` in Xcode, select the shared `OpenLocalSimpleBrain` scheme and run on an iPad simulator. The deployment target is iPadOS 26.0. See [AGENTS.md](AGENTS.md) for the command-line build and launch steps.

Capture, keyword search, inspection and archives work independently of the model. Extraction and generated answers require the on-device Apple Foundation Models runtime. The Debug simulator build can run a visibly labeled synthetic model with an isolated journal for visual walkthroughs.

## Privacy and portability

The app uses an iPadOS-protected local SQLite store and marks its journal directory for automatic backup exclusion. Exported JSON archives are unencrypted. The Files provider you choose controls the stored copy. System keyboards and dictation operate under their own privacy settings.

[PRODUCT_SPEC.md](PRODUCT_SPEC.md) documents the archive format, implementation choices, simulator observations and remaining release checks.

## License

See [LICENSE](LICENSE) for the MIT terms.
