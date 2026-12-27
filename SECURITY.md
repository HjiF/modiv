# Security Policy

## Supported Versions

Modiv provides active security updates for the latest release on the `main` branch.

| Version | Supported |
| --- | --- |
| `1.0.x` (latest) | Yes |
| `< 1.0.0` | No |

## Reporting a Vulnerability

Please **do not** open a public GitHub issue for security vulnerabilities, privilege escalation, sandbox bypasses, or supply-chain issues.

Report vulnerabilities privately through one of these channels:

1. **GitHub Private Vulnerability Reporting** (preferred once public): `Security -> Advisories -> Report a vulnerability`
2. **Direct Security Email**: `builder.ez+modiv@gmail.com` (subject prefix: `[SECURITY]`)

Include reproduction steps, affected Modiv version, macOS version, and impact assessment. You will receive an acknowledgement within 72 hours.

## Architectural Security Guarantees

Because Modiv integrates low-level macOS APIs (Accessibility, Input Monitoring, HID++, IOAVService, CoreAudio ProcessTap, and Full Disk Access), security boundaries are enforced in depth and regression-tested in `Tests/ModivCoreTests/SecurityGateAndPerfTests.swift` and `AutoUpdateE2ETests.swift`:

- **100% Local Execution & Zero Telemetry**: No account login, no analytics SDK, no background cloud sync. All user data stays inside a single opaque Vault (`~/Library/Application Support/Modiv/Vault/`).
- **Atomic Self-Updater Verification**: App updates enforce HTTPS-only GitHub Release URLs, fail-closed `.sha256` integrity checks, `codesign --verify --deep --strict`, Bundle ID + Developer ID Team ID matching, downgrade prevention, and atomic `.app` swap with automatic rollback.
- **Module Sandbox & Anti-Escalation**: Remote module updates reject version downgrades and silent capability escalation, enforce private/obfuscated IPv4/IPv6 SSRF blocking, and clear script caches before re-rendering.
- **Safe File & Archive Handling**: Trash/cleanup operations canonicalize symlinks (`resolvingSymlinksInPath`), reject control characters, and use safe argument delimiters (`--`). Archive extraction inspects ZIP entries via `unzip -Z` to block symlink entries and Zip-Slip traversal paths.
- **Credential Hygiene**: Vault secrets use macOS Keychain with `kSecAttrAccessibleWhenUnlockedThisDeviceOnly`. Clipboard Pro automatically excludes concealed entries (`org.nspasteboard.ConcealedType`) from 11 password managers.
- **Local LAN Shelf Hardening**: Temporary file sharing uses 24-character high-entropy tokens verified with constant-time comparison, strict CSP + `X-Content-Type-Options: nosniff` + `Cache-Control: no-store`, sanitized `Content-Disposition` headers, and a 256 MB transfer cap.
