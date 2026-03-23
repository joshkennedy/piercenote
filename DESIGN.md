# Design System — PierceNote

## Product Context
- **What this is:** Native macOS app that transcribes sermon audio and generates content (summaries, discussion guides, social posts) using local/cloud LLMs
- **Who it's for:** Church staff — pastors, admins, comms teams. Non-technical users who want it to just work.
- **Space/industry:** Church media tools, sermon transcription
- **Project type:** macOS utility app (SwiftUI + SwiftData)

## Aesthetic Direction
- **Direction:** Friendly utility — warm, calm, approachable. Like Things 3 or Craft.
- **Decoration level:** Intentional — Liquid Glass translucency provides depth and visual interest without decorative elements
- **Mood:** Trustworthy, effortless, native. The app should feel like Apple built it. Users should never feel intimidated or overwhelmed.
- **Platform commitment:** macOS-native first. Lean into platform conventions, not against them.

## Liquid Glass Strategy
- **macOS 26+ (Tahoe):** Use `.glassEffect()` and Liquid Glass materials for toolbars, sidebars, inspector panels, sheets, and popovers. Translucent surfaces with vibrancy create depth without hard borders or drop shadows.
- **macOS 14-15 fallback:** Use `.regularMaterial`, `.thinMaterial`, `.ultraThinMaterial` for similar translucency. Falls back gracefully to solid `.background` surfaces where materials aren't supported.
- **Surface hierarchy:**
  - **Thin (`.ultraThinMaterial`)** — workspace content backgrounds, subtle depth
  - **Regular (`.regularMaterial`)** — sidebar, inspector panels
  - **Thick (`.thickMaterial`)** — toolbars, popovers, sheets, modal overlays
  - **Solid (`.background`)** — fallback for pre-Tahoe, or anywhere text readability requires it

## Typography
- **Display/Hero:** SF Pro Rounded — for onboarding titles, empty state headings, and the app name. Adds warmth without loading a custom font.
- **Body:** SF Pro (system default) — respects macOS conventions, excellent readability, supports Dynamic Type
- **UI/Labels:** SF Pro (same as body, varied by weight)
- **Data/Tables:** SF Pro with `.monospacedDigit()` for tabular numbers in durations, counts, timestamps
- **Code/Templates:** SF Mono — for template prompt editing, transcript display, variable tokens
- **Loading:** All system fonts — zero loading overhead
- **Scale:** Follow Apple HIG type styles: `.largeTitle`, `.title`, `.title2`, `.title3`, `.headline`, `.body`, `.callout`, `.subheadline`, `.footnote`, `.caption`, `.caption2`

## Color
- **Approach:** System-native — zero custom colors
- **Accent:** `.accentColor` — inherits user's System Settings choice (blue, purple, pink, red, orange, yellow, green, graphite). The app has no color opinion of its own.
- **Text:** `.primary`, `.secondary`, `.tertiary` — system label colors, auto-adapt to light/dark
- **Semantic status:**
  - Success: `.green` — processing complete
  - Warning: `.orange` — stale outputs, attention needed
  - Error: `.red` — processing failed
  - Info: `.blue` — neutral informational
- **Backgrounds:** System materials (see Liquid Glass Strategy above) — no hardcoded background colors
- **Dark mode:** Fully automatic via system semantic colors and materials. No manual dark mode overrides needed.

## Spacing
- **Base unit:** 8px
- **Density:** Comfortable — generous but not wasteful. Church staff aren't power users optimizing for density.
- **Scale:** XS(4) SM(8) MD(16) LG(24) XL(32) 2XL(48) — defined in Theme.swift
- **Mapping:** Use Theme.spacingXS/SM/MD/LG/XL constants throughout. Never hardcode pixel values.

## Layout
- **Approach:** Grid-disciplined — strict alignment within NavigationSplitView columns
- **Structure:** Sidebar (190-220pt) + Workspace (flexible, min 400pt) + Inspector (250-300pt, collapsible)
- **Max content width:** Unconstrained within workspace (follows window width)
- **Border radius:**
  - sm: 6px — small controls, chips, badges
  - md: 10px — buttons, inputs, cards, list rows
  - lg: 14px — panels, sheets, grouped sections
  - xl: 20px — modal windows, onboarding cards

## Motion
- **Approach:** Minimal-functional — only transitions that aid comprehension
- **SwiftUI defaults:** Use `.animation(.default)` for state transitions. No custom spring animations, no entrance effects, no scroll-driven motion.
- **Easing:** System defaults (SwiftUI handles this)
- **Duration:** System defaults. The app should feel instant and responsive, not performative.
- **Exceptions:** Processing progress bar animates smoothly. Inspector panel open/close uses system sidebar animation.

## Decisions Log
| Date | Decision | Rationale |
|------|----------|-----------|
| 2026-03-23 | System accent color, no custom accent | App adapts to every user's preference — feels native, not branded |
| 2026-03-23 | Liquid Glass + material fallbacks | Premium feel on macOS 26, still polished on 14-15 |
| 2026-03-23 | SF Pro Rounded for display only | Adds warmth in first-impression moments without custom font overhead |
| 2026-03-23 | All system semantic colors | Zero maintenance for dark mode, accessibility, and future OS themes |
| 2026-03-23 | Minimal-functional motion | Church staff want speed and reliability, not animation showcase |
| 2026-03-23 | Comfortable spacing density | Target users are non-technical — breathing room signals approachability |
