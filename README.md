# OpenLocalSimpleBrain

An iPad app for saving original text, extracting memories when you ask it to, and revisiting what you wrote. Your journal and Ask history live in the app’s local store.

- **Capture** saves original text and lets you edit or delete it.
- **Memory** processes pending entries on request, shows each memory with its source, and offers a Word Cloud with related words and original entries.
- **Ask** searches current originals and valid memories. Generated answers cite original entries you can open.
- **Data** exports a portable archive to the Files destination you choose. Restoring an archive replaces the local journal after confirmation.
- **Model** selects Apple Foundation Models or a compatible endpoint you configure.

## Run locally

Open `OpenLocalSimpleBrain.xcodeproj` in Xcode, select the shared `OpenLocalSimpleBrain` scheme and run on an iPad simulator. The deployment target is iPadOS 26.0. See [AGENTS.md](AGENTS.md) for the command-line build and launch steps.

Capture, keyword search, inspection and archives work independently of the model. Extraction and generated answers use Apple Foundation Models by default. You can opt into an OpenAI-compatible endpoint using a base URL, model ID and optional API key. The app never downloads a model. For local Simulator development, enter `http://127.0.0.1:11434/v1` and a model already installed in Ollama. The Debug simulator build can run a visibly labeled synthetic model with an isolated journal for visual walkthroughs.

## Privacy and portability

The app uses an iPadOS-protected local SQLite store and marks its journal directory for automatic backup exclusion. Exported JSON archives are unencrypted. The Files provider you choose controls the stored copy. When you enable a custom endpoint, that endpoint can receive bounded journal excerpts and relevant Ask context for the inference actions you start. Endpoint credentials remain in device-only Keychain. System keyboards and dictation operate under their own privacy settings.

[PRODUCT_SPEC.md](PRODUCT_SPEC.md) documents the archive format, implementation choices, simulator observations and remaining release checks.

## License

See [LICENSE](LICENSE) for the MIT terms.
