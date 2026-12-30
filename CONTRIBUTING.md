# Contributing to Modiv

Thank you for your interest in contributing to **Modiv**! Modiv is 100% free and open source under the GNU General Public License v3.0 (GPL-3.0), built to replace dozens of heavy macOS background utilities with one ultra-lightweight native Swift + Rust app.

## Branching & Release Workflow

Modiv maintains **two long-lived branches**: `develop` and `main`.

- **`develop`**: Default active development branch. All feature work, bug fixes, localization updates, and Pull Requests **must target `develop`**. Never commit WIP changes directly to `main`.
- **`main`**: Production release branch. Only verified commits merged from `develop` enter `main`, and all official version tags (`vX.Y.Z`) and GitHub Releases (`Modiv-<version>-arm64.dmg` + `.sha256`) are built strictly from `main` via `scripts/release-dmg.sh`.

## Ways to Contribute

1. **Report Bugs**: Use the [Bug Report form](https://github.com/ezBuilder/modiv/issues/new?template=bug-report.yml) (or click the feedback icon inside any module in Modiv to auto-fill system details).
2. **Request New Store Modules**: Use the [New Module Request form](https://github.com/ezBuilder/modiv/issues/new?template=module-request.yml) and upvote existing requests with reactions.
3. **Translations & UI Polish**: Help expand or refine localization across the 10 supported languages (target `develop`).
4. **Pull Requests**: Bug fixes, native broker improvements, hardware profiles, and performance optimizations are always welcome against `develop`.

## Architecture & Quality Standards

- **Zero Residue (0-Byte Uninstall)**: Every module stores all state strictly inside `VaultStorage` (`~/Library/Application Support/Modiv/vault/plugins/<id>`). Never write scattered `~/Library/Preferences/*.plist` files.
- **Native Low-Level Performance**: Prefer Apple native frameworks (`CoreGraphics`, `IOKit`, `IOHIDManager`, `IOAVService`, `CoreAudio ProcessTap`, `Vision`, `ColorSync`) and Rust crates over heavy scripting runtimes.
- **UI Craft**: Borderless macOS Liquid Glass surfaces, zero emojis in UI/docs/code, zero `.green` or decorative `.border(` strokes, exact 1px grid alignment, and single source files under 1,500 lines (hard cap 2,000 lines).
- **Local Verification Before PR**:
  ```bash
  swift test --filter "DesignLintTests"
  swift test
  ```

## Contact

For security disclosures or private inquiries, email `builder.ez+modiv@gmail.com`.
