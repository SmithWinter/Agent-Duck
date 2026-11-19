# Vibeduck 1.7.0 — Design System Specification
**Product:** Vibeduck (Native macOS Extension Converter & Manager)  
**Platform:** macOS 13+ (Ventura, Sonoma, Sequoia, Tahoe)  
**Core Framework:** SwiftUI & AppKit  
**Design Paradigm:** Two UIs over ONE layout (Standard Mode & Agent Mode)

---

## 1. Design Philosophy

Vibeduck delivers desktop utility software with two distinct personalities built on top of a single, immutable layout foundation:

1. **Standard UI (Default):**
   - Calm, understated, professional native macOS utility.
   - Strict adherence to Apple Human Interface Guidelines (HIG).
   - Crisp system typography, neutral iconography, and clear declarative terminology ("Convert to Safari", "Converted extensions", "Re-sign", "Check for Updates").
   - Feels indistinguishable from a built-in Apple Developer or Productivity utility.

2. **Agent Mode (Hidden Skin):**
   - The covert operative story: Agent D smuggles extensions (crates) out of Chromium City into the Safari Zone.
   - Agent D's authentic first-person voice: witty, charismatic, direct, never compromising clarity on permissions, errors, or Xcode workflows.
   - Story accents: Chromium City → Safari Zone route track, shipping crates, mission stamps (`CLASSIFIED` / `TUYỆT MẬT`), subtle mission-map grid coordinate texture, and secret operative badges.
   - **Zero Layout Penalty:** Agent mode alters *only* typography copy, accent visual motifs, stamps, and icon decorations. The underlying geometry, container hierarchies, bounds, and interactive controls remain 100% identical.

---

## 2. Color Palette & Semantic Tokens

### 2.1 Brand Palette (Agent D Fedora Duck)
Extracted directly from `assets/icon.svg`:
- **Teal Primary (Bright / Dark Mode Accent):** `#2CD5C4` (rgb(44, 213, 196))
- **Teal Mid (Standard Light Mode Accent):** `#16A094` (rgb(22, 160, 148))
- **Teal Deep (Hover / Active State):** `#0C625B` (rgb(12, 98, 91))
- **Charcoal Anchor:** `#1D252A` (rgb(29, 37, 42))

### 2.2 System-Adaptive Surface Ladder
macOS appearance adaptive tokens (`NSColor(name: nil) { appearance in ... }`):

| Token Name | Light Mode Value | Dark Mode Value | Semantic Role |
| :--- | :--- | :--- | :--- |
| `Theme.Colors.canvas` | `#F5F5F7` | `#1A1A1C` | Window base canvas background |
| `Theme.Colors.surface` | `#FFFFFF` | `#222225` | Base card surface (opaque or translucent) |
| `Theme.Colors.surfaceElevated` | `#F0F0F2` | `#2A2A2E` | Secondary containers, inset groups, table headers |
| `Theme.Colors.surfaceCard` | `#EAEAEC` | `#323237` | Drop zones, active interaction tiles |
| `Theme.Colors.hairlineSoft` | `rgba(0,0,0, 0.05)` | `rgba(255,255,255, 0.06)` | Group dividers, subtle separators |
| `Theme.Colors.hairline` | `rgba(0,0,0, 0.10)` | `rgba(255,255,255, 0.12)` | Card borders, table grid lines |
| `Theme.Colors.hairlineStrong` | `rgba(0,0,0, 0.18)` | `rgba(255,255,255, 0.22)` | Active borders, control outlines |

### 2.3 Semantic Ink & Status Accents

| Token Name | Light Mode Value | Dark Mode Value | Usage |
| :--- | :--- | :--- | :--- |
| `Theme.Colors.ink` | `#1D1D1F` | `#F5F5F7` | Primary headers, titles, high-emphasis text |
| `Theme.Colors.body` | `#3A3A3C` | `#D4D4D8` | Body paragraphs, form labels, row titles |
| `Theme.Colors.mute` | `#6E6E73` | `#98989F` | Secondary metadata, timestamps, helpers |
| `Theme.Colors.ash` | `#9A9AA0` | `#68686E` | Disabled labels, placeholder text |
| `Theme.Colors.primary` | `#16746F` | `#21AF9F` | Interactive actions, active toggles, brand pills |
| `Theme.Colors.primaryPressed`| `#0F5551` | `#1B958A` | Pressed state for primary actions |
| `Theme.Colors.onPrimary` | `#FFFFFF` | `#0A1A1E` | Contrast text on primary teal buttons |
| `Theme.Colors.accentGreen` | `#1A9D5A` | `#30D158` | Verified healthy status, success completion |
| `Theme.Colors.accentYellow` | `#D4A017` | `#FFC53D` | Expiry warning, ad-hoc notice, action needed |
| `Theme.Colors.accentRed` | `#E5484D` | `#FF6369` | Unsigned error, build failed, missing file |

---

## 3. Typography Scale

Built on **SF Pro** (macOS System Font) with precise optical weights and tracking:

| Style Name | Point Size | Weight | Tracking | Line Height | Usage |
| :--- | :--- | :--- | :--- | :--- | :--- |
| `displayLG` | 30 pt | Semibold (.semibold) | `-0.2 pt` | 36 pt | App wordmark, Welcome hero title |
| `headingMD` | 18 pt | Semibold (.semibold) | `+0.2 pt` | 24 pt | Window main header, section title |
| `headingSM` | 16 pt | Medium (.medium) | `+0.1 pt` | 22 pt | Card titles, modal headers |
| `bodyStrong` | 14 pt | Medium (.medium) | `0.0 pt` | 20 pt | Table row headers, active checklist item |
| `body` | 14 pt | Regular (.regular) | `0.0 pt` | 20 pt | Standard descriptive text, settings labels |
| `caption` | 12 pt | Regular (.regular) | `+0.3 pt` | 16 pt | Helper notes, timestamps, breadcrumbs |
| `button` | 13 pt | Medium (.medium) | `+0.1 pt` | 16 pt | Button labels, segment controls |
| `mono` | 12 pt | Regular (.monospaced) | `0.0 pt` | 16 pt | Extension IDs, CLI versions, hashes, paths |

---

## 4. Spacing, Radii & Depth

### 4.1 Spacing Scale
- `xxs`: 2 pt — Fine icon-to-badge gaps, badge borders
- `xs`: 4 pt — Compact element spacing, chip gaps
- `sm`: 8 pt — Standard horizontal item spacing, icon-to-label gaps
- `md`: 12 pt — Form row padding, card internal spacing
- `lg`: 16 pt — Section item gaps, button padding
- `xl`: 24 pt — Screen outer margins, card main padding
- `xxl`: 32 pt — Major block separation
- `section`: 48 pt — Modal vertical spacing anchor

### 4.2 Radii Scale
- `Radius.xs`: 4 pt — Status pills, micro badges
- `Radius.sm`: 6 pt — Text field inputs, small buttons
- `Radius.md`: 8 pt — Standard buttons, list row hover backgrounds
- `Radius.lg`: 10 pt — Nested cards, popovers, banners
- `Radius.xl`: 16 pt — Main drop zone card, modal sheets, window containers
- `Radius.full`: 9999 pt — Capsule chips, pill buttons, toggle tracks

### 4.3 Materials & Depth (Liquid Glass)
Vibeduck uses native macOS Liquid Glass: `.glassEffect` is the macOS 26 (Tahoe) SwiftUI API; on macOS 13–15 use `.ultraThinMaterial` / `.regularMaterial`.
- **Glass Card:** Translucent material backdrop + `1pt` continuous border stroke (`Theme.Colors.hairline`) + subtle top highlight stroke (`linear-gradient(white 30%, transparent 70%)` at 1pt) providing optical lens refraction. On macOS 13–15, implemented via `.background(.ultraThinMaterial)` with a continuous stroke overlay; on macOS 26+ Tahoe, uses native `.glassEffect(.regular)`.
- **Glass Button:** Interactive glass surface that darkens 4% on hover and compresses by scale `0.97` with spring response on click.

### 4.4 SwiftUI API Compatibility Matrix & macOS 13 Fallbacks
Every advanced SwiftUI / AppKit API utilized in Vibeduck 1.7.0 explicitly declares its minimum macOS version and its deterministic macOS 13 (Ventura) fallback implementation:

| SwiftUI / AppKit API | Minimum macOS | Target Visual / Interaction | macOS 13 Fallback Implementation |
| :--- | :--- | :--- | :--- |
| `.glassEffect(...)` | **macOS 26 (Tahoe)** | Native specular refractive glass layer | `.background(.ultraThinMaterial)` or `.regularMaterial` with hairline border stroke |
| `.symbolEffect(.variableColor / .pulse / .bounce)` | **macOS 14 (Sonoma)** | Dynamic animated SF Symbol state changes | Static SF Symbol with declarative `withAnimation` opacity/color cross-dissolve |
| `PhaseAnimator` / `KeyframeAnimator` | **macOS 14 (Sonoma)** | Multi-phase drop squash and hat-tip motion | SwiftUI `withAnimation(.spring(...))` state triggers driven by phase enumeration |
| `.contentTransition(.numericText())` | **macOS 14 (Sonoma)** | Rolling odometer digit transition for counters | Standard text replacement with subtle 150ms `.animation(.easeInOut, value:)` fade |
| `NavigationSplitView` | **macOS 13 (Ventura)** | Two-pane collapsible settings sidebar | Native macOS 13 standard API (100% compatible) |
| `.scrollContentBackground(.hidden)` | **macOS 13 (Ventura)** | Transparent canvas integration in lists | Native macOS 13 standard API (100% compatible) |

---

## 5. Comprehensive Motion System

### 5.1 Motion Principles
1. **Purposeful & Informative:** Every animation communicates state change, spatial hierarchy, or completion. No gratuitous motion that slows down power users.
2. **Weighty & Physical:** Uses damped springs (`response` 0.22–0.35s, `dampingFraction` 0.75–0.85) mimicking Apple macOS hardware physics.
3. **Calm at Idle:** Zero perpetual CPU/GPU redraw loops at idle. Continuous ambient animations (e.g. idle duck blink) rely on lightweight declarative timers and stop completely when the window is miniaturized or obscured.
4. **Accessible First (Reduce Motion):** If `accessibilityReduceMotion` is enabled in System Settings, all spatial translations (shakes, bounces, slide-ins, squash-and-stretch) are replaced with instant state changes or subtle 150ms opacity cross-fades.

### 5.2 Motion Tokens

| Token | Type | Parameter 1 | Parameter 2 | Fallback (Reduce Motion) |
| :--- | :--- | :--- | :--- | :--- |
| `Motion.Spring.snappy` | Spring | `response: 0.22s` | `dampingFraction: 0.75` | Immediate / No spring |
| `Motion.Spring.gentle` | Spring | `response: 0.35s` | `dampingFraction: 0.85` | Immediate / No spring |
| `Motion.Spring.bouncy` | Spring | `response: 0.30s` | `dampingFraction: 0.60` | Immediate / No spring |
| `Motion.Spring.micro` | Spring | `response: 0.18s` | `dampingFraction: 0.80` | Immediate / No spring |
| `Motion.Duration.fast` | Linear/Ease | `150ms` | `cubic-bezier(0.2, 0, 0, 1)` | 100ms fade |
| `Motion.Duration.standard`| EaseOut | `250ms` | `cubic-bezier(0.25, 0.1, 0.25, 1)` | Instant |
| `Motion.Duration.deliberate`| EaseInOut | `350ms` | `cubic-bezier(0.4, 0, 0.2, 1)` | Instant |
| `Motion.Duration.stamp` | Overshoot | `220ms` | `cubic-bezier(0.175, 0.885, 0.32, 1.275)` | 150ms fade |

### 5.3 Complete Animation Catalogue

| Animation | Trigger | Duration / Curve | Visual Description | Reduce Motion Fallback |
| :--- | :--- | :--- | :--- | :--- |
| **Drop Zone Idle** | Window idle | 2.4s ease-in-out loop | Central glyph floats vertically by `±2.5pt` smoothly | Static at `0pt` |
| **Drag Hover Enter** | File dragged into drop zone | `Motion.Spring.bouncy` (0.3s) | Card scales to `1.02`, border highlights to Teal, aqua glow expands by 8pt blur, glyph tilts `-10°` and lifts `-7pt` | Highlight border & aqua fill only, no scale or tilt |
| **File Dropped** | Mouse release over zone | 300ms linear squash | Glyph squashes vertically (`scaleY: 0.88`, `scaleX: 1.08`) then springs back | Instant icon change |
| **Phase Stepper Advance** | Progress step complete | `Motion.Spring.snappy` (0.22s) | Active step dot expands with teal ring pulse, previous step transitions to filled checkmark with `replace` SF effect | Instant symbol change |
| **Delivered Success (Standard)**| Conversion finished | 400ms ease-out | Green checkmark circle scales from `0.8` to `1.0` with soft green halo burst | Instant appearance |
| **Delivered Success (Agent)** | Conversion finished | 350ms stamp + fedora tip | Crate reaches Safari Zone, `CLASSIFIED` / `TUYỆT MẬT` rubber stamp slams down at `-12°` with overshoot, Agent D fedora tips 8px | Instant stamp fade-in at fixed angle |
| **Conversion Failure** | Conversion error | 450ms linear shake | Card executes 3 rapid horizontal shake cycles (`±6pt`), red tint fades in | Red tint fades in; no shake |
| **List Row Insert/Delete** | Extension added/removed | `Motion.Spring.gentle` (0.35s) | Row slides vertically with height animation while fading (`opacity 0 -> 1`) | Opacity fade only |
| **Status Pill Flip** | Health state change | 200ms ease-in-out | Pill cross-fades color & text, subtle `0.96 -> 1.0` scale | Opacity transition only |
| **Notice Banner Entrance** | Issue detected | 350ms spring | Banner slides down from `-12pt` with soft bounce; warning triangle pulses 3 times | Static placement; single color pulse |
| **Modal Sheet Open** | Sheet presented | `Motion.Spring.gentle` (0.35s) | Backdrop blurs in, sheet scales from `0.95 -> 1.0` and rises `8pt` | Fade in without scale |
| **Button Click Micro** | Mouse down / up | `Motion.Spring.micro` (0.18s) | Scale compresses to `0.97`, background opacity shifts | Opacity shift only |
| **Toggle Flip** | Switch clicked | `Motion.Spring.snappy` (0.22s) | Knob glides across 16pt track; fill switches from clear glass to emerald green | Instant knob jump |
| **Checklist Step Check** | Setup step verified | `Motion.Spring.bouncy` (0.30s) | Circle changes to checked glyph with celebratory pop (`scale 1.15 -> 1.0`) | Instant icon swap |
| **Settings Tab Switch** | Sidebar tab click | 180ms ease-out | Detail pane subtle horizontal cross-dissolve (`offsetX: ±6pt`, `opacity 0 -> 1`) | Instant page switch |
| **Agent Mode Reveal** | Agent mode toggled ON in Settings → General | ≈ 4.5 s (approved): run-in and suit-up, stamp at 2.91 s, then a 1.6 s hold | Window dims behind a teal glow, the duck runs in and suits up, the time-of-day greeting fades in, the "TUYỆT MẬT / CLASSIFIED" stamp lands at -12°, reveal audio plays. Esc or a click skips it | 150 ms cross-fade with the stamp sound and the same 1.6 s hold; VoiceOver announces the greeting |

### 5.4 Animated Icons Catalogue

Vibeduck leverages macOS 14+ SF Symbols effects with pure macOS 13 fallback logic:

1. **Agent D Mascot Mark (App Icon & Header):**
   - *Idle State:* Once every 6 seconds, Agent D's eye cut-out does a 120ms blink, accompanied by a 1.5° fedora brim nudge.
   - *Converting State:* The fedora brim lowers slightly (`+2px`), and a rotating radar/gear glow spins behind the arch cut-out.
   - *Success State:* Fedora lifts up `8px` and tilts `12°` clockwise in a snappy 280ms hat-tip, then settles smoothly back into place.
   - *macOS 13 Fallback:* Static vector icon with CSS/SwiftUI opacity glow.

2. **Route Smuggling Crate (Agent Mode):**
   - *States:* Sits at Chromium City during idle; slides smoothly across the dotted vector route track proportionally to conversion phases (`0% -> 20% -> 40% -> 70% -> 90% -> 100%`); bounces gently upon landing in Safari Zone.
   - *macOS 13 Fallback:* Discrete progress percentage position.

3. **Status & SF Symbols Effects (macOS 14+):**
   - *Gearshape / Engine (`gearshape.2`):* `.symbolEffect(.variableColor.iterative)` (macOS 14+; macOS 13: continuous rotation via timer).
   - *Warning Triangle (`exclamationmark.triangle.fill`):* `.symbolEffect(.pulse)` 3 iterations on banner appear (macOS 14+; macOS 13: 3-cycle opacity pulse).
   - *Checkmark (`checkmark.circle.fill`):* `.symbolEffect(.bounce)` upon completion (macOS 14+; macOS 13: spring scale 1.15 -> 1.0).
   - *Arrow to Safari (`arrow.right.circle`):* Subtle horizontal pulse during hover (macOS 14+; macOS 13: static hover highlight).

### 5.5 Original UI Sound System Specification

Vibeduck introduces an original, short, lightweight sound set designed to provide tactile satisfaction without annoyance.

#### Sound Set (five cues)

The app bundles five cues in `Resources/Sounds` (`SoundCue` in `Sources/Features/Sound/SoundCue.swift`). The original three-sound set grew by two, `error` and `suit-down`.

| Sound Event | File | Character & Tone | Duration | Trigger Moment |
| :--- | :--- | :--- | :--- | :--- |
| **Reveal Fanfare** | `reveal.caf` | Heroic, playful synthetic brass fanfare + shimmering air swoosh | 1.2 s | Agent mode switched **ON** in Settings → General. It starts 0.55 s before the hat lands, so its own thunk falls on the landing |
| **Stamp Thunk** | `stamp.caf` | Heavy vintage rubber-stamp thud with subtle wooden desk resonance and crisp paper slap | 0.25 s | The `TUYỆT MẬT / CLASSIFIED` stamp lands at the end of the suit-up (2.91 s), or after the Reduce Motion cross-fade |
| **Suit-Down** | `suit-down.caf` | Hat lift and run-off cue | 0.6 s | Agent mode switched **OFF**, as the duck lifts the hat |
| **Arrival Chime** | `chime.caf` | Gentle, warm dual-tone bell chime with soft decay | see asset | Delivered card appears in Standard mode |
| **Error** | `error.caf` | Short error cue | 0.3 s | A refused drop or a failed conversion card appears |

The gain and peak levels in the original spec described the replaced assets and are no longer used as a contract. Tune the files, not the table.

#### Sound Playback Rules & macOS System Honor
1. **Respect macOS System Preferences:** Sounds play **ONLY** when macOS System Settings → Sound → **"Play user interface sound effects"** is enabled. That setting is the `com.apple.sound.uiaudio.enabled` key in the `com.apple.systemsound` domain. A missing key counts as enabled, which is the macOS default.
2. **Implementation:** `SoundPlayer` in `Sources/Features/Sound/SoundCue.swift` applies the gate and loads each cue lazily, off the main thread, then caches it. A cue that is gated off never loads its buffer.
3. **Instant Zero-Latency Mute:** If system sound effects are disabled or the app is running in low-power/focus modes, all sound calls return immediately without loading audio buffers into memory.

---

### 5.6 Logo Transformation (Suit-Up / Suit-Down)
The logo mark adapts dynamically to the active user mode:
- **Standard Mode:** Plain duck with no hat (derived from assets/icon.svg with circular eye and arch door).
- **Agent Mode:** Agent D duck wearing the signature fedora.
- **Transformation Animation:** Plain duck ↔ hat duck suit-up/suit-down transition (full keyframe spec and assets located in `design/logo-transform/`, demo at `design/logo-transform/demo.html`).
- **Reduce Motion:** Instant cross-fade between plain and hat marks with zero spatial movement.

## 6. Component Specifications

### 6.1 Window Chrome
- **Size:** Min 760 × 600 pt (Main Window: two columns, the actions column and a 300 pt Recent column), Min 680 × 520 pt (Settings).
- **Chrome:** Unified titlebar with hidden title text, standard macOS window control traffic lights at top-left (`padding: 16pt`).
- **Standard Mode:** Clean brushed neutral canvas with subtle glass vibrancy.
- **Agent Mode:** Subtle `24px` grid pattern overlaid at `3%` opacity (`rgba(44, 213, 196, 0.03)`), giving a blueprint / operational mission-map vibe without visual noise.

### 6.2 Sidebar (Settings)
- **Width:** Fixed 190 pt, native `.listStyle(.sidebar)`.
- **Items:** General (`gearshape`), Extensions (`puzzlepiece.extension`), Advanced (`wrench.and.screwdriver`), About (`info.circle`).
- **Standard Mode:** System native row highlight with rounded rect selection (`Radius.md`).
- **Agent Mode:** Selection indicator features a brand teal accent line on the leading edge + secret badge icon.

### 6.3 Consolidated Section Card
- **Structure:** Rounded container (`Radius.lg`), hairline border (`hairline`), background `surface` or `liquidGlass`.
- **Header:** Row with 16pt SF Symbol, section title in `headingSM`, and optional accessory or badge.
- **Content:** Vertically stacked control rows separated by `hairlineSoft` dividers.
- **Row:** Standard height `44pt` with title in `body`, secondary explanation in `caption` (`mute`), and trailing control (toggle, popup picker, or tertiary button).

### 6.4 Status Pill
- **Height:** 20 pt, padding horizontal 8 pt, `Radius.full`.
- **Healthy / Đạt chuẩn:** Green background `rgba(48,209,88,0.15)`, text `accentGreen`, checkmark icon.
- **Needs Re-sign / Cần ký lại:** Amber background `rgba(255,197,61,0.15)`, text `accentYellow`, wrench icon.
- **Expired / Hết hạn:** Red background `rgba(255,99,105,0.15)`, text `accentRed`, clock.badge.exclamationmark icon.
- **Ad-hoc / Ký tạm thời:** Blue/Mute background `rgba(152,152,159,0.18)`, text `mute`, shield icon.

### 6.5 Buttons
- **Primary Pill:** Height 36 pt, `Radius.md`. Dark teal in light mode, bright teal in dark mode. White/dark contrast label in `button` weight.
- **Secondary / Tertiary Glass:** Height 36 pt, interactive liquid glass with `hairlineStrong` border, ink label.
- **Ghost Action:** Height 32 pt, borderless, text color `body`, darkens on press.

---

## 7. Agent Mode Deltas (Exact Component Differences)

The following table documents every single visual, copy, and decorative change between Standard Mode and Agent Mode. The underlying layouts are 100% shared.

| Component / Element | Standard Mode | Agent Mode |
| :--- | :--- | :--- |
| **App Subtitle** | "Convert Chrome extensions to Safari Web Extensions with Viaduct-CLI." | "From Chromium City to the Safari Zone, no questions asked." |
| **Drop Zone Glyph** | Elegant puzzle piece with Safari compass arrow (`puzzlepiece.extension`) | Shipping crate stamped with covert seal (`shippingbox.fill`) |
| **Drop Prompt (Idle)** | "Drop an extension (.zip, .crx, folder) or click to browse" | "Drop the goods here" / "Pick a crate" |
| **Drop Prompt (Hover)** | "Release to convert" | "Let go. I've got it." |
| **Route Track** | *Not placed* (no reserved space) | Visible dashed route chip: `Chromium City` ➔ `Safari Zone` with animated moving crate |
| **Primary Action Button**| "Convert to Safari" | "Smuggle into Safari" |
| **Conversion Header** | "Converting extension…" (Phase stepper) | "Moving crate across the border…" |
| **Success State** | Green checkmark + "Ready to enable in Safari" | "Delivered. Safari has it." + `CLASSIFIED` / `TUYỆT MẬT` rubber stamp |
| **Failure State** | "Conversion failed. View error log." | "That run didn't make it. Agent D couldn't get past customs." |
| **Browser Import Sheet** | "Import from Chromium Browsers" | "Raid Chromium City" |
| **Converted List Header**| "Converted Extensions" | "Delivered Goods / Recent Deliveries" |
| **Menu Bar Title** | "Vibeduck" (Standard duck icon) | "Agent D" (Duck with fedora badge icon) |
| **Mission Briefing** | *Hidden / Replaced by "Welcome Tour"* | "Mission Briefing" with Agent D operative dossiers |
| **Grid Texture** | Pure system canvas background | 3% opacity tactical coordinate grid overlay |
| **Settings Toggle** | Always visible in Settings → General; toggling ON triggers the reveal moment & fanfare | Always visible in Settings → General; toggling OFF instantly reverts with quick cross-fade |
| **Settings About Area** | Clean version information, Viaduct-CLI credits, and changelog reader | Clean version information, Viaduct-CLI credits, and changelog reader (no secret code hints) |
