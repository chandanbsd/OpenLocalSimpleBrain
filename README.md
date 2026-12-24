# A Simple Local Brain

An iPad app for writing notes and asking questions about them. Your notes and answers live in the app's own storage on the iPad.

![Asking about notes, with the sources of the answer](AppStore/Screenshots/plain/01-ask.png)

- **Notes** saves text with an optional title and tag. Search covers every title and word, and unsaved writing comes back if the app closes.
- **Tags** groups notes under names you create.
- **Word Cloud** shows the words that recur, the words around them and their notes. It is computed on the iPad.
- **Ask** answers questions from your notes in a General channel or in channels you limit to chosen notes. Each answer shows the passages it used and opens the original note.
- **Model** selects Apple Foundation Models or a compatible endpoint you configure, tests it, and manages the on-device search index.
- **Data** exports everything to a file and restores it.
- **About** holds the privacy policy and version.

The repository, the Xcode project and the bundle identifier keep their original name, OpenLocalSimpleBrain.

## Run locally

Open `OpenLocalSimpleBrain.xcodeproj` in Xcode, select the shared `OpenLocalSimpleBrain` scheme and run on an iPad simulator. The deployment target is iPadOS 26.0. See [AGENTS.md](AGENTS.md) for the command-line steps and the layout of the source.

Notes, tags, search, the Word Cloud and archives work without a model. Answers use Apple Foundation Models by default, or an OpenAI-compatible endpoint given a base URL, a model ID and an optional API key. The app never downloads a model itself. The one exception is Apple's search model, which the system fetches only when you tap Download Search Model. For Simulator development, enter `http://127.0.0.1:11434/v1` and a model already installed in Ollama.

## Privacy

See the [privacy policy](PRIVACY.md). Notes are stored under iPadOS file protection and left out of backups. Nothing is sent anywhere unless you set up and approve a custom endpoint. Exported archives are not encrypted.

[PRODUCT_SPEC.md](PRODUCT_SPEC.md) documents the archive format, design decisions, simulator observations and remaining release checks. [AppStore/LISTING.md](AppStore/LISTING.md) holds the store copy and assets.

## License

See [LICENSE](LICENSE) for the MIT terms.
