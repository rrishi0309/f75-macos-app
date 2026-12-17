# Contributing to F75

You can help without owning a keyboard. Parser tests, VoiceOver checks, clearer instructions, and fixes for macOS compatibility are welcome.

## Report a problem

[Open an issue](https://github.com/rrishi0309/f75-macos-app/issues/new/choose) with your model, macOS version, connection mode, and the steps to reproduce it. Include the F75 reading and what the keyboard showed when you pressed **Fn + B**.

Please remove serial numbers, Bluetooth addresses, usernames, and names of unrelated devices. A single sanitized line for the F75 is enough. Never post an entire system report or a recording of keyboard input.

## Send a change

1. Fork the repository and create a branch from `main`.
2. Use Xcode 15 or newer, or its command line tools. Open `Package.swift` in Xcode or run the commands below.
3. Add a regression test for changes to battery parsing or device matching.
4. Open a pull request describing the change and any testing you did. Say which checks used fixtures and which used real hardware.

```sh
swift test
./scripts/build.sh
open build/F75.app
```

Quit any installed copy before launching a development build. App permissions are tied to the signed binary. A build launched from Terminal may have different access than a copy opened in Finder.

## Where to start

| File | Purpose |
| --- | --- |
| [BluetoothReader.swift](Sources/F75/BluetoothReader.swift) | Match a live Bluetooth keyboard and read macOS battery data |
| [Receiver.swift](Sources/F75/Receiver.swift) | Query the vendor HID interface and validate its response |
| [Reading.swift](Sources/F75/Reading.swift) | Select the transport and describe each app state |
| [Monitor.swift](Sources/F75/Monitor.swift) | Refresh on a timer, wake, and device changes |
| [Battery.swift](Sources/F75/Battery.swift) and [BatteryView.swift](Sources/F75/BatteryView.swift) | Manage optional history, the battery chart, and low battery notifications |
| [App.swift](Sources/F75/App.swift) | Own the menu bar item and popover |
| [Panel.swift](Sources/F75/Panel.swift) and [KeyboardArt.swift](Sources/F75/KeyboardArt.swift) | Draw the SwiftUI interface |
| [Studio.swift](Sources/F75/Studio.swift) and [BoardView.swift](Sources/F75/BoardView.swift) | Manage the control window, idle behavior, and explicit keyboard changes |
| [LightingHardware.swift](Sources/F75/LightingHardware.swift) | Validate hardware and serialize LED frames and settings transfers |
| [LightingModel.swift](Sources/F75/LightingModel.swift) and [AudioMeter.swift](Sources/F75/AudioMeter.swift) | Manage live scenes, presets, and audio levels |
| [MacroStore.swift](Sources/F75/MacroStore.swift) | Register global shortcuts and deliver text |
| [BatteryTests.swift](Tests/F75Tests/BatteryTests.swift) | Exercise the parsers without hardware |
| [ImprovementsTests.swift](Tests/F75Tests/ImprovementsTests.swift) | Test history retention, alerts, connection support and paint undo |

## Hardware changes

Keep battery checks read-only. Keep persistent changes behind explicit confirmation over USB-C. Preserve unrelated bytes and verify the new setting on the device. Document the exact model, USB IDs, and source of any new command. A receiver ID can be shared by multiple boards. Do not send exploratory commands to unknown devices, seize a keyboard, or log keystrokes. Discuss new permissions and features that would write to the keyboard in an issue first.

For a manual test, check the active mode, open the popover, and confirm that Refresh works. Try Bluetooth with the dongle still plugged in, then switch back to 2.4 GHz. Check that a removed receiver or an unanswered request clears the live percentage on the next refresh. Confirm that the previous level is labeled **Last reading**. Enable history, relaunch, then disable history and verify that saved samples are cleared. For UI changes, try both light and dark appearances.

Contributions are accepted under the project's [MIT license](LICENSE).
