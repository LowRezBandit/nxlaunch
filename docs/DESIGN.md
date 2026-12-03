---
name: nxLaunch
description: "An ultra-lightweight, controller-first, TV-mode macOS game launcher."
colors:
  nx-cyan: "#48bfe3"
  warm-cream: "#fff0d6"
  obsidian-stage: "#0e0e10"
  graphite-card: "#1b1b1e"
  nx-white: "#f8f9fa"
  muted-text: "rgba(255, 255, 255, 0.55)"
  subtle-border: "rgba(255, 255, 255, 0.10)"
  modal-scrim: "rgba(0, 0, 0, 0.70)"
typography:
  display:
    fontFamily: "-apple-system, BlinkMacSystemFont, 'SF Pro Display', sans-serif"
    fontSize: "34px"
    fontWeight: 700
    lineHeight: 1.15
    letterSpacing: "-0.01em"
  headline:
    fontFamily: "-apple-system, BlinkMacSystemFont, 'SF Pro Display', sans-serif"
    fontSize: "28px"
    fontWeight: 600
    lineHeight: 1.2
    letterSpacing: "0em"
  title:
    fontFamily: "-apple-system, BlinkMacSystemFont, 'SF Pro Text', sans-serif"
    fontSize: "21px"
    fontWeight: 600
    lineHeight: 1.25
    letterSpacing: "0em"
  body:
    fontFamily: "-apple-system, BlinkMacSystemFont, 'SF Pro Text', sans-serif"
    fontSize: "18px"
    fontWeight: 500
    lineHeight: 1.35
    letterSpacing: "0em"
  label:
    fontFamily: "-apple-system, BlinkMacSystemFont, 'SF Pro Text', sans-serif"
    fontSize: "13px"
    fontWeight: 600
    lineHeight: 1.2
    letterSpacing: "0.06em"
rounded:
  pill: "8px"
  row: "12px"
  toast: "18px"
  modal: "24px"
  launch-icon: "36px"
spacing:
  xs: "4px"
  sm: "8px"
  md: "10px"
  lg: "24px"
components:
  game-tile:
    backgroundColor: "{colors.graphite-card}"
    textColor: "{colors.nx-white}"
    typography: "{typography.title}"
  hint-button:
    textColor: "{colors.nx-white}"
    typography: "{typography.body}"
    rounded: "{rounded.pill}"
    padding: "4px 8px"
  modal-card:
    backgroundColor: "{colors.graphite-card}"
    textColor: "{colors.nx-white}"
    rounded: "{rounded.modal}"
  settings-row:
    backgroundColor: "{colors.graphite-card}"
    textColor: "{colors.nx-white}"
    typography: "{typography.body}"
    rounded: "{rounded.row}"
  toast-pill:
    backgroundColor: "{colors.graphite-card}"
    textColor: "{colors.nx-white}"
    typography: "{typography.body}"
    rounded: "{rounded.toast}"
---

# Design System: nxLaunch

## Overview

**Creative North Star: "The Tactile Living-Room Console"**

nxLaunch is designed as a dark, calm obsidian stage where game artwork supplies the color and focused tiles lift with a luminous squircle ring. Built in pure AppKit and CoreAnimation for 10-foot couch legibility as well as desk use, the interface stays quiet at rest and responds with crisp, immediate physical feedback—scale, glow, Zen audio, and controller haptics—when navigated.

Every surface respects strict input parity: controller, keyboard, and mouse/trackpad share the same focus states, hints, and hierarchy. Chrome recedes into dark graphite trays and translucent scrims so the player's library remains the unmistakable centerpiece.

**Key Characteristics:**
- Dark-first obsidian stage with high-contrast white and muted-white typography for 10-foot readability
- Game-adaptive vibrant accent extraction for selection rings and dynamic backdrops, paired with 9 static theme swatches
- Continuous-curve squircle geometry matching native macOS and `nxCompile` icon proportions (`0.225` corner ratio)
- Flat-by-default resting surfaces that lift with ambient glow and subtle motion only on focus, hover, or launch

## Colors

The palette pairs a near-black neutral stage with Electric NX Cyan and Warm Cream accents, allowing vibrant game icon artwork to dominate the canvas.

### Primary
- **Electric NX Cyan** (`nx-cyan`): Primary brand and active-state accent used for toggle switches, active focus highlights, and system status indicators.

### Secondary
- **Warm Cream** (`warm-cream`): Secondary warm accent reserved for subtle contrast details and warm-toned highlights against the dark stage.

### Neutral
- **Obsidian Stage** (`obsidian-stage`): Root window canvas that frames the game library with minimal distraction.
- **Graphite Card** (`graphite-card`): Elevated container surface for modal cards (Settings, Onboarding, Folder Picker), toast pills, and tile backing.
- **NX White** (`nx-white`): Primary foreground text, SF Symbols, and controller glyph tinting at 90–100% opacity.
- **Muted Text** (`muted-text`): Secondary metadata, inactive labels, and subtle hints at 55% white opacity.
- **Subtle Border** (`subtle-border`): Hairline 1px borders separating dark trays and modal cards from the stage.
- **Modal Scrim** (`modal-scrim`): 70% black backdrop behind modal overlays to focus attention on Settings, Onboarding, or Folder Picker flows.

### Named Rules
**The Artwork-First Accent Rule.** Static UI chrome stays neutral (`obsidian-stage` and `graphite-card`); vibrant color enters primarily through the selected game's extracted `vibrantAccentColor()` or the user's chosen static theme backdrop.

## Typography

**Display Font:** SF Pro Display (system sans-serif)
**Body Font:** SF Pro Text (system sans-serif)
**Label/Mono Font:** SF Pro Text (uppercase/semibold for section headers) and `monospacedDigitSystemFont` for live clock/battery readouts.

**Character:** Clean, authoritative Apple system typography tuned for 10-foot TV legibility—generous weights (medium to bold) and clear size steps ensure game titles, section headers, and controller hints remain effortless to scan from across a room.

### Hierarchy
- **Display** (700 bold, 34px, 1.15 line-height, -0.01em tracking): Launch spotlight game title and empty-state/hero titles.
- **Headline** (600 semibold, 28px, 1.2 line-height): Modal card titles (Settings) and empty-library headings.
- **Title** (600 semibold, 21px, 1.25 line-height): Game tile titles beneath focused cards and folder picker headings (24px in Folder Picker).
- **Body** (500 medium, 18px, 1.35 line-height): Settings row values, toast notifications, hint bar labels, and monospaced status readouts.
- **Label** (600 semibold, 13px, 1.2 line-height, 0.06em tracking, uppercase): Settings section headers (`LIBRARY`, etc.), onboarding step labels, and compact chip/subtitle text.

### Named Rules
**The Tabular Status Rule.** Live status readouts such as battery percentage and time always use `monospacedDigitSystemFont` so numbers never jitter horizontally as values update.

## Layout

The main launcher fills the screen (or window) with a generous, edge-to-edge stage supporting five density presets (`Grid S/M/L` and `Shelf M/L`). Top status indicators and bottom controller/keyboard hint bars anchor the perimeter, while the center stage gives game tiles room to scale upward on selection without clipping neighbors.

Modal flows (Settings, Onboarding, Folder Picker) center a fixed-proportion `graphite-card` container over a `modal-scrim` backdrop, using vertical `NSStackView` rows with `10px` row spacing and `24px` horizontal hint-bar spacing.

## Elevation & Depth

Surfaces are flat by default and convey depth through tonal layering (`obsidian-stage` → `graphite-card`), `1px` hairline borders (`subtle-border`), and state-driven ambient glow shadows. Shadows never clutter resting grids; instead, they activate and pulse when a tile is hovered or selected, or when a game icon launches into the center spotlight.

### Shadow Vocabulary
- **Resting Tile** (`0 -4px 10px rgba(0, 0, 0, 0.45)`): Soft grounding shadow beneath unselected game tiles.
- **Hovered Tile** (`0 -4px 13px rgba(0, 0, 0, 0.55)`): Slightly deeper lift on pointer hover.
- **Selected Tile Glow** (`0 -4px 22px <selectedBorder>` with `0.38–0.70` pulsing opacity over `1.6s`): Luminous game-colored halo around the active tile.
- **Toast Pill** (`0 -4px 14px rgba(0, 0, 0, 0.55)`): Floating notification shadow above the main stage.
- **Launch Spotlight** (`0 -4px 26px rgba(0, 0, 0, 0.55)`): Deep elevation for the centered icon during game launch.

### Named Rules
**The Flat-By-Default Rule.** Surfaces remain calm and flat at rest; luminous shadows and scale transforms appear only as a direct response to focus, hover, or launch state.

## Shapes

Every rounded container uses `CALayerCornerCurve.continuous` (Apple's smooth squircle curve) rather than circular arcs:

- **Game Tiles:** Nested concentric squircles where the inner artwork uses a `0.225` corner-to-size ratio (matching `nxCompile` icons) and the outer `cardBox` adds the border inset (`outerRadius = imageRadius + inset`).
- **Modals:** Generous `24px` continuous radius on Settings, Onboarding, and Folder Picker cards.
- **Toasts & Pills:** `18px` continuous radius for floating toast pills; `10px` for path pills and primary folder rows; `8px` for interactive hint buttons and compact chips.
- **Controls:** `12px` radius for settings rows and theme swatches; `13px` pill track with `10px` circular thumb for toggle switches; `4px` / `3px` for pagination dots.

### Named Rules
**The Concentric Squircle Rule.** Outer selection borders and inner game artwork must share concentric continuous curves (`outerRadius = imageRadius + inset`) so the spinning gradient ring hugs the icon without pinch points.

## Components

Components feel tactile, immediate, and controller-native—every interactive element provides clear visual focus, hover tracking, and matching controller/keyboard hints.

### Game Tile
The signature component of nxLaunch: a square squircle icon card with an animated spinning gradient border and marquee title reveal on selection.
- **Shape:** Concentric continuous squircle (`0.225` inner ratio + `inset`).
- **States:** At rest, the border ring and title are hidden (`opacity: 0`). On selection, the card scales up over `0.14s`, reveals the title, pulses its ambient shadow (`1.6s` ease-in-out), and rotates a multi-stop conic/gradient border (`3.5s` linear).

### Hint Button
Interactive footer/header action pill pairing a `ControllerGlyphs` icon or SF Symbol with a `18px` medium label.
- **Shape:** Continuous pill (`8px` radius) with `4px 8px` internal padding when tappable (`0px` horizontal padding when display-only).
- **States:** `nx-white` at 90% opacity at rest; responds to mouse hover (`NSTrackingArea`), click, keyboard shortcut, and controller button press.

### Modal Card (Settings / Onboarding / Folder Picker)
Centered dark tray over a `70%` black scrim.
- **Shape:** Continuous `24px` radius.
- **Background & Border:** `graphite-card` fill with a `1px` hairline border (`rgba(255, 255, 255, 0.12)`).
- **Header:** Centered `28px` semibold title with a top-right `xmark.circle.fill` close button at `45%` white opacity.

### Settings Row & Toggle
Full-width horizontal row inside modal cards for toggles, theme swatches, and folder actions.
- **Shape:** Continuous `12px` radius for rows; `13px` pill track with `10px` thumb for toggles.
- **Typography:** `20px` medium row title with `18px` medium current value.

### Toast Pill
Transient feedback banner floating over the bottom/center stage.
- **Shape:** Continuous `18px` radius.
- **Background & Shadow:** `graphite-card` with `Toast Pill` shadow (`14px` blur, `0.55` opacity) and `18px` semibold white label.

## Do's and Don'ts

### Do:
- **Do** use `CALayerCornerCurve.continuous` on all rounded `CALayer` surfaces and keep tile borders concentric with the `0.225` icon ratio.
- **Do** support controller, keyboard, and mouse/trackpad (`NSTrackingArea` + `mouseDown`) equally on every interactive control.
- **Do** wrap `CALayer` frame/mask updates inside `CATransaction.setDisableActions(true)` during `layout()` to prevent unintended resize animations.
- **Do** pause background animations, timers, and icon caches while a launched game is active.

### Don't:
- **Don't** hardcode platform-specific controller button names; always read from `ControllerGlyphs` so Xbox, PlayStation, and Switch icons adapt automatically.
- **Don't** clutter resting grids with permanent borders, badges, or heavy drop shadows—let focus state carry the visual emphasis.
- **Don't** use variable-width fonts for live numeric readouts (battery, clock); use `monospacedDigitSystemFont`.
