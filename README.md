# Sento & Banjo — macOS Desktop Pets

Two pixel-art desktop pets that live on your screen, interact with each other, and react to your touch.

![macOS](https://img.shields.io/badge/macOS-13%2B-blue) ![Swift](https://img.shields.io/badge/Swift-5.9-orange) ![License](https://img.shields.io/badge/license-MIT-green)

---

## Meet the Pets

| Banjo | Sento |
|-------|-------|
| <img src="Sources/BanjoApp/Assets.xcassets/banjo_idle.imageset/banjo_idle.png" width="64"> | <img src="Sources/SentoApp/Assets.xcassets/sento_idle.imageset/sento_idle.png" width="64"> |
| A warm-toned pixel character | A cool-toned pixel character |

---

## Features

- **Transparent floating windows** — always on top, no border, no background
- **Pixel-perfect hit testing** — clicks only register on non-transparent pixels, so your desktop stays usable
- **Independently draggable** — drag each pet anywhere on your screen
- **Auto-blinking** — natural random blink every 2–5 seconds
- **Click to interact** — tap a pet to make it jump; every 20 taps it also spawns floating hearts
- **Proximity interaction** — when the two pets are close together, they take turns jumping and burst into hearts together
- **Chase behavior** — drag one pet away and the other will hop after it; drag it back and they reunite
- **Toggle on/off** — double-click the `.app` to open; double-click again to close
- **Right-click to quit** — right-click on either pet for a quit menu

---

## Requirements

- macOS 13.0+
- Both pets run as separate apps and communicate via local Unix sockets — no internet required

---

## Installation

Download `Banjo.app` and `Sento.app` from [Releases](../../releases), drag them anywhere you like (Desktop, Applications, etc.), and double-click to launch.

> **Note:** On first launch, macOS may show a security warning. Go to **System Settings → Privacy & Security** and click **Open Anyway**.

---

## Usage

| Action | Result |
|--------|--------|
| Double-click `Banjo.app` | Summon Banjo |
| Double-click `Sento.app` | Summon Sento |
| Double-click again | Dismiss that pet |
| Click on a pet | Pet jumps (every 20 clicks also spawns hearts) |
| Drag a pet | Move it anywhere on screen |
| Drag one pet far away | The other chases after it |
| Bring them close together | They take turns jumping and burst into hearts |
| Right-click on a pet | Quit menu |

---

## Build from Source

```bash
git clone https://github.com/Ziyi-ZHU-1027/Sento-Banjo.git
cd Sento-Banjo
bash build.sh
```

This produces `Banjo.app` and `Sento.app` in the project root.

**Requirements:** Xcode Command Line Tools (`xcode-select --install`)

---

## Project Structure

```
Sento-Banjo/
├── Sources/
│   ├── DesktopPetKit/          # Shared library
│   │   ├── Model/              # PetCharacter, PetAnimator, PetState
│   │   ├── View/               # PetView (SwiftUI)
│   │   ├── Window/             # PetWindow (NSPanel), PetHostingView, GlobalMouseRouter
│   │   └── IPC/                # PeerConnection (Unix socket), PeerMessage
│   ├── BanjoApp/               # Banjo executable + assets
│   └── SentoApp/               # Sento executable + assets
├── build.sh                    # Build & package script
└── Package.swift               # Swift Package Manager config
```

---

## How It Works

Each pet is a separate macOS app (`NSPanel`) with a transparent, always-on-top window. The two apps discover each other automatically via **Unix domain sockets** (`/tmp/desktoppet-*.sock`) and exchange position + drag state at 10Hz. When one pet detects the other is far away, it hops toward it using sine-eased movement steps.

---

## License

MIT — feel free to use, modify, and share.

---

*Made with Swift + SwiftUI + a lot of pixel love.*
