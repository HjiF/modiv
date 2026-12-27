# Modiv Architecture

Modiv consolidates 26 native macOS utilities into a single lightweight Swift + Rust application (~47 MB typical `phys_footprint`) while maintaining strict storage isolation and zero-residue removal.

## System Topology

```mermaid
flowchart LR
    UI["Modiv Hub UI\n(SwiftUI + AppKit)"] <-->|Vault WAL + Distributed Notifications| Core["Optional Core Engine\n(Modiv --core-daemon · SMAppService)"]
    UI --> Router["Flagship Studio Router\n(26 Native Studios)"]
    Core --> Brokers["Low-Level Native Brokers"]
    Router --> Brokers
    Brokers --> HID["HID++ 2.0 (IOHIDManager)\nMX Mouse Pro"]
    Brokers --> DDC["IOAVService & ColorSync\nDisplay DDC Pro"]
    Brokers --> Audio["CoreAudio ProcessTap\nAudio Mixer Pro"]
    Brokers --> Input["GlobalEventTapHub & AXUIElement\nWindow · Input · Expander"]
    Router --> Sandbox["Rust Wasmtime / JS Sandbox\n(Community Modules)"]
    UI --> Vault[("Single Opaque Vault\nSQLite WAL + FTS5 + Scoped Plugins\n(0-Byte Uninstall)")]
    Core --> Vault
```

## Core Principles

### 1. Single Opaque Vault (Zero-Residue 0-Byte Uninstall)
Every module stores all preferences, caches, databases, and binary assets strictly under:

```text
~/Library/Application Support/Modiv/Vault/
├── vault.sqlite             # Unified WAL store (KV settings, FTS5 clipboard index, telemetry)
└── plugins/<plugin_id>/     # Per-module sandboxed directory (0 Bytes after purge)
```

When a user removes a module, `PurgeEngine` executes a 6-stage atomic cleanup (stop active hooks -> clear memory caches -> purge KV rows -> remove scoped directory -> incremental SQLite vacuum -> audit remaining bytes) and verifies `0 Bytes` remaining.

### 2. Separated Core Engine (`Modiv --core-daemon`)
Users can close the main Hub window completely without losing active desktop workflows. When enabled from Settings, `SMAppService` runs `Modiv --core-daemon` as a minimal background engine that keeps:
- Window Studio drag-to-edge snapping (with configurable dwell delay) and global shortcuts
- MX Mouse Pro HID++ 2.0 DPI, SmartShift, low-speed scroll boost, and thumb gestures
- Battery Guard persistent `IOPMAssertion` keep-awake
- Clipboard Pro background history capture and password-manager exclusion

The Hub UI automatically detects whether the Core Daemon is active and delegates low-level hooks cleanly to avoid duplicate event taps.

### 3. Atomic Signed Self-Updater
`ModivAppSelfUpdater` checks GitHub Releases over HTTPS, verifies the companion `.sha256` digest (fail-closed), mounts the DMG or extracts the archive, validates `codesign --verify --deep --strict` along with Bundle ID and Developer ID Team ID, blocks downgrades, swaps the `.app` bundle atomically with rollback protection, and cycles any stale Core Daemon process upon relaunch.

### 4. Dual-Runtime Extensibility
- **Official 26 Flagships**: Compiled directly into Swift + Apple native frameworks (`IOKit`, `CoreGraphics`, `CoreAudio`, `Vision`, `ScreenCaptureKit`, `PDFKit`, `AVFoundation`, `SFSpeechRecognizer`) for zero-latency hardware responsiveness.
- **Sandboxed Runtime**: Embedded Rust `wasmtime` (`rust/modiv-runtime`) and constrained JS sandbox (`ScriptSandbox`) with strict capability manifests, private/obfuscated IP SSRF protection, and anti-escalation upgrade checks.
