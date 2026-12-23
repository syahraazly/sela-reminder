
# Sela

**Posture and water reminders, a pomodoro timer, and Spotify controls in your Mac's notch area.**

Sela is a native macOS menu bar app. It keeps a small island at the top of the screen that shows your countdown, and opens when it is time to sit up, drink, or take a break. The interface is in Indonesian.

Built with **Swift** and **AppKit**, without third-party dependencies.

<img src="docs/previews/island-pomodoro-focus.png" width="480" alt="The open island during a focus session, with a countdown, an ASCII goldfish, and track controls">

<img src="docs/previews/pomodoro-light.png" width="420" alt="The Pomodoro tab in the settings window">

## Features

**Reminders**
- Sit up straight or drink water, every 15, 30, 45, or 60 minutes, or any interval from 1 to 180 minutes.
- Pause, acknowledge, or snooze for five minutes. A sound is optional.

**Pomodoro**
- Focus and break sessions, with an alarm when each one ends.
- An ASCII goldfish swims in the open island while you focus.

**Spotify (optional)**
- Play a track, album, or playlist while you focus. It pauses when the break starts.
- Go to the previous or next song from the island.
- Show synced lyrics line by line.

**Island**
- Drag it anywhere on the screen. It snaps back near the top center.
- Drag the left, right, or bottom edge to resize it. The open and closed island keep separate sizes.

> **Note:** Sela uses time-based reminders. It does not track your actual posture, access your camera, or monitor your water consumption.

## Requirements

- macOS 14 (Sonoma) or later
- Apple Silicon or Intel Mac
- Xcode or Swift toolchain (only required when building from source)

## Installation

### Download Sela

1. Go to the [Releases](https://github.com/syahraazly/sela-reminder/releases) page.
2. Download the `.dmg` file from the latest release.
3. Double-click the downloaded DMG to open it.
4. Drag **Sela.app** into the **Applications** folder.
5. Open **Sela** from Applications.

> **Important:** Preview builds are not notarized by Apple. macOS may display a security warning when you open Sela for the first time.

### First Launch: "Sela" Not Opened

If macOS displays the message:

**"Apple could not verify Sela is free of malware that may harm your Mac or compromise your privacy."**

This warning may appear because preview builds are ad-hoc signed and have not been notarized by Apple.

It does not necessarily mean the application is corrupted or malicious.

If you trust the build downloaded from this repository, follow these steps.

**Step 1 — Open Sela**

Open `Sela.app` from your Applications folder.

If the **"Sela" Not Opened** warning appears, click **Done** instead of **Move to Trash**.
<img width="510" height="538" alt="image" src="https://github.com/user-attachments/assets/19d9c2c8-48ec-43e4-8a98-71ff50c38ebe" />

**Step 2 — Open Privacy & Security**

1. Open **System Settings**.
2. Navigate to **Privacy & Security**.
3. Scroll down to the **Security** section.
4. Find the message indicating that Sela was blocked.
5. Click **Open Anyway**.
<img width="1002" height="232" alt="image" src="https://github.com/user-attachments/assets/5949a918-1aa3-4b35-9505-4348075f7566" />
<img width="526" height="704" alt="image" src="https://github.com/user-attachments/assets/3cd41ea5-3b08-4428-99c4-612ba38b8d4b" />

**Step 3 — Confirm and Launch**

1. Authenticate with your Mac password or Touch ID if prompted.
2. Click **Open** to confirm.
3. Sela should now launch normally.

You generally only need to complete this process once for the same app version.

If the **Open Anyway** option does not appear, try opening Sela again and return to Privacy & Security.

> **Security Notice:** Only override macOS security warnings for applications you trust. Preview releases have not undergone Apple's notarization process.

For more information, refer to [Apple's official guide](https://support.apple.com/en-us/102445).

## How to Use

1. Open Sela. In the **Pengingat** tab, choose **Duduk tegak** (posture) or **Minum air putih** (water).
2. Choose how often to be reminded.
3. Click **Mulai pengingat**. The settings window closes and the island shows the countdown.
4. When a reminder appears, confirm it or choose **Tunda 5 menit** to snooze.

| To do this | Do this |
| --- | --- |
| Open or close the island | Click it |
| Move the island | Drag it. Drop it near the top center to put it back |
| Resize the island | Drag its left, right, or bottom edge |
| Open settings | Open the island and click the gear. Timers keep running |
| Quit Sela | Open the island and click **Keluar** |

The menu bar icon opens the same menu as right-clicking the island. Closing the settings window does not quit Sela.

## Pomodoro and Spotify

1. Open Sela and select the **Pomodoro** tab.
2. Choose your focus and break durations.
3. Optionally, paste a Spotify track, album, or playlist link. Leave it empty to resume whatever Spotify last played.
4. Click **Mulai fokus**.

When focus ends, Spotify pauses, the alarm sounds, and the break starts. When the break ends, the alarm sounds again and Sela waits for you to start the next session.

Music requires the Spotify desktop app. The first time, macOS asks whether Sela may control Spotify. You can change this later in **System Settings > Privacy & Security > Automation**. Sela does not need your Spotify login.

### Lyrics

Next to **Lirik lagu** in the settings window, turn on **Tampilkan di island**. Sela sends the song title, artist, album, and duration to [LRCLIB](https://lrclib.net) to find synced lyrics. Nothing is sent while the option is off, and some songs have no lyrics.

## Build from Source

### Clone the Repository

```bash
git clone https://github.com/syahraazly/sela-reminder.git
cd sela-reminder
```

### Build the Application

```bash
./build.sh --no-dmg
```

The compiled application will be available at:

```text
dist/Sela.app
```

Launch it using:

```bash
open dist/Sela.app
```

### Generate a DMG

To create a distributable preview DMG:

```bash
zsh scripts/package-dmg.sh --preview
```

The generated files will appear in the `dist/` directory:

```text
dist/
├── Sela.app
├── Sela-1.3.0-universal-preview.dmg
└── Sela-1.3.0-universal-preview.dmg.sha256
```

File names may vary depending on the application version and supported architectures.

### Verify Code Signing

You can verify the application's code signature by running:

```bash
codesign --verify --deep --strict --verbose=2 dist/Sela.app
```

A valid code signature does not mean the preview build has been notarized by Apple.

## Testing

Run the project's test script:

```bash
zsh scripts/test.sh
```

For UI smoke tests:

```bash
zsh scripts/test.sh --ui
```

## Distribution

Preview builds are intended for testing and evaluation.

They are currently:

- Ad-hoc signed.
- Not notarized by Apple.
- Distributed through GitHub Releases.

For a public release without the usual unverified-developer warning, the app should be signed with an Apple **Developer ID Application** certificate and notarized.

## License

See the repository's license file, if provided, for usage and distribution terms.

---

**Sela — Small reminders, better habits.**
