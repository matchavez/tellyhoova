# Tellyhoova 📺

A native macOS app for downloading videos and audio using [yt-dlp](https://github.com/yt-dlp/yt-dlp). Paste a URL, choose a quality preset, and hit **Get** — Tellyhoova handles the rest.

---

## Prerequisites

### yt-dlp

Tellyhoova is a graphical front-end for yt-dlp. **yt-dlp must be installed separately before any downloads will work.**

The easiest way is via [Homebrew](https://brew.sh):

```bash
brew install yt-dlp
```

Tellyhoova automatically detects yt-dlp at the standard Homebrew locations:

| Mac architecture | Default path |
|---|---|
| Apple Silicon | `/opt/homebrew/bin/yt-dlp` |
| Intel | `/usr/local/bin/yt-dlp` |

If you installed yt-dlp somewhere else, update the path in **Settings → Dependencies**.

### ffmpeg (recommended)

Many format merging and post-processing features (thumbnail embedding, metadata, SponsorBlock) require ffmpeg. Install it alongside yt-dlp:

```bash
brew install ffmpeg
```

### System requirements

- macOS 15 Sequoia or later
- Apple Silicon or Intel Mac

---

## Installation

### Homebrew (recommended)

```bash
brew tap matchavez/tellyhoova
brew install --cask tellyhoova
```

### Direct download

Download the latest `.dmg` from the [Releases page](https://github.com/matchavez/tellyhoova/releases/latest), open it, and drag **Tellyhoova.app** to your Applications folder.

### Build from source

1. Clone the repository:

   ```bash
   git clone https://github.com/matchavez/tellyhoova.git
   cd tellyhoova
   ```

2. Generate the Xcode project (requires [XcodeGen](https://github.com/yonaskolb/XcodeGen)):

   ```bash
   brew install xcodegen
   xcodegen generate
   ```

3. Open `Tellyhoova.xcodeproj` in Xcode and run with **⌘R**, or build from the command line:

   ```bash
   xcodebuild -project Tellyhoova.xcodeproj -scheme Tellyhoova -configuration Debug build
   ```

### Gatekeeper warning

Tellyhoova is not signed with an Apple Developer certificate. macOS may block it with one of two messages:

**"Cannot be opened because the developer cannot be verified"** — right-click `Tellyhoova.app` and choose **Open**, then click **Open** in the dialog.

**"Tellyhoova is damaged and can't be opened"** — this is the quarantine flag set by Homebrew on downloaded files. Run this once in Terminal:

```bash
xattr -dr com.apple.quarantine /Applications/Tellyhoova.app
```

To avoid the prompt entirely, install with quarantine disabled from the start:

```bash
brew install --cask --no-quarantine matchavez/tellyhoova/tellyhoova
```

---

## Usage

1. **Paste a URL** into the text field at the top of the window.
2. **Choose a quality preset** from the dropdown menu in the toolbar row.
3. Press **Get** (or **⌘↩**) to start the download.
4. Watch progress in the queue below. Expand the log for detailed yt-dlp output.
5. Press **Show in Finder** to open the download folder when done.

### Playlists

When you submit a playlist URL, Tellyhoova detects the item count and asks whether you want to download the entire playlist or just the first item.

### Automatic retries

YouTube sometimes refuses a valid download with a random **HTTP 403**, a rate limit (429), a server error or a timeout. Tellyhoova retries these up to 3 times, after 3, 8 and 15 seconds. A 403 is retried once only, because a 403 for a geo-blocked or members-only video never clears. yt-dlp picks up the partial file, so a retry doesn't start from zero. The row shows a countdown such as "Retry 1 of 3 in 3s". Press the cancel button on the row to stop retrying. Errors that won't fix themselves, such as a private video or a missing format, fail straight away.

### Updating yt-dlp

The Downloads bar shows your yt-dlp version. When a newer release is out, it reads "yt-dlp 2026.7.4 → 2026.10.26 available" with an **Update** button. One click runs `brew upgrade yt-dlp` for a Homebrew install (or `yt-dlp -U` for a standalone one) and shows the output as it runs. The Update button is disabled while a download is running. When yt-dlp is up to date the button reads **Check for update**, which only asks GitHub and installs nothing. When yt-dlp is missing it reads **Install yt-dlp**. Homebrew builds a fresh Python environment for each yt-dlp version, so Tellyhoova reinstalls Pillow afterwards to keep thumbnail embedding working.

If a download still fails with a 403 after its retry, the row says it may need a newer yt-dlp. An out-of-date yt-dlp is a common cause, but some videos are blocked for good.

### Notifications

Tellyhoova posts a system notification when each download completes. Grant notification permission when prompted, or enable it later in **System Settings → Notifications → Tellyhoova**. Notifications can be turned off in **Settings → Output**.

---

## Quality presets

| Preset | What you get | Plays in QuickTime? |
|---|---|---|
| **QuickTime Compatible** | H.264 video (≤ 1080p) + AAC audio | Yes |
| **Best Quality** | Highest available resolution and bitrate (may be VP9/AV1 at 4K+) | No — use VLC or IINA |
| **Best ≤ 1080p** | Best stream at or below 1080p | No |
| **Best ≤ 720p** | Best stream at or below 720p | No |
| **Best ≤ 480p** | Best stream at or below 480p | No |
| **Audio Only (best)** | Best available audio, no video, source codec as-is (usually Opus) | — |
| **Audio Only (M4A)** | AAC audio in an M4A container, no video, bitrate set by **Settings → Format → Audio bitrate** (128–320 kbps fixed, or V0 best VBR; default 256 kbps) | — |
| **Audio Only (MP3)** | MP3 audio, no video, bitrate set by **Settings → Format → Audio bitrate** (128–320 kbps fixed, or V0 best VBR; default 256 kbps) | — |
| **Custom…** | Enter any yt-dlp `-f` format string | Depends on format |

---

## Settings

Open settings with the **⚙** gear icon in the URL bar, or via **⌘,**.

### Format

- **Quality preset** — choose from the table above, or enter a custom yt-dlp format string.
- **Audio bitrate** — target bitrate for the Audio Only (M4A) and Audio Only (MP3) presets: fixed 128/192/256/320 kbps, or **V0 (best VBR)** — LAME's highest-quality variable bitrate preset (~245 kbps average, but varies with source complexity). Only shown when one of those presets is selected.
- **Embed thumbnail** — writes the video thumbnail into the file (requires ffmpeg).
- **Embed metadata** — writes title, uploader, and other metadata into the file.
- **Remove SponsorBlock segments** — strips sponsored segments using the SponsorBlock database (requires ffmpeg).

### Output

- **Download folder** — where files are saved. Defaults to `~/Downloads`.
- **Filename template** — yt-dlp output template. Default is `%(title)s.%(ext)s`. See the [yt-dlp output template docs](https://github.com/yt-dlp/yt-dlp#output-template) for available fields.
- **Notifications** — toggle completion notifications on or off.

### Subtitles

- **Download subtitles** — fetch subtitle files alongside the video.
- **Languages** — comma-separated list of language codes (e.g. `en,fr,es`).
- **Include auto-generated subtitles** — also download auto-captions where available.

### Network

- **Rate limit** — cap download speed (e.g. `2M` for 2 MB/s, `500K` for 500 KB/s). Leave blank for unlimited.
- **Retries** — number of times yt-dlp retries the whole download after an error (its `--retries` option, default: 10). Tellyhoova's own automatic retries come on top of this.
- **Concurrent fragments** — parallel fragment downloads (default: 1). Increasing this can speed up segmented streams.

### Dependencies

- **yt-dlp path** — full path to the yt-dlp executable. A status dot confirms whether each dependency below is found, with a one-click **Install** button where possible.
- **yt-dlp**, **ffmpeg**, **Pillow**, **Homebrew** — checked automatically when Settings opens (and at launch, surfaced as a red dot on the gear icon if anything's missing). Pillow is required by yt-dlp to embed YouTube's WebP thumbnails as cover art in MP4/M4A files — without it, downloads with **Embed thumbnail** on will finish extracting audio/video but still report Failed. Homebrew can't be auto-installed (it needs an interactive Terminal session), so that row hands you the install command instead.

---

## Themes

Tellyhoova ships with 14 colour themes, selectable in **Settings → Appearance**:

| Theme | Character |
|---|---|
| **Studio Slate** | Dark blue-grey with blue accent |
| **Signal Amber** | Dark warm-brown with amber accent |
| **Aurora** | Deep indigo with teal accent |
| **Midnight Ocean** | Very dark navy with cyan accent |
| **Forest Dark** | Dark green with sage accent |
| **Rose Noir** | Dark plum with pink accent |
| **Crimson Dark** | Dark red with crimson accent |
| **Deep Purple** | Dark purple with violet accent |
| **Cyberpunk** | Near-black with electric yellow accent |
| **Vintage Terminal** | Black with classic green phosphor text |
| **Sunset** | Dark purple-brown with orange accent |
| **Steel Blue** | Dark slate with steel blue accent |
| **Arctic** | Light grey-blue with deep blue accent |
| **Parchment** | Warm cream with saddle-brown accent |

---

## Troubleshooting

**Downloads fail immediately with "yt-dlp missing"**
Install yt-dlp (`brew install yt-dlp`) and confirm the path shown in **Settings → Dependencies** points to the binary.

**Downloads complete but the file won't open in QuickTime**
Switch to the **QuickTime Compatible** preset. Best Quality and resolution-capped presets may produce VP9 or AV1 files that QuickTime cannot play. Use [VLC](https://www.videolan.org/vlc/) or [IINA](https://iina.io) instead.

**Thumbnail or metadata embedding fails, or a download reports Failed right after extraction finishes**
Check **Settings → Dependencies**. Metadata/merging requires ffmpeg; embedding a thumbnail into MP4/M4A additionally requires Pillow, since YouTube thumbnails are WebP and yt-dlp needs Pillow to convert them to a format MP4/M4A cover art can store. Both show a one-click Install button when missing.

**Downloads fail with "HTTP Error 403: Forbidden"**
Tellyhoova retries these once. If it still fails, press **Update** in the Downloads bar to bring yt-dlp up to date, then try again. YouTube changes how it serves video often, and old yt-dlp versions fall behind.

**No completion notification appears**
Check that notifications are enabled in **Settings → Output** and that macOS has permission in **System Settings → Notifications → Tellyhoova**.

---

## Changelog

### 1.2.0

- Downloads that fail with a temporary error (HTTP 403, 429, 5xx, timeouts, dropped connections) now retry automatically, up to 3 times, and resume the partial file.
- Added an update button to the Downloads bar. It shows your yt-dlp version, checks GitHub for the newest release and updates yt-dlp in one click. Pillow is reinstalled afterwards, since Homebrew drops it on upgrade.
- A 403 that survives every retry now suggests updating yt-dlp.
- Cancelling a running download now shows **Cancelled** instead of **Failed**.
- Fixed a possible crash when yt-dlp could not be launched.
- Added a unit-test target (XcodeGen) covering the build arguments, format presets, retry rules and version comparison.

### 1.0.8

- Replaced the Advanced settings tab with a **Dependencies** tab that checks yt-dlp, ffmpeg, Pillow, and Homebrew, each with a status dot and a one-click **Install** button where possible. The gear icon shows a small red badge when something's missing.
- Pillow detection resolves yt-dlp's *actual* Python interpreter (from its shebang), since Homebrew's yt-dlp runs in its own isolated venv rather than the system Python — installing Pillow system-wide wasn't enough to fix thumbnail embedding.

### 1.0.7

- Added a settings (gear) button to the main toolbar, between **Show in Finder** and the quality preset dropdown, for quicker access alongside the existing gear icon in the URL field.

### 1.0.6

- Added a **V0 (best VBR)** option to the Audio bitrate picker, alongside the existing fixed 128/192/256/320 kbps choices — LAME's highest-quality variable bitrate preset.

### 1.0.5

- Added an **Audio bitrate** setting (128/192/256/320 kbps) for the M4A and MP3 audio-only presets. Previously these relied on yt-dlp's default content-adaptive VBR quality, which could produce surprisingly low bitrates (e.g. 64 kbps MP3) on quiet or low-complexity source audio.
- Audio Only (M4A) and Audio Only (MP3) now select the true best-available audio stream before transcoding, rather than restricting to a source stream matching the target container/extension (which on YouTube often meant a fixed 128 kbps AAC stream regardless of what higher-bitrate audio was actually available).

### 1.0.4

- Added an **Audio Only (M4A)** preset that transcodes to AAC/M4A.
- Fixed **Audio Only (MP3)** silently producing Opus files instead of MP3 — audio-only presets now pass `--audio-format` through to yt-dlp so the requested codec is actually honored.

### 1.0.3

- Fixed a hang on long downloads where the UI would lock up and memory would climb into the gigabytes. yt-dlp progress ticks were being stored as individual log entries, so the log array and the SwiftUI view tree grew without bound for the length of a download. Progress now updates the status line only, and the log is capped.
- Wired the bundle version to the project version so the app reports its real version number instead of always showing 1.0 (1).

---

## License

MIT
