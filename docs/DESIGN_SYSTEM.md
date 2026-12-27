# Modiv Design System

Modiv follows a native macOS **Liquid Glass & Borderless** design language built strictly on SwiftUI and AppKit tokens (`Sources/Modiv/Design.swift`).

## Core Principles

1. **Zero Emojis**: Emojis and color pictographs are strictly disallowed across UI chrome, icons, badges, notifications, documentation, and source code (enforced automatically by `DesignLintTests`). Only user-owned content (such as clipboard text) is preserved verbatim.
2. **Borderless Surface Hierarchy**: Cards, rows, inputs, and panels avoid decorative hairline `.border(` strokes. Visual hierarchy comes from layered surface luminance, generous spacing, subtle ambient depth, and clear typography.
3. **Unified System Iconography**: Exclusively uses macOS **SF Symbols** and real `NSWorkspace` application icons.
4. **High-Contrast Semantic Palette**: System Blue (`#2563EB`) for primary actions and active selection; semantic Blue/Cyan/Amber/Red tokens for status and destructive actions. Low-contrast `.green` status text is disallowed.
5. **Tabular Numerals & Layout Stability**: All live metrics (RAM, CPU %, wattage, brightness %, dwell ms, remaining bytes) use `.monospacedDigit()` and fixed container heights to prevent horizontal jitter or vertical bounce during live updates.
6. **1px Bento Grid Discipline**: Dashboard cards align strictly to a pixel-exact Bento grid with responsive reflow and autonomous drag/resize support.

## Spacing & Typography Scale

| Category | Standard |
| --- | --- |
| **Spacing Scale** | `4 / 8 / 12 / 16 / 20 / 26 pt` |
| **Surface Corner Radius** | `10 pt` (chips/controls), `14 pt` (cards), `18 pt` (hero surfaces) |
| **Typography** | macOS system sans-serif (`SF Pro` / `Apple SD Gothic Neo`), `SF Mono` for metrics, ports, hashes, and code |
| **Appearance** | Full Light & Dark mode parity with instant switching |
