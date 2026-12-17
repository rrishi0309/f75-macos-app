<p align="center">
  <img src="assets/icon.svg" width="94" alt="">
</p>

<h1 align="center">F75 for macOS</h1>

<p align="center">
  Battery, live RGB, text macros, and sleep controls for the EPOMAKER × AULA F75.<br>
  Built in Swift and SwiftUI for macOS 13 and later.
</p>

<p align="center">
  <a href="https://github.com/rrishi0309/f75-macos-app/releases/latest">Download</a> ·
  <a href="#build-from-source">Build from source</a> ·
  <a href="CONTRIBUTING.md">Contribute</a> ·
  <a href="LICENSE">MIT license</a>
</p>

<p align="center">
  <img src="assets/lighting.png" width="929" alt="Live preview of the rainbow wheel and lighting controls"><br><br>
  <img src="assets/receiver.png" width="344" alt="Light appearance with 100% battery over the 2.4 GHz receiver">
  <img src="assets/bluetooth.png" width="344" alt="Dark appearance with a sample 15% low battery reading on Bluetooth">
</p>

Click the keyboard icon in the menu bar to check your battery. Select **Keyboard controls** to preview a scene, paint individual keys, set a sleep timer, or create a shortcut. Use the chart button next to **Keyboard controls** to open **Battery**. Screenshots use sample readings.

## Install

1. Download the [Apple silicon DMG](https://github.com/rrishi0309/f75-macos-app/releases/download/v1.2.0/F75-1.2-arm64.dmg), open it, then drag **F75** into **Applications**. A ZIP and SHA-256 checksums are also available on [Releases](https://github.com/rrishi0309/f75-macos-app/releases/latest).
2. Open **F75** and look for the keyboard in the menu bar. There is no Dock icon.
3. For **Bluetooth**, pair your keyboard in System Settings. For **2.4 GHz**, plug in the receiver and switch the keyboard to 2.4 GHz. If prompted, enable **F75** in **System Settings → Privacy & Security → Input Monitoring**, then quit and reopen the app.

The downloadable build is locally signed and has no Apple notarization. If macOS blocks it, you can [build from source](#build-from-source). For a download you trust, Apple also explains how to [open an app from an unidentified developer](https://support.apple.com/guide/mac-help/open-a-mac-app-from-an-unknown-developer-mh40616/mac).

**Updating from an older build?** Quit F75 and keep one copy in Applications. If macOS still denies receiver access, remove the old F75 entry with the minus button in Input Monitoring, add the new app with the plus button, then reopen it. A toggle alone can leave the previous signature in place.

## Choose your connection

| Feature | Bluetooth | 2.4 GHz | USB-C wired |
| --- | :---: | :---: | :---: |
| Battery level, history and alerts | Yes | Yes | — |
| Live lighting and music | — | Yes | Yes |
| Read onboard effect and sleep timer | — | Yes | Yes |
| Save settings to keyboard memory | — | — | Yes |
| Local presets and text shortcuts | Yes | Yes | Yes |

### Lighting

Choose **Live lighting**, select an effect, and click **Start live lighting**. Try Wave, Wheel, Spectrum, Breathe or Static. In **Per key**, drag across the keys with a swatch selected. **Music** turns system audio into 16 frequency bands for four visualizations. The preview uses simulated levels until you start.

- Choose one of five color previews to try a built-in preset. Undo and redo work on whole brush strokes, fills and clears in **Per key**.
- On 2.4 GHz and USB-C, the menu bar lets you choose an effect or preset, start live lighting, change brightness while running, and pause for Fn shortcuts. Switching connections stops live lighting. Start it again when the new connection is ready.
- The app remembers the scene on this Mac. **Save preset** creates a named copy. Closing the window leaves your lights running. Use **Stop** in the window or menu bar to return control to the keyboard.
- If the built-in animation covers wireless colors, stop streaming and use **Fn + \** to select a steady backlight. On the tested F75, mode 18 accepted live colors and mode 6 masked them. Check the active mode under **Onboard effects → Read keyboard**. The live Wheel scene approximates the built-in rainbow wheel.
- The receiver groups similar colors into a limited palette. USB-C sends an individual RGB value for each LED. Key positions can vary by revision. **Pause 3s** briefly releases lighting control for Fn shortcuts.

### Sleep & power

**On this Mac** uses the Mac’s idle time. During live lighting, **Turn off RGB** keeps the LEDs dark until activity resumes by repeatedly sending black frames. This can keep the keyboard awake. **Pause effects** stops streaming so the keyboard can follow its own timeout. The saved effect may reappear first. You can opt into resuming the last scene when F75 opens and opening the app at login.

**Keyboard sleep** sets the backlight timeout that works even after quitting F75. Connect a USB-C data cable, move the switch to wired mode, stop live lighting, then click **Read keyboard**. Choose a delay from one to twenty minutes or Never. Click **Apply sleep timer** and confirm. The same procedure under **Onboard effects** saves lighting. Keep the cable connected during verification.

Before every saved change, F75 checks the model and current settings and saves a 128-byte snapshot in `~/Library/Application Support/F75/Backups`. It reads the settings again to verify the result. This backup contains settings only. There is no firmware recovery function. Some [wireless writes have succeeded](https://github.com/cloudglides/aula-f75-linux/issues/5), but [one F75 reportedly needed reflashing](https://github.com/bakiakyol/aula-f75-hub#supported-hardware), so this app limits persistent writes to USB-C.

### Text macros

Add a shortcut and text under **Text macros**. Insert `{{date}}` or `{{time}}` for values that update when the shortcut runs. Enable **Global shortcuts** when ready. Shortcuts work across keyboards on the Mac. Imported JSON or text files start paused for review. Macros are saved locally in plain text, so keep secrets out of them.

### Battery

F75 checks when you open the menu, when your Mac wakes, when a matching device connects or disconnects, and every two minutes while you use the Mac. Click the refresh arrow for a new reading. If the keyboard stops replying, the menu shows the last successful reading and its age. F75 tries again when activity resumes after an idle period. The gear lets you hide the menu bar percentage or open F75 at login.

Open **Battery** to enable either of these optional features. Both are off by default.

- **Low battery alert** sends a local notification when a reading reaches or falls below your chosen level (10%, 15%, 20%, 25% or 30%). To avoid repeated alerts, the level must rise at least five percentage points above the threshold before F75 warns you again. Keep the app running to receive alerts.
- **Battery history** shows the last 24 hours or seven days of wireless readings. It stores the time, connection and level on this Mac. The chart separates connections and leaves gaps for breaks of 20 minutes or longer. Turning history off asks you to confirm deletion of saved readings.

<p align="center">
  <img src="assets/battery.png" width="929" alt="Battery panel with a 24-hour chart, a gap in readings, and a low battery notification setting">
</p>

| Connection | Battery source | What to expect |
| --- | --- | --- |
| Bluetooth | macOS accessory power data, with System Information as a fallback | Takes priority when the F75 is connected, even if the USB receiver is plugged in. |
| 2.4 GHz | A battery status query to the Compx receiver `3554:FA09` | Shows the reported percentage. A cable-power flag replaces the percentage with **Plugged in** because some firmware reports a misleading 100% while charging. |
| USB-C wired only | No supported battery report | Use a wireless mode for readings. |

The standard F75 was checked on an Apple silicon Mac. The receiver returned a valid battery reply and macOS reported a battery level for **AULA-F75 5.0 KB** over Bluetooth. F75 Pro, Max, HE, and other receivers are unverified. The drawing is illustrative.

The app marks levels at or below 20% as low. On a standard F75 with model byte `CD`, testing confirmed Bluetooth reporting in macOS, direct receiver battery readings, live teal lighting over the receiver, and a wired restore to effect 6 that carried over to wireless. Other layouts, audio capture, macro delivery, and every individual timer value have not all been tested on hardware. Firmware flashing, hardware key remapping, and debounce changes are outside this release.

## Permissions and privacy

The app makes no network requests and logs no keystrokes. Bluetooth readings use the existing system connection. The following permissions depend on which features you use.

| macOS permission | Why F75 uses it |
| --- | --- |
| Input Monitoring | macOS protects the USB receiver and keyboard interfaces. F75 handles vendor replies for the battery, identity, and settings. |
| Notifications | Optional low battery alerts. F75 asks when you choose an alert level. |
| Accessibility | Optional global shortcuts use this to type your saved text. |
| Screen & System Audio Recording | Music uses ScreenCaptureKit to analyze system sound. The app registers only an audio output and saves no recordings. |

## Troubleshooting

| Symptom | What to try |
| --- | --- |
| No reply from keyboard | Tap a key to wake the F75, check the mode switch, and click Refresh. |
| Receiver access needed | Enable Input Monitoring for the installed copy and reopen it. After an update, remove the old permission entry and add the installed app again. |
| Waiting for a level | Check the keyboard in macOS Bluetooth settings. Reconnect if the level is missing. |
| Multiple receivers | Disconnect any second matching receiver and refresh. |
| Different reading while charging | Unplug the charging cable, wait for the wireless link, and refresh. |

Press **Fn + B** in wireless mode to check the approximate level on the number row. If you still see a problem, [report it](https://github.com/rrishi0309/f75-macos-app/issues/new/choose) with your model, connection mode, and macOS version.

## Build from source

Install Xcode 15 or later or the matching command line tools. The project uses only Apple frameworks and builds for the local Mac architecture.

```sh
git clone https://github.com/rrishi0309/f75-macos-app.git
cd f75-macos-app
swift test
./scripts/build.sh
open build/F75.app
```

For a single reading in Terminal, run `build/F75.app/Contents/MacOS/F75 --status`. Terminal and the installed app can have different permissions.

To package a release, install [uv](https://docs.astral.sh/uv/) and run `./scripts/package.sh` after the release build. It uses dmgbuild to create the installer, a ZIP, and checksums in `build/`.

## Contribute

[Pull requests](CONTRIBUTING.md), compatibility reports, and [feature suggestions](https://github.com/rrishi0309/f75-macos-app/issues/new/choose) are welcome. The tests run without a keyboard. See the [contributor guide](CONTRIBUTING.md) for the source map and hardware checklist.

## Acknowledgments

- [AULA F75 Mac Driver](https://github.com/Itzadetunji/aula-f75-mac-driver) documents live lighting, USB settings, and macro exchange.
- [AulaSofwareLinux](https://github.com/yhuikzdtguioaert/AulaSofwareLinux) and [aula-f75](https://github.com/RustamSheoran/aula-f75) provide additional protocol references.
- [AULA Control](https://github.com/FaizAsta/Aula-Control/blob/main/docs/PROTOCOL.md) documents the receiver format and status command.
- [Device Battery Info](https://github.com/PyFlat/Device-Battery-Info/blob/main/src/DeviceBatteryInfo/Sources/Aula/AulaProtocol.cs) describes charge-state flags and limitations.
- [F75 Studio](https://github.com/izhax/f75-studio) explores native macOS configuration and keyboard remapping.

Released under the [MIT license](LICENSE). This community project is independent of EPOMAKER and AULA.
