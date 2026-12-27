# macOS Permissions & Privacy Transparency

Modiv runs **100% locally on your Mac**. It contains no analytics SDK, no remote telemetry, no user accounts, and no background cloud sync.

macOS protects hardware and window-management APIs behind TCC (Transparency, Consent, and Control) permissions. Every permission requested by Modiv is optional and scoped strictly to the modules that require it — if you leave a permission off, all other modules continue working normally.

## Permission Matrix

| Permission | Category | Modules That Use It | Exact Local Purpose |
| --- | --- | --- | --- |
| **Accessibility** | Core Control | Window Studio, Pop Actions, Dialog Quick Jump, Input Pro | Read/move/resize active windows (`AXUIElement`), detect Open/Save dialogs, read selected text for Pop Actions |
| **Input Monitoring** | Core Control | MX Mouse Pro, Window Studio, Text Expander, Presenter | Observe global shortcuts, mouse thumb gestures, low-speed wheel smoothing, and text snippet triggers locally |
| **Screen Recording** | Core Control | Capture & Vision OCR, Window Switcher | Capture user-initiated regions/windows (`ScreenCaptureKit`) and render live window thumbnails |
| **System Audio Capture** | Media & Audio | Audio Mixer Pro | Per-app volume control and 10-band EQ using native macOS 14.2+ `CoreAudio ProcessTap` (zero kernel extensions) |
| **Calendar (Full Access)** | Productivity | Calendar & Focus | Display upcoming local events, 1-minute meeting alerts, and one-click meeting links |
| **Camera** | Media & Wellness | Wellness Studio (Hand Mirror) | Instant preview mirror inside the popover; `AVCaptureSession` stops immediately (`0 ms`) on close |
| **Microphone** | Media & Voice | VoiceNote & Subtitles | Local speech capture for on-device dictation |
| **Speech Recognition** | Media & Voice | VoiceNote & Subtitles | Offline `SFSpeechRecognizer` transcription and SRT/VTT subtitle export |
| **Full Disk Access** | System Maintenance | Deep Cleaner & Disk Map | Scan large developer caches, orphaned `LaunchAgents`, and system storage maps when explicitly triggered |

## Hardware & Display Permissions

- **Display DDC Pro** communicates directly over Apple Silicon `IOAVService` / I2C and standard `CoreGraphics` / `ColorSync` APIs — no kernel extension or network access is required.
- **MX Mouse Pro** communicates directly with Logitech HID++ 2.0 receivers/Bluetooth devices via `IOHIDManager` — no Logitech cloud account, web helper, or telemetry daemon is installed.

## Revoking Permissions & 0-Byte Uninstall

You can revoke any permission at any time in **System Settings -> Privacy & Security**. If you uninstall Modiv via **Settings -> Self-Uninstall**, Modiv cleanly unregisters its Login Item / Core Daemon and removes its entire Vault directory leaving **0 Bytes** behind.
