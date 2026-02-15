# HeadSwitcher

A macOS menubar app for switching audio input sources on Bose NC 700 headphones.

The Bose NC 700 can connect to multiple devices simultaneously, but switching the active audio source requires navigating the Bose app or using the headphone's multipoint button. HeadSwitcher puts this control in your menubar — click a device to switch to it instantly.

## Features

- Auto-detects paired Bose NC 700 headphones
- Lists all paired devices with connection status
- One-click audio source switching
- Battery level display
- Volume control slider (polls every 3s for external changes)
- Firmware version display

## Requirements

- macOS 14+
- Bose NC 700 headphones paired via Bluetooth
- Swift 5.9+ (Command Line Tools or Xcode)

## Building

```bash
swift build -c release
./Scripts/bundle.sh
open .build/release/HeadSwitcher.app
```

The `bundle.sh` script creates a proper `.app` bundle with the necessary `Info.plist` for Bluetooth permissions and menubar-only mode (no dock icon).

## How it works

HeadSwitcher communicates with the headphones over classic Bluetooth RFCOMM (channel 8) using the Bose proprietary protocol. The protocol was reverse-engineered by the [based-connect](https://github.com/basedfigure/based-connect) project. This app ports that protocol logic from C/Linux (BlueZ) to Swift/macOS (IOBluetooth).

### Protocol overview

Packets follow the format: `[category][command][type][length][...payload]`

| Operation | Send | Response prefix |
|---|---|---|
| Handshake | `00 01 01 00` | `00 01 03` |
| Battery level | `02 02 01 00` | `02 02 03` |
| Paired devices | `04 04 01 00` | `04 04 03` |
| Switch input | `04 01 05 07 00 [addr]` | `04 01 07` |
| Volume | `05 05 02 01 [level]` | `05 05 03` |

## Architecture

```
Sources/HeadSwitcher/
  App/           — SwiftUI MenuBarExtra app entry point
  Bluetooth/     — IOBluetooth RFCOMM connection management
  Protocol/      — Bose protocol commands and packet parsing
  Model/         — Observable state and data models
  Views/         — SwiftUI views for the menubar popover
```

## License

MIT
