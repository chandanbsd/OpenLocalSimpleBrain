# App Store listing

Copy and assets for A Simple Local Brain 1.0.0. Bundle ID `com.chandanbsd.open-local-simple-brain`, App Store Connect app 6844815916.

## Text

**Name** (30 characters at most)

> A Simple Local Brain

**Subtitle** (30 at most)

> Private notes you can ask

**Promotional text** (170 at most)

> Write down anything, then ask about it later. Answers come from your own notes, show where they came from, and are made on your iPad.

**Keywords** (100 bytes at most)

> journal,diary,offline,memory,AI,assistant,search,thoughts,ideas,on-device,log,recall,write,knowledge

**Description** (4,000 at most)

> A Simple Local Brain is a quiet place to write things down and a simple way to get them back.
>
> Write whatever you want to remember: a repair that worked, a gift idea, how you slept, what the vet said. Weeks later, ask in your own words. The answer comes from your notes and shows the exact passages it used, so you can check it and open the original.
>
> ASK YOUR NOTES
> • Ask a question and get a short answer with its sources.
> • Create a channel for one topic and limit it to the notes you choose.
> • If your notes don't hold the answer, the app says so.
>
> WRITE WITHOUT FUSS
> • Titles and tags are optional.
> • Unsaved writing comes back if the app closes.
> • Search every title and every word.
>
> SEE WHAT KEEPS COMING UP
> • The Word Cloud shows the words you return to and the notes behind them.
>
> PRIVATE BY DESIGN
> • Notes are stored on your iPad. There is no account, no advertising and no tracking.
> • Answers use Apple's on-device model.
> • Export everything to a file you control, and restore it whenever you like.
>
> BRING YOUR OWN MODEL
> • Prefer another model? Connect a compatible server, such as Ollama on your own computer. The app asks before it sends anything and always shows where questions go.
>
> Answers need an iPad that supports Apple Intelligence with it turned on, or a model server you set up. Writing, tags, search, the Word Cloud and archives work on any iPad with iPadOS 26. Generated answers can be wrong, so check the sources for anything important.
>
> Free and open source.

**What's New**

> The first release.

## Details

| Field | Value |
|---|---|
| Primary category | Productivity |
| Secondary category | Lifestyle |
| Price | Free, no in-app purchases |
| Devices | iPad, iPadOS 26.0 or later |
| Copyright | Year and name of the rights holder, to be filled in by the owner |
| Support URL | https://github.com/chandanbsd/OpenLocalSimpleBrain/issues |
| Privacy policy URL | https://github.com/chandanbsd/OpenLocalSimpleBrain/blob/main/PRIVACY.md (works once this is on `main`) |
| Encryption | Already declared as exempt in `Info.plist` |

**App privacy.** Suggested answer: Data Not Collected. The developer and its partners receive nothing. A custom endpoint is chosen, entered and approved by the user, and its operator is not the developer's partner. The owner should confirm this reading of Apple's definitions before submitting.

**Age rating.** The app has no objectionable content, web browsing or user-to-user features. Answer the questions about AI-generated text according to the form's current wording.

**Notes for App Review**

> No account is needed. To try the app, tap the pencil and save a few notes, then open Ask > General and ask about them.
>
> Answers use Apple Foundation Models, so they need a device with Apple Intelligence turned on. Without it, the app explains why and the magnifying glass next to the question field still searches the notes.
>
> The Custom Endpoint option in Model is for people who run their own model server. It is off by default. Before it is used, the app names the address, says what will be sent and asks for permission. The local network permission is requested only for this.
>
> The privacy policy is in the app under About.

## Assets

| Asset | Files | Format |
|---|---|---|
| Screenshots with captions | `Screenshots/captioned/01` to `07` | 2752 × 2064 PNG without alpha, for the 13-inch iPad slot |
| The same screens without captions | `Screenshots/plain/01` to `07` | 2752 × 2064 PNG without alpha |
| App preview | `Preview/app-preview-ipad-13.mp4` | 1600 × 1200, 27 seconds, 30 fps, H.264, silent stereo track |

App Store Connect scales the 13-inch set for smaller iPads. All notes shown are invented.

**Know this before uploading.** The Mac used for these captures could not run Apple's on-device model. The answers were written by a local Gemma 3 4B model through the app's Custom Endpoint. They are real, unedited output of the app's own pipeline. The screenshots were then taken with Apple Foundation Models selected, which is the state a new user sees. Waiting time is cut from the preview. To show Apple's model instead, retake the Ask, channel and dark screenshots and the preview on an iPad with Apple Intelligence.

**Retaking them**

1. `python3 AppStore/make_demo_journal.py demo-journal.json`, then restore the file with Data > Restore from Archive.
2. Capture at 2752 × 2064 on a 13-inch iPad Pro in landscape. In a simulator, choose Settings > Multitasking & Gestures > Full Screen Apps to hide the window handle.
3. Name the captures as in `compose_screenshots.swift` and run `xcrun swift AppStore/compose_screenshots.swift <folder>`.

## Before submitting

- [ ] Ask several questions on a physical iPad with Apple Intelligence. Its answers and speed have not been checked with this version.
- [ ] Download the search model on that iPad and confirm that notes are indexed. The simulator cannot load it.
- [ ] Confirm that the name is available. App Store Connect checks this when the record is renamed.
- [ ] Decide on the Home Screen label. iPadOS shortens the full name to “ASimpleLoca…”. `INFOPLIST_KEY_CFBundleDisplayName` in `Configuration/App.xcconfig` changes only the label.
- [ ] Try a connection to a server on the local network, including the permission prompt.
- [ ] Walk through the app with VoiceOver.
