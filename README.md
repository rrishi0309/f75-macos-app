<p align="center">
  <img src="assets/icon.svg" width="94" alt="">
</p>

<h1 align="center">F75 for macOS</h1>

<p align="center">
  Check your EPOMAKER × AULA F75 battery from the Mac menu bar.<br>
  Works with Bluetooth and the 2.4 GHz USB receiver.
</p>

<p align="center">
  <a href="https://github.com/rrishi0309/f75-macos-app/releases/latest">Download</a> ·
  <a href="#build-from-source">Build from source</a> ·
  <a href="CONTRIBUTING.md">Contribute</a> ·
  <a href="LICENSE">MIT license</a>
</p>

<p align="center">
  <img src="assets/receiver.png" width="344" alt="Light appearance with 100% battery over the 2.4 GHz receiver">
  <img src="assets/bluetooth.png" width="344" alt="Dark appearance with a sample 15% low battery reading on Bluetooth">
</p>

F75 is a small, unofficial SwiftUI app for macOS 13 Ventura and later. Click the keyboard icon to see the connection, battery level, and time of the last check. The examples above show the regular and low-battery displays.

## Install

1. Download the **Apple silicon** ZIP from [Releases](https://github.com/rrishi0309/f75-macos-app/releases/latest), unzip it, and move **F75.app** to Applications.
2. Open **F75** and look for the keyboard in the menu bar. There is no Dock icon.
3. For **Bluetooth**, pair your keyboard in System Settings. For **2.4 GHz**, plug in the receiver and switch the keyboard to 2.4 GHz. If prompted, enable **F75** in **System Settings → Privacy & Security → Input Monitoring**, then quit and reopen the app.

The downloadable build is locally signed and has no Apple notarization. If macOS blocks it, you can [build from source](#build-from-source). For a download you trust, Apple also explains how to [open an app from an unidentified developer](https://support.apple.com/guide/mac-help/open-a-mac-app-from-an-unknown-developer-mh40616/mac).

## How it works

F75 checks when you open the menu, when your Mac wakes, when a matching device connects or disconnects, and every two minutes while you use the Mac. Click the refresh arrow for a new reading. The gear lets you hide the menu bar percentage or open F75 at login.

| Connection | Battery source | What to expect |
| --- | --- | --- |
| Bluetooth | macOS accessory power data, with System Information as a fallback | Takes priority when the F75 is connected, even if the USB receiver is plugged in. |
| 2.4 GHz | A battery status query to the Compx receiver `3554:FA09` | Shows the reported percentage. A cable-power flag replaces the percentage with **Plugged in** because some firmware reports a misleading 100% while charging. |
| USB-C wired only | No supported battery report | Use a wireless mode for readings. |

The standard F75 was checked on an Apple silicon Mac. The receiver returned a valid battery reply and macOS reported a battery level for **AULA-F75 5.0 KB** over Bluetooth. F75 Pro, Max, HE, and other receivers are unverified. The drawing is illustrative.

**Scope** — The app shows a low-battery indicator at 20% or below. It leaves lighting, key assignments, macros, sleep timers, and firmware unchanged.

**Privacy** — No network requests, analytics, battery history, or keystroke logging. Bluetooth uses the existing macOS connection. macOS may require Input Monitoring for the USB receiver because it also exposes keyboard input. F75 opens the vendor interface briefly, sends only a battery query, and ignores other input reports.

## Troubleshooting

| Symptom | What to try |
| --- | --- |
| No reply from keyboard | Tap a key to wake the F75, check the mode switch, and click Refresh. |
| Receiver access needed | Enable Input Monitoring for the installed copy and reopen it. A new local build may require granting access again. |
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

## Contribute

[Pull requests](CONTRIBUTING.md), compatibility reports, and [feature suggestions](https://github.com/rrishi0309/f75-macos-app/issues/new/choose) are welcome. The tests run without a keyboard. See the [contributor guide](CONTRIBUTING.md) for the source map and hardware checklist.

## Acknowledgments

- [AULA Control](https://github.com/FaizAsta/Aula-Control/blob/main/docs/PROTOCOL.md) documents the receiver format and status command.
- [Device Battery Info](https://github.com/PyFlat/Device-Battery-Info/blob/main/src/DeviceBatteryInfo/Sources/Aula/AulaProtocol.cs) describes charge-state flags and limitations.
- [F75 Studio](https://github.com/izhax/f75-studio) explores native macOS configuration and keyboard remapping.

Released under the [MIT license](LICENSE). This community project is independent of EPOMAKER and AULA.
