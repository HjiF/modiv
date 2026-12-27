## Summary

<!-- Describe what this PR changes and why. -->

## Target Branch

- [ ] This PR targets `develop` (all development and fixes must merge into `develop`; `main` is reserved for verified releases).

## Related Issue

Closes #

## Verification Checklist

- [ ] **Zero Residue**: Any new state is stored strictly inside `VaultStorage` (no scattered `~/Library/Preferences` files).
- [ ] **No Emojis & Clean UI**: Zero emojis in code/UI/docs, borderless Liquid Glass surfaces, no decorative `.border(` or `.green` status accents.
- [ ] **File Size Hygiene**: Modified or created source files stay under 1,500 lines (hard limit 2,000 lines).
- [ ] **Tests Passed**:
  - [ ] `swift test --filter "DesignLintTests"`
  - [ ] Affected Swift unit tests (`swift test --filter ...`)
  - [ ] `cargo test --manifest-path rust/Cargo.toml` (if Rust runtime or Wasm plugins changed)

## Screenshots (if UI changed)

<!-- Attach before/after screenshots for light and dark mode if applicable. -->
