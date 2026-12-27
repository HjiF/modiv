<div align="center">

<img src="docs/assets/modiv-icon.png" alt="Modiv App Icon" width="112" height="112" />

# Modiv

**100% Free & Open-Source Native macOS Platform — 26 Flagship Studios, 0-Byte Uninstall.**

*Replaces 36 top paid & open-source macOS utilities ($1,228/yr value) inside one ultra-lightweight Swift + Rust app.*

**English** &nbsp;|&nbsp; **[한국어](README.ko.md)** &nbsp;|&nbsp; **[日本語](README.ja.md)** &nbsp;|&nbsp; **[简体中文](README.zh-CN.md)**

<br />

[![GitHub Stars](https://img.shields.io/github/stars/ezBuilder/modiv?style=for-the-badge&color=F59E0B&label=Star%20on%20GitHub)](https://github.com/ezBuilder/modiv/stargazers)
[![License: GPL v3](https://img.shields.io/badge/License-GPLv3-0EA5E9?style=for-the-badge)](LICENSE)
[![macOS](https://img.shields.io/badge/macOS-14.0%2B_Apple_Silicon_%2F_Intel-0F172A?style=for-the-badge)](https://github.com/ezBuilder/modiv/releases)
[![Swift & Rust](https://img.shields.io/badge/Swift_5.10_+_Rust-2563EB?style=for-the-badge)](Package.swift)
[![Flagships](https://img.shields.io/badge/Curated_Store-26_Studios-0284C7?style=for-the-badge)](#26-native-flagship-studios)
[![Languages](https://img.shields.io/badge/i18n-8_Languages-334155?style=for-the-badge)](#internationalization-8-languages)
[![Zero Residue](https://img.shields.io/badge/Uninstall_Residue-0_Bytes-1E293B?style=for-the-badge)](#zero-residue-0-byte-vault-and-separated-core-engine)
[![Sponsors](https://img.shields.io/badge/Sponsor-GitHub_Sponsors-DB2777?style=for-the-badge)](https://github.com/sponsors/ezBuilder)

<br />

[Download Latest Release](https://github.com/ezBuilder/modiv/releases) &nbsp;&middot;&nbsp;
[Star this Repo](https://github.com/ezBuilder/modiv) &nbsp;&middot;&nbsp;
[Request a New Module](https://github.com/ezBuilder/modiv/issues/new?template=module-request.yml) &nbsp;&middot;&nbsp;
[Report a Bug](https://github.com/ezBuilder/modiv/issues/new?template=bug-report.yml) &nbsp;&middot;&nbsp;
[Feature Request](https://github.com/ezBuilder/modiv/issues/new?template=feature-request.yml)

<br />

> **If Modiv replaced even one paid Mac app or freed up your RAM, click `Star` at the top right — it takes 1 second, keeps Modiv 100% free forever, and helps more Mac users discover it.**

<br />

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="docs/assets/hero-home-dark.png" />
  <source media="(prefers-color-scheme: light)" srcset="docs/assets/hero-home-light.png" />
  <img src="docs/assets/hero-home-dark.png" alt="Modiv Bento Dashboard" width="100%" />
</picture>

</div>

---

## Why Modiv?

Most macOS power users install **10 to 20 separate resident apps and background daemons** for clipboard history, drag-to-edge window snapping, external monitor DDC, MX Master mouse tuning, battery charge limiting, disk cleanup, and local audio mixing. The result is gigabytes of wasted RAM and leftover `.plist` debris scattered across `~/Library`.

**Modiv** consolidates all of them into a single, auditable, 100% free open-source native app.

| Metric | 20–36 Standalone Utilities | **Modiv** |
|---|---:|---:|
| **Background Daemons** | 12–20+ (e.g. Logi Options+ alone: 829 MB) | **1 optional Core Engine** (UI can close safely) |
| **Measured Memory (`phys_footprint`)** | 1.5 GB – 3.0 GB+ | **~47 MB** |
| **Uninstall Residue** | Scattered `~/Library/Preferences` & caches | **0 Bytes** (Single opaque Vault) |
| **Network & Privacy** | Cloud accounts & forced telemetry | **100% Local & Auditable Open Source** |
| **Annual Software Cost** | **$1,228 / yr** | **$0 Forever (GPL-3.0 License)** |
| **Store Quality** | Fragmented installs & inconsistent UI | **Curated Official Store + 1-Click Starter Packs** |

---

## Official Curated Store & 1-Click Starter Packs

Install only the studios you need in one click, or pick a curated starter pack (**Mac Essentials**, **Developer Pro**, **Hardware & Desk Setup**, **Creator & Focus**). Every module can be purged cleanly down to **0 Bytes** at any time.

- **Built-in Auto-Updates**: Checks GitHub Releases with SHA-256 verification and 1-click installer download.
- **Built-in Announcements Center**: Live release notes and module notices inside the app.
- **1-Click Module Feedback & New Module Requests**: Report a bug on any module (with auto-filled macOS/chip/module version) or request a new official store module directly from Modiv.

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
      <p align="center"><strong>#13 MX Mouse Pro (HID++ 2.0)</strong><br />1:1 MX Master 3/3S hardware DPI, MagSpeed SmartShift, 10x low-speed scroll boost, and 5-way thumb gestures without Logi Options+ bloat</p>
    </td>
    <td width="50%">
      <img src="docs/assets/studio-clipboard.png" alt="Clipboard Pro Studio" width="100%" />
      <p align="center"><strong>#1 Clipboard Pro (FTS5 & Vision OCR)</strong><br />Multi-UTI pinboards, 0.3s on-device OCR, Pure Paste, and automatic filtering for 11 password managers</p>
    </td>
  </tr>
  <tr>
    <td width="50%">
      <img src="docs/assets/studio-stats.png" alt="System Monitor Pro Studio" width="100%" />
      <p align="center"><strong>#2 System Monitor Pro (Apple Silicon)</strong><br />Live P/E core load, IOReport power (W), thermals, network/SSD telemetry, and mic/camera privacy guard</p>
    </td>
    <td width="50%">
      <img src="docs/assets/hero-home-light.png" alt="Bento Dashboard & Display DDC Pro" width="100%" />
      <p align="center"><strong>Bento Dashboard & Display DDC Pro</strong><br />Pixel-exact drag/resize Bento dashboard, Apple Silicon 1:1 IOAVService DDC sync, RGB/ColorSync/HDR, rotation, mirroring, and monitor factory reset</p>
    </td>
  </tr>
</table>

---

## 26 Native Flagship Studios

### Productivity & Workflow
| # | Flagship Studio | Replaces (Commercial / OSS) | Core Native Tech | Est. Savings |
|---:|---|---|---|---:|
| 1 | **Clipboard Pro** (`modiv.clipboard`) | Paste, Pure Paste / Maccy | Multi-UTI Pinboard, SQLite FTS5, Vision OCR, ConcealedType Guard | $30/yr |
| 5 | **Notch & File Shelf** (`modiv.shelf`) | Dropover, Yoink, Alcove, Bartender / BoringNotch, Ice | Shake-to-Stash Shelf, Notch Media HUD, LAN Share, MenuBar | $48/yr |
| 9 | **Window Studio** (`modiv.window`) | Rectangle Pro / Rectangle, AeroSpace, AltTab, Loop | Drag-to-Edge Glass Snap, 17 Shortcuts, Zero-SIP `AXUIElement`, Live Switcher | $10/yr |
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
| 6 | **Display DDC Pro** (`modiv.display`) | BetterDisplay Pro / MonitorControl | 1:1 `IOAVService` Bus Match, True VCP Sync, RGB/HDR/ICC, Rotation, Factory Reset | $22/yr |
| 7 | **Audio Mixer Pro** (`modiv.audio`) | SoundSource, ToothFairy / CoreAudio | macOS 14.2+ Native `ProcessTap` (No Kext), 10-Band EQ, BT Mic Guard | $56/yr |
| 8 | **Battery Guard** (`modiv.power`) | AlDente Pro, Lungo / Amphetamine | Live Power Flow (W), Charge Sailing, Persistent `IOPMAssertion` Keep-Awake | $19/yr |
| 11 | **Input & Pointer Pro** (`modiv.input`) | BetterMouse / Mos, LinearMouse, Input Source Pro | Per-App/URL IME Switch, Caret HUD, Inertia Scroll | $8/yr |
| 13 | **MX Mouse Pro** (`modiv.mxmouse`) | Logi Options+, SteerMouse / logiops | Direct HID++ 2.0 Driver, 1:1 DPI/Scroll, MagSpeed, Low-Speed Boost, Gestures | $30/yr |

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
| 3 | **Deep Cleaner & Disk Map** (`modiv.cleaner`) | CleanMyMac, DaisyDisk / Mole, Pearcleaner, Latest | 60fps Radial Sunburst Map, LaunchAgent/Helper Deep Purge, Trash Sentinel | $50/yr |
| 12 | **DevOps Local Hub** (`modiv.devports`) | PortKiller / Sloth, OrbStack, Homebrew Services | `libproc` Port Inspector, Docker/OrbStack UDS, Own-UID Kill | $15/yr |
| 20 | **NetGuard Pro** (`modiv.netguard`) | Little Snitch, WiFi Explorer / LuLu, KnockKnock | Outbound Socket Audit, `SecStaticCode` Startup Check, CoreWLAN | $96/yr |

---

## Architecture & Performance

### Zero-Residue 0-Byte Vault & Separated Core Engine
- **Single-Vault Isolation**: No module ever scatters files into `~/Library/Preferences` or caches. Removing a module purges its vault scope down to verified **0 Bytes**.
- **Core Engine Daemon Separation**: Optional `SMAppService` background Core Engine (`Modiv --core-daemon`) keeps Window Snap, MX Mouse, Keep Awake, and Clipboard running seamlessly even when the main hub window is closed.

```text
~/Library/Application Support/Modiv/Vault/
  ├── vault.sqlite           # Unified WAL database (KV, FTS5, telemetry)
  └── plugins/<plugin_id>/   # Scoped plugin storage (0 Bytes on purge)
```

---

## Build & Verify from Source

### Prerequisites
- macOS 14.0+ (Apple Silicon / Intel)
- Xcode 16+ / Swift 5.10+
- Rust toolchain (`rustup target add wasm32-unknown-unknown`)

```bash
# 1. Run test suite
swift test

# 2. Build development bundle + 26-flagship & 1px Bento E2E smoke check
bash scripts/build.sh

# 3. Build Developer ID signed release bundle
bash scripts/build.sh --developer-id "Developer ID Application: Your Name (TEAMID)"
```

---

## Internationalization (8 Languages)

Modiv automatically follows macOS system language and supports instant live switching across **8 languages** from the titlebar or Settings:
**한국어 (Korean)** · **English** · **日本語 (Japanese)** · **简体中文 (Simplified Chinese)** · **繁體中文 (Traditional Chinese)** · **Español (Spanish)** · **Deutsch (German)** · **Français (French)**.

---

## Community, Requests & Support

- **Star Modiv on GitHub**: Click **Star** in the top-right corner — the fastest free way to support development and unlock higher visibility across Mac developer communities.
- **Share with Mac Users**: [Share on X](https://twitter.com/intent/tweet?text=Modiv%20replaces%20%241%2C228%2Fyr%20of%20paid%20macOS%20utilities%20(Logi%20Options%2B%2C%20BetterDisplay%2C%20Rectangle%2C%20CleanShot%2C%20CleanMyMac)%20in%20one%2047MB%20free%20open-source%20Swift%2BRust%20app.&url=https%3A%2F%2Fgithub.com%2FezBuilder%2Fmodiv) &nbsp;&middot;&nbsp; [Share on Threads](https://www.threads.net/intent/post?text=Modiv%20replaces%20%241%2C228%2Fyr%20of%20paid%20macOS%20utilities%20in%20one%2047MB%20free%20open-source%20app%20https%3A%2F%2Fgithub.com%2FezBuilder%2Fmodiv) &nbsp;&middot;&nbsp; [Submit on Hacker News](https://news.ycombinator.com/submitlink?u=https%3A%2F%2Fgithub.com%2FezBuilder%2Fmodiv&t=Modiv%20%E2%80%93%20100%25%20free%20open-source%20Swift%2BRust%20macOS%20platform%20replacing%2036%20utilities%20in%2047MB)
- **Request a New Store Module**: [Open a Module Request](https://github.com/ezBuilder/modiv/issues/new?template=module-request.yml) (top-voted modules are prioritized for native development)
- **Report a Module Bug**: [Open a Bug Report](https://github.com/ezBuilder/modiv/issues/new?template=bug-report.yml)
- **Contribute**: Read [CONTRIBUTING.md](CONTRIBUTING.md)
- **Sponsor Development**: [GitHub Sponsors](https://github.com/sponsors/ezBuilder)
- **Security / Direct Contact**: `builder.ez+modiv@gmail.com`

---

## Star History

<div align="center">
<a href="https://star-history.com/#ezBuilder/modiv&Date">
 <picture>
   <source media="(prefers-color-scheme: dark)" srcset="https://api.star-history.com/svg?repos=ezBuilder/modiv&type=Date&theme=dark" />
   <source media="(prefers-color-scheme: light)" srcset="https://api.star-history.com/svg?repos=ezBuilder/modiv&type=Date" />
   <img alt="Star History Chart" src="https://api.star-history.com/svg?repos=ezBuilder/modiv&type=Date" width="100%" />
 </picture>
</a>
</div>

---

<div align="center">
  <sub>GPL-3.0 License &middot; Built natively for macOS with Swift, SwiftUI, AppKit, CoreGraphics, IOKit, CoreAudio, and Rust.</sub>
</div>
