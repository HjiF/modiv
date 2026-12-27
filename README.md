<div align="center">

<img src="docs/assets/modiv-icon.png" alt="Modiv App Icon" width="112" height="112" />

# Modiv

**26 Native macOS Flagship Studios. Zero Background Daemons. 0-Byte Uninstall.**

*Replaces 36 top paid & open-source macOS utilities ($1,228/yr value) inside one ultra-lightweight native app.*

**English** &nbsp;|&nbsp; **[한국어](README.ko.md)**

<br />

[![macOS](https://img.shields.io/badge/macOS-14.0%2B_Apple_Silicon_%2F_Intel-0F172A?style=for-the-badge)](https://www.apple.com/macos/)
[![Swift & Rust](https://img.shields.io/badge/Swift_5.10_+_Rust_Wasm-2563EB?style=for-the-badge)](Package.swift)
[![Flagships](https://img.shields.io/badge/Official_Flagships-26_Studios-0284C7?style=for-the-badge)](#26-native-flagship-studios)
[![Footprint](https://img.shields.io/badge/Idle_Footprint-46.8_MB-1E293B?style=for-the-badge)](#architecture--performance)
[![Zero Residue](https://img.shields.io/badge/Uninstall_Residue-0_Bytes-0EA5E9?style=for-the-badge)](#zero-residue-0-byte-vault)
[![Languages](https://img.shields.io/badge/i18n-English_%2F_한국어-334155?style=for-the-badge)](README.ko.md)

<br />

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="docs/assets/hero-home-dark.png" />
  <source media="(prefers-color-scheme: light)" srcset="docs/assets/hero-home-light.png" />
  <img src="docs/assets/hero-home-dark.png" alt="Modiv Bento Dashboard" width="100%" />
</picture>

</div>

---

## Why Modiv?

Most macOS power users install **10 to 20 separate resident apps and background daemons** for clipboard history, window management, external monitor DDC, battery charge limiting, mouse drivers, PDF compression, and local dictation. The result is gigabytes of wasted RAM and leftover `.plist` and cache debris scattered across `~/Library`.

**Modiv** solves this at the architectural level.

| Metric | 20–36 Standalone Utilities | **Modiv** |
|---|---:|---:|
| **Background Daemons** | 12–20+ (e.g. Logi Options+ alone: 829 MB) | **0** (Single on-demand host) |
| **Measured Memory (`phys_footprint`)** | 1.5 GB – 3.0 GB+ | **46.8 MB** |
| **Uninstall Residue** | Scattered `~/Library/Preferences` & caches | **0 Bytes** (Single opaque Vault) |
| **Network & Privacy** | Cloud accounts & forced telemetry | **100% Offline & On-Device** |
| **Annual Software Cost** | **$1,228 / yr** | **$0** (Native unified suite) |
| **Custom Extensibility** | None or fragile scripts | **Built-in AI Studio + Rust Wasm Sandbox** |

---

## Built-in Store: 26 Native Flagship Studios

Install only the studios you need in one click, and purge any studio cleanly down to 0 Bytes.

<div align="center">
<picture>
  <source media="(prefers-color-scheme: dark)" srcset="docs/assets/store-26-dark.png" />
  <source media="(prefers-color-scheme: light)" srcset="docs/assets/store-26-light.png" />
  <img src="docs/assets/store-26-dark.png" alt="Modiv Flagship 26 Store" width="100%" />
</picture>
</div>

---

## Flagship Spotlights

<table>
  <tr>
    <td width="50%">
      <img src="docs/assets/studio-mxmouse.png" alt="MX Mouse Pro Studio" width="100%" />
      <p align="center"><strong>#13 MX Mouse Pro (HID++ 2.0)</strong><br />1:1 MX Master 3/3S hardware DPI, MagSpeed SmartShift, and 5-way thumb gestures without Logi Options+ bloat</p>
    </td>
    <td width="50%">
      <img src="docs/assets/studio-clipboard.png" alt="Clipboard Pro Studio" width="100%" />
      <p align="center"><strong>#1 Clipboard Pro (FTS5 & Vision OCR)</strong><br />Multi-UTI pinboards, 0.3s on-device OCR, Pure Paste, and automatic filtering for 11 password managers</p>
    </td>
  </tr>
  <tr>
    <td width="50%">
      <img src="docs/assets/studio-stats.png" alt="System Monitor Pro Studio" width="100%" />
      <p align="center"><strong>#2 System Monitor Pro (Apple Silicon)</strong><br />Live P/E core load, power (W), thermals, network/SSD telemetry, and mic/camera privacy guard</p>
    </td>
    <td width="50%">
      <img src="docs/assets/studio-ai.png" alt="AI Plugin Studio" width="100%" />
      <p align="center"><strong>Built-in AI Studio (Rust Wasm Sandbox)</strong><br />Generate custom plugins from a single prompt, pass automated security & Ed25519 checks, and install instantly</p>
    </td>
  </tr>
</table>

---

## 26 Native Flagship Studios

Every core capability of **36 top global paid & open-source macOS apps**, consolidated into 26 zero-overlap native studios.

### Productivity & Workflow
| # | Flagship Studio | Replaces (Commercial / OSS) | Core Native Tech | Est. Savings |
|---:|---|---|---|---:|
| 1 | **Clipboard Pro** (`modiv.clipboard`) | Paste, Pure Paste / Maccy | Multi-UTI Pinboard, SQLite FTS5, Vision OCR, ConcealedType Guard | $30/yr |
| 5 | **Notch & File Shelf** (`modiv.shelf`) | Dropover, Yoink, Alcove, Bartender / BoringNotch, Ice | Shake-to-Stash Shelf, Notch Media HUD, LAN Share, MenuBar | $48/yr |
| 9 | **Window Studio** (`modiv.window`) | Rectangle Pro / Rectangle, AeroSpace, AltTab, Loop | Zero-SIP `AXUIElement`, Live Thumbnails, 20 Snap Layouts | $10/yr |
| 14 | **Auto Folder & Rename** (`modiv.autofolder`) | Hazel, A Better Finder Rename / Transnomino | `DispatchSource` FSEvents, Regex/Date Rename, 100% Undo | $70/yr |
| 15 | **Text Expander Pro** (`modiv.expander`) | TextExpander, Typinator / Espanso | `GlobalEventTapHub`, Dynamic Macros, Espanso YAML Import | $40/yr |
| 16 | **Smart Calc Note** (`modiv.soulver`) | Soulver 3, Calca / Numi | Natural-Language Math, Variables, Units, Offline FX, Dates | $35/yr |
| 19 | **Time Tracker** (`modiv.timetrack`) | Timing, Rize / ActivityWatch | Local 5s Sampler, Idle Cutoff, 24h Timeline, Focus Score | $108/yr |
| 21 | **Smart Link Router** (`modiv.linkrouter`) | OpenIn, Choosy / Velja, Finicky | Domain/Regex Routing, 30+ Tracking Param Cleaner | $22/yr |
| 24 | **Pop Actions** (`modiv.popactions`) | PopClip / Easydict | `AXUIElement` Selection Bar, Smart Calc, Clean URL, TTS | $24/yr |
| 26 | **Dialog Quick Jump** (`modiv.dialogjump`) | Default Folder X / Finder Favorites | Open/Save Dialog Detection, `⌘1-⌘9` Favorites, Finder Jump | $40/yr |

### Hardware, Audio & Input
| # | Flagship Studio | Replaces (Commercial / OSS) | Core Native Tech | Est. Savings |
|---:|---|---|---|---:|
| 6 | **Display DDC Pro** (`modiv.display`) | BetterDisplay Pro / MonitorControl | Apple Silicon `IOAVService` DDC/CI, HiDPI, Virtual Display | $22/yr |
| 7 | **Audio Mixer Pro** (`modiv.audio`) | SoundSource, ToothFairy / CoreAudio | macOS 14.2+ Native `ProcessTap` (No Kext), 10-Band EQ | $56/yr |
| 8 | **Battery Guard** (`modiv.power`) | AlDente Pro, Lungo / Amphetamine | Live Power Flow (W), Charge Sailing, `IOPMAssertion` | $19/yr |
| 11 | **Input & Pointer Pro** (`modiv.input`) | BetterMouse / Mos, LinearMouse, Input Source Pro | Per-App/URL IME Switch, Caret HUD, Inertia Scroll | $8/yr |
| 13 | **MX Mouse Pro** (`modiv.mxmouse`) | Logi Options+, SteerMouse / logiops | Direct HID++ 2.0 Driver, 1:1 DPI/Scroll, MagSpeed, Gestures | $30/yr |

### Media, Creator & Collaboration
| # | Flagship Studio | Replaces (Commercial / OSS) | Core Native Tech | Est. Savings |
|---:|---|---|---|---:|
| 4 | **Capture & Vision OCR** (`modiv.capture`) | CleanShot X, TextSniper, Clop / Shottr, ImageOptim | `ScreenCaptureKit`, Annotations, On-Device OCR, Auto-Compress | $61/yr |
| 10 | **Calendar & Focus** (`modiv.meeting`) | Dato, Session Pro, Endel / MeetingBar, Itsycal | 50+ Meeting Links, 1-Min Alert, 0 MB Procedural DSP Audio | $108/yr |
| 17 | **Presenter Studio** (`modiv.presenter`) | HazeOver, Presentify, Keystroke Pro / KeyCastr | Multi-Display Dim, Keycast HUD, Live Draw, Spotlight | $45/yr |
| 18 | **Wellness Studio** (`modiv.wellness`) | Hand Mirror, LookAway, Klack / Time Out | 0ms-Off `AVCaptureSession`, 20-20-20 Overlay, Switch DSP | $26/yr |
| 22 | **PDF Studio Pro** (`modiv.pdfstudio`) | PDF Squeezer, PDF Expert / PDFgear | `PDFKit` Merge/Split/Rotate, 72-200 DPI Squeeze, Watermark, OCR | $90/yr |
| 23 | **Media & Clean Archive** (`modiv.mediaconv`) | Permute, BetterZip, Supercharge / Keka, OnyX | `ImageIO`/`AVFoundation` MP4/M4A, Clean ZIP, Zip-Slip Guard | $56/yr |
| 25 | **VoiceNote & Subtitles** (`modiv.voicenote`) | MacWhisper, Superwhisper / Whisper.cpp | Offline `SFSpeechRecognizer`, Live Dictation, SRT/VTT Export | $96/yr |

### System, Security & Developer
| # | Flagship Studio | Replaces (Commercial / OSS) | Core Native Tech | Est. Savings |
|---:|---|---|---|---:|
| 2 | **Stats Pro** (`modiv.stats`) | iStat Menus 7, TG Pro / Stats, macmon, OverSight | Mach Telemetry, P/E Cores, Power/Thermals, Mic/Cam Privacy | $22/yr |
| 3 | **Deep Cleaner & Disk Map** (`modiv.cleaner`) | CleanMyMac, DaisyDisk / Mole, Pearcleaner, Latest | 60fps Radial Sunburst Map, Trash Sentinel, Dev Cache Audit | $50/yr |
| 12 | **DevOps Local Hub** (`modiv.devports`) | PortKiller / Sloth, OrbStack, Homebrew Services | `libproc` Port Inspector, Docker/OrbStack UDS, Own-UID Kill | $15/yr |
| 20 | **NetGuard Pro** (`modiv.netguard`) | Little Snitch, WiFi Explorer / LuLu, KnockKnock | Outbound Socket Audit, `SecStaticCode` Startup Check, CoreWLAN | $96/yr |

> **Plus Built-in Platform Features**: Drag-and-Resize **Bento Dashboard**, Global **Command Palette (`⌘K`)**, **AI Studio** (natural-language plugin generation), and **Rust Wasm Sandbox** with Ed25519 + SHA-256 verification.

---

## Architecture & Performance

### Zero-Residue 0-Byte Vault
Modiv enforces strict single-vault isolation. No flagship or custom plugin ever writes directly to `~/Library/Preferences`, `~/Library/LaunchAgents`, or system caches.

```text
~/Library/Application Support/Modiv/Vault/
  ├── vault.sqlite           # Unified WAL database (KV, FTS5, telemetry)
  └── plugins/<plugin_id>/   # Scoped plugin storage
                             # -> 6-step Purge verifies remaining_bytes == 0
```

### Verified Runtime Telemetry (Apple Silicon Release Build)
- **Physical Footprint (`phys_footprint`)**: `46.84 MB`
- **Resident Memory (`RAM_RSS`)**: `81.05 MB`
- **UI Render Latency**: `0.200 ms`
- **Post-Uninstall Residue (`PURGE_REMAINING_BYTES`)**: `0 Bytes`
- **System Leftover Plists (`PREFERENCES_PLUGIN_PLISTS`)**: `0`
- **Automated Test Suite**: `97 / 97 XCTests Passed` (Design Lint, Vault Isolation, 26-Flagship Lifecycle, Bento UI E2E, Wave 1–4)

---

## Build & Verify from Source

### Prerequisites
- macOS 14.0+ (Sonoma / Sequoia / Tahoe)
- Xcode 16+ / Swift 5.10+
- Rust toolchain (`rustup target add wasm32-unknown-unknown`)

### 1. Run Full Test Suite
```bash
swift test
```

### 2. Build Development App Bundle (`Modiv-Dev.app`) + 26-Flagship Smoke E2E
```bash
bash scripts/build.sh
```

### 3. Build Signed Release Bundle (Developer ID)
```bash
bash scripts/build.sh --developer-id "Developer ID Application: Your Name (TEAMID)"
```

### 4. Built-in Diagnostics & Benchmarks
```bash
# 26-Flagship lifecycle, Bento resize E2E, AI generation & 0-Byte purge smoke test
./Modiv-Dev.app/Contents/MacOS/Modiv --smoke

# Measure live phys_footprint, RSS, render latency & 0-Byte purge guarantee
./Modiv-Dev.app/Contents/MacOS/Modiv --ram-check
```

---

## Repository Structure

```text
.
├── Package.swift                  # SwiftPM manifest (CModivRuntime, ModivBrokers, ModivCore, Modiv)
├── Resources/
│   ├── Info.plist                 # Native macOS app & TCC usage descriptions
│   └── BundledPlugins/            # SHA-256 pinned bundled Wasm plugins
├── Sources/
│   ├── CModivRuntime/             # C FFI bridge to Rust Wasmtime runtime
│   ├── ModivBrokers/              # 35+ low-level macOS native framework brokers
│   ├── ModivCore/                 # Vault, PurgeEngine, Catalog, Marketplace, AI Generator, SecurityGate
│   └── Modiv/                     # SwiftUI Liquid Glass Hub, Bento Dashboard, 26 Flagship Studios
├── Tests/ModivCoreTests/          # 97 XCTests (DesignLint, E2E, Vault, Wasm, Wave 1-4)
├── rust/                          # Rust Wasm sandbox host (modiv-runtime) & Wasm plugins
├── marketplace-worker/            # Cloudflare Worker reference for remote plugin registry
├── scripts/build.sh               # Unified Rust + Swift + codesign + smoke build script
└── docs/                          # Architecture, Design System, and 36-App Research Catalog
```

---

<div align="center">
  <sub>Built natively for macOS with Swift, SwiftUI, AppKit, CoreGraphics, CoreAudio, and Rust WebAssembly.</sub>
</div>
