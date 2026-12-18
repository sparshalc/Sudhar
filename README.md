<p align="center">
  <img src="docs/images/icon.png" width="112" alt="">
</p>

<h1 align="center">Sudhar · सुधार</h1>

<p align="center">
  Write better English in any Mac app.<br>
  <em>Sudhar</em> is Nepali for “improvement”.
</p>

Select text in any app, press **⌥⇧R**, and a small popup under the menu bar shows a clearer, more natural version. Review it, press Return to copy, and paste it where you need it. Your original text is never changed.

<p align="center">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="docs/images/popup-dark.png">
    <img src="docs/images/popup-light.png" width="480" alt="The popup, with the original sentence, the rephrased sentence, five style buttons and a Copy button">
  </picture>
</p>

- **Five styles:** Clear & Simple, Professional, Casual, Friendly and Concise.
- **Two AI services:** Gemini, which has a free tier, and Claude. You use your own API key.
- **Keyboard first:** every step has a shortcut.
- **History:** results are saved to a file you choose, or not at all.
- **Native and small:** written in Swift and SwiftUI, with no other dependencies.

## Install

Requires macOS 14 or later on a Mac with Apple silicon. With [Homebrew](https://brew.sh):

```sh
brew install --cask sparshalc/tap/sudhar
```

Or download `Sudhar-x.y.z.zip` from the [latest release](https://github.com/sparshalc/Sudhar/releases/latest), unzip it and move `Sudhar.app` to Applications.

Sudhar is not notarized by Apple, so macOS blocks it the first time you open it. Go to System Settings › Privacy & Security and click **Open Anyway**.

To update, run `brew upgrade --cask sudhar`, or download the new release. macOS treats each new version as a different app, so remove Sudhar from the Accessibility list in System Settings and add it again.

### Build from source

You do not need Xcode, only Apple's free Command Line Tools, version 26 or later (`xcode-select --install`). This also works on Intel Macs.

```sh
git clone https://github.com/sparshalc/Sudhar.git
cd Sudhar
./build.sh install
```

This builds the app, copies it to `/Applications` and opens it.

### First launch

1. **Add an API key.** Choose a service, paste your key and press Return.
   - Gemini: [create a key](https://aistudio.google.com/apikey). It can be used for free, with limits.
   - Claude: [create a key](https://platform.claude.com/settings/keys). Usage is paid.
2. **Allow Accessibility access.** Click **Open System Settings** and turn on Sudhar. macOS requires this for reading selected text in other apps.

<p align="center">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="docs/images/setup-dark.png">
    <img src="docs/images/setup-light.png" width="480" alt="The setup popup, with a service menu and a field for the API key">
  </picture>
</p>

## Use

| Keys | Action |
| --- | --- |
| ⌥⇧R | Rephrase the selected text (change it in Settings) |
| Return | Copy the result and close |
| ⌘1 – ⌘5 | Try another style |
| ⌘R | Try again |
| Esc | Close |

Click the menu bar icon to switch the AI service, API key, preferred style or history file, and to open Settings. If the icon is hidden, open the app again to show Settings.

<details>
<summary>See Settings</summary>
<p align="center">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="docs/images/settings-dark.png">
    <img src="docs/images/settings-light.png" width="520" alt="The Settings window, with sections for AI service, rephrasing, history and general options">
  </picture>
</p>
</details>

## Privacy

- **API keys** are stored in the macOS Keychain, which encrypts them. They are never written to a settings file or shown again.
- **Selected text** is sent only to the AI service you chose, and kept in memory only while the popup is open. There is no other server, and no analytics.
- **Free Gemini keys:** under [Google's terms](https://ai.google.dev/gemini-api/terms), Google may use text sent with a free key to improve its products, and human reviewers may read it. Do not use a free key for private or confidential text.
- **History** is a Markdown file, by default `~/Library/Application Support/Sudhar/Sudhar History.md`. It is **not encrypted**. New files are readable only by your user account. Choose another file, or turn history off, in Settings.
- **Clipboard:** some apps, such as browsers and VS Code, do not share their selection directly. For those, Sudhar sends ⌘C, reads the text and restores what was on your clipboard. Clipboard managers may still record the copied text.

## Development

```sh
./build.sh run    # build and open, without installing
./build.sh test   # unit tests
./build.sh icon   # redraw the app icon
```

- `Sources/SudharCore`: AI services, prompts, key storage and history. No UI.
- `Sources/Sudhar`: the app, including the hot key, selection reading, popup and settings.

**Adding an AI service:** implement `RephraseProvider`, using `EventStream` for the request, and add it to `Providers.all`.

**Signing:** by default the app is signed ad hoc, so after every rebuild macOS asks for Accessibility access again, and may ask before letting the app read its saved API key. To avoid this, sign with a certificate:

```sh
CODESIGN_IDENTITY="Apple Development: Your Name (TEAMID)" ./build.sh install
```

## License

[MIT](LICENSE)
