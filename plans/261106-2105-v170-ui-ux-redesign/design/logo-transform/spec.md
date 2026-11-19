# Vibeduck Logo Transformation Specification — Agent Mode (Suit Up / Suit Down)

**Document:** `design/logo-transform/spec.md`  
**Product:** Vibeduck (Native macOS Extension Converter & Manager)  
**Version:** 1.7.0  
**Target OS:** macOS 13.0+ (Ventura, Sonoma, Sequoia, Tahoe)  
**Author:** Design Sub-agent (Vibeduck UI/UX Team)  
**Status:** Approved Specification  

---

## 1. Overview & Creative Intent

Vibeduck operates across two distinct personalities within a single immutable layout foundation:
1. **Standard Mode (Default):** Calm, understated, professional Apple-grade utility. The mascot mark is the **Plain Duck** — sleek, geometric, friendly, unadorned.
2. **Agent Mode (Covert Operative):** Secret operative Agent D smuggling extensions from Chromium City to the Safari Zone. The mascot mark is the **Fedora Duck (Agent D)** — sporting the signature low-brim spy fedora.

When toggling between Standard and Agent modes in **Settings → General**, the logo executes a cinematic mascot transformation:
- **Suit Up (Standard → Agent, ~1.4 s):** A classic cartoon moment where an unassuming pet transforms into a sharp, capable secret operative. The duck performs a quick look-around check and blink; the fedora plummets from above with a slight rotational spin; it strikes the head with a satisfying tactile squash-and-stretch; the brim tips down over the brow; the eye narrows into a sly, confident agent squint; a teal specular shine sweeps across the body and hat; and an energy ring shockwave pulses outward — immediately handing off to the UI's `CLASSIFIED / TUYỆT MẬT` rubber stamp slam.
- **Suit Down (Agent → Standard, ~0.8 s):** The mission concludes. The duck lifts the fedora off its brow, delivers a quick snappy tip salute, launches the hat up and out of frame, relaxes its eye back to an open, innocent circle, and settles back into its plain desktop utility stance.

> [!IMPORTANT]
> **Original Art Integrity:** All geometry is 100% original to the Vibeduck brand (derived strictly from `assets/icon.svg`). No copyrighted cartoon characters, names, or borrowed character traits are referenced or simulated.

---

## 2. Layer Architecture (`icon-layered.svg`)

The master transformable graphic (`icon-layered.svg`) is engineered on a 768×768 coordinate space with named groups representing each independently animated physical component:

```
icon-layered.svg (viewBox: 0 0 768 768)
├── <defs>
│   ├── linearGradient #vibeduckTeal (#2CD5C4 → #16A094 → #0C625B)
│   ├── linearGradient #shineGrad (Specular sweep)
│   ├── filter #brimShadow (Drop shadow under fedora brim)
│   └── mask #shineMask (Confines shine to mascot contours)
├── <g id="ring">           (Shockwave pulse outline ring; center: 500, 225)
├── <g id="body">           (Duck body, chest, tail, bill, rounded crown & arch door)
├── <g id="eye">            (Standard mode open round circular eye cutout)
├── <g id="eye-sly">        (Agent mode narrowed, hooded sly agent squint)
├── <g id="hat">            (Fedora container; transform-origin: 500px, 225px)
│   ├── <path id="hat-crown"> (Creased crown dome)
│   ├── <path id="hat-band">  (Dark charcoal fedora ribbon band)
│   └── <path id="hat-brim">  (Wide brim with contact shadow; origin: 500px, 224px)
└── <g id="shine">          (Diagonal specular highlight ribbon, masked to shapes)
```

### 2.1 Layer Roles & Initial States

| Group ID | Element | Role in Standard Mode (Plain) | Role in Agent Mode (Fedora) | Transform Origin |
| :--- | :--- | :--- | :--- | :--- |
| `#body` | Compound Path | Visible (`opacity: 1`, `scale: 1.0`). Rounded skull crown. | Visible (`opacity: 1`). Underneath hat. | `395px, 681px` (Base center) |
| `#eye` | Circle (`r: 28.6`) | Visible (`opacity: 1`). Naive, open expression. | Hidden (`opacity: 0`). Replaced by sly eye. | `500.2px, 294px` (Eye center) |
| `#eye-sly` | Hooded Path | Hidden (`opacity: 0`). | Visible (`opacity: 1`). Sly operative squint. | `500.2px, 294px` (Eye center) |
| `#hat` | Container Group | Hidden (`opacity: 0`, parked off-screen). | Visible (`opacity: 1`, resting on head). | `500px, 225px` (Head apex) |
| `#hat-crown`| Path | Hidden as child of `#hat`. | Visible. Top creased felt crown. | `500px, 150px` |
| `#hat-band` | Path | Hidden as child of `#hat`. | Visible. Deep charcoal ribbon band. | `500px, 195px` |
| `#hat-brim` | Path + Shadow | Hidden as child of `#hat`. | Visible. Tipped `+5.5°` over the brow. | `500px, 224px` (Brim center) |
| `#shine` | Masked Rect | Hidden (`opacity: 0`). | Inactive after sweep completes (`opacity: 0`).| `384px, 384px` |
| `#ring` | Dashed Circle | Hidden (`opacity: 0`, `scale: 0.35`). | Inactive after pulse completes (`opacity: 0`). | `500px, 225px` |

---

## 3. Motion System & Design Tokens

Motion parameters adhere directly to the Vibeduck Design System (`design/design-system.md`):

| Token Name | Curve / Type | Values | Design System Purpose |
| :--- | :--- | :--- | :--- |
| `Motion.Spring.snappy` | Damped Spring | `response: 0.22s`, `dampingFraction: 0.75` | Settle rebound, snappy toggle response |
| `Motion.Spring.gentle` | Damped Spring | `response: 0.35s`, `dampingFraction: 0.85` | Inbound fedora descent trajectory |
| `Motion.Spring.bouncy` | Damped Spring | `response: 0.30s`, `dampingFraction: 0.60` | Impact squash-and-stretch reaction |
| `Motion.Spring.micro` | Damped Spring | `response: 0.18s`, `dampingFraction: 0.80` | Hat brim tip & eye narrow |
| `Motion.Duration.fast` | Cubic Bezier | `150ms`, `cubic-bezier(0.2, 0, 0, 1)` | Look-around blink, Reduce Motion crossfade |
| `Motion.Duration.deliberate`| Cubic Bezier | `350ms`, `cubic-bezier(0.4, 0, 0.2, 1)` | Specular shine sweep & ring expansion |
| `Motion.Duration.stamp` | Overshoot | `220ms`, `cubic-bezier(0.175, 0.885, 0.32, 1.275)` | CLASSIFIED rubber stamp strike |

---

## 4. Keyframe Specification: SUIT UP (1400 ms)

**Trigger:** User turns toggle **ON** in Settings → General.  
**Total Duration:** 1400 ms (hands off to UI stamp at 1400 ms).

```
Timeline (ms)
0ms      120ms    250ms            650ms      780ms        920ms     1050ms     1400ms
├────────┼────────┼────────────────┼──────────┼────────────┼─────────┼──────────┤
Anticip.  Blink    Inbound Drop     [THUNK!]   Rebound      Brim Tip  Shine/Ring [STAMP!]
Turn               Fedora descends  Impact     Spring back  Sly Eye   Pulse      Handoff
```

### Detailed Layer Keyframes Table

| Time (ms) | Target Layer | Transform / Attribute | Opacity | Easing / Spring Token | Description |
| :--- | :--- | :--- | :--- | :--- | :--- |
| **0 – 120** | `#body` | `rotate(-2.0°)` | `1.0` | `cubic-bezier(0.2, 0, 0, 1)` | Anticipation: duck tilts back slightly, checks surroundings |
| **120 – 180**| `#eye` | `scale(1.0, 0.10)` | `1.0` | `linear` | Eye blink down (120ms standard cartoon blink cycle) |
| **180 – 240**| `#eye` | `scale(1.0, 1.0)` | `1.0` | `linear` | Eye reopens |
| **250 – 650**| `#hat` | `translate(0, -320px) rotate(-16°) scale(0.90)` → `translate(0, 0) rotate(0°) scale(1.0)` | `0.0 → 1.0` (fade in 250–370ms) | `cubic-bezier(0.55, 0.05, 0.67, 0.19)` (Gravity drop) | Fedora drops in rapidly from top of frame with counter-clockwise spin |
| **250 – 650**| `#body` | `rotate(-2.0°) → rotate(0°)` | `1.0` | `Motion.Spring.gentle` | Duck stands upright preparing for the hat drop |
| **650** | **AUDIO** | **Trigger: `playThunk()`** | — | — | **SYNC POINT 1: Hat lands with tactile thud** |
| **650 – 730**| `#body` | `scale(1.06, 0.92)` | `1.0` | `Motion.Spring.bouncy` | Squash under hat impact weight (anchor at baseline) |
| **650 – 730**| `#hat` | `scale(1.08, 0.88)` | `1.0` | `Motion.Spring.bouncy` | Hat felt squashes over skull dome |
| **730 – 860**| `#body` | `scale(1.0, 1.0)` | `1.0` | `Motion.Spring.snappy` | Rebound spring back to full height |
| **730 – 860**| `#hat` | `scale(1.0, 1.0)` | `1.0` | `Motion.Spring.snappy` | Hat rebounds and settles firmly on head |
| **920 – 1060**| `#hat-brim`| `rotate(0°) → rotate(+5.5°)` | `1.0` | `Motion.Spring.micro` | Fedora brim tips down over the brow (the agent signature angle) |
| **920 – 1040**| `#eye` | `opacity: 1.0 → 0.0` | `1.0 → 0.0` | `linear` | Round open eye dissolves out |
| **920 – 1040**| `#eye-sly`| `opacity: 0.0 → 1.0` | `0.0 → 1.0` | `linear` | Narrowed sly agent squint dissolves in |
| **1050 – 1350**| `#shine` | `translate(-400px, 0) → translate(650px, 0)` | `0.0 → 1.0 → 0.0` | `cubic-bezier(0.25, 0.1, 0.25, 1)` | Diagonal teal/white specular shine sweeps across mascot mask |
| **1100 – 1400**| `#ring` | `scale(0.40) → scale(1.35)` | `0.80 → 0.0` | `cubic-bezier(0.1, 0.7, 0.1, 1)` | Outline shockwave ring expands outward and dissipates |
| **1400** | **AUDIO** | **Trigger: `playStamp()`** | — | — | **SYNC POINT 2: Suit up complete; stamp slam** |
| **1400+** | **UI HANDOFF**| `CLASSIFIED` Stamp | `0.0 → 0.95` | `Motion.Duration.stamp` | Rubber stamp slams down at `-12°` with overshoot; Dock & Menu bar icon swap |

---

## 5. Keyframe Specification: SUIT DOWN (800 ms)

**Trigger:** User turns toggle **OFF** in Settings → General.  
**Total Duration:** 800 ms.

```
Timeline (ms)
0ms       150ms       350ms       500ms           800ms
├─────────┼───────────┼───────────┼───────────────┤
Eye Relax  Duck Lifts  Hat Tip     Hat Launches    Plain Duck
Brim Level Fedora      Salute      Up & Out        Restored
```

### Detailed Layer Keyframes Table

| Time (ms) | Target Layer | Transform / Attribute | Opacity | Easing / Spring Token | Description |
| :--- | :--- | :--- | :--- | :--- | :--- |
| **0 – 150** | `#eye-sly` | `opacity: 1.0 → 0.0` | `1.0 → 0.0` | `linear` | Sly operative squint fades out |
| **0 – 150** | `#eye` | `opacity: 0.0 → 1.0` | `0.0 → 1.0` | `linear` | Innocent round circular eye returns |
| **0 – 150** | `#hat-brim` | `rotate(+5.5°) → rotate(0°)` | `1.0` | `ease-out` | Brim levels back to neutral horizontal |
| **150 – 350** | `#hat` | `translate(0, -42px) rotate(0°)` | `1.0` | `Motion.Spring.snappy` | Duck lifts fedora cleanly off head |
| **150 – 350** | `#body` | `scale(0.98, 1.02)` | `1.0` | `Motion.Spring.snappy` | Body straightens upward slightly as hat is lifted |
| **350 – 500** | `#hat` | `translate(15px, -70px) rotate(16°)` | `1.0` | `Motion.Spring.bouncy` | Quick, snappy fedora tip salute to the user |
| **350 – 500** | `#body` | `scale(1.0, 1.0)` | `1.0` | `ease-out` | Body settles back to neutral geometry |
| **500 – 800** | `#hat` | `translate(50px, -450px) rotate(35°) scale(0.65)` | `1.0 → 0.0` (fade 500–720ms) | `cubic-bezier(0.4, 0, 1, 1)` | Fedora accelerates upward, spinning away into the sky |
| **800** | **SYSTEM** | App Icon & Menu Bar Swap | — | — | Dock icon and menu-bar template swap back to `icon-plain` |

---

## 6. Sound Synchronization & Audio Synthesis

### 6.1 Audio Event Mapping

| Event Name | Timing in Sequence | Asset Name / Web Audio Type | Frequency / Gain | Tactile Character |
| :--- | :--- | :--- | :--- | :--- |
| **Hat Landing Thunk** | **650 ms** (Suit Up) | `stamp_thunk.aiff` / Web Audio synth | Drop `140Hz → 42Hz`, Gain `0.70`, decay `160ms` | Heavy felt/leather impact with wooden desk resonance |
| **Stamp Slam Handoff**| **1400 ms** (Suit Up)| `agent_mode_reveal.aiff` stamp cue | Pitch `180Hz → 38Hz`, Gain `0.85`, decay `220ms` | Crisp vintage rubber stamp slap with ink paper contact |

### 6.2 Web Audio Synthesis Implementation (`demo.html`)
The interactive demo synthesizes these tactile sounds natively using the Web Audio API without requiring external audio assets:

```javascript
// Hat landing tactile "thunk" (650ms)
function playThunk(ctx) {
  const now = ctx.currentTime;
  const osc = ctx.createOscillator();
  const gain = ctx.createGain();
  osc.type = "sine";
  osc.frequency.setValueAtTime(140, now);
  osc.frequency.exponentialRampToValueAtTime(42, now + 0.12);
  gain.gain.setValueAtTime(0.7, now);
  gain.gain.exponentialRampToValueAtTime(0.001, now + 0.16);
  osc.connect(gain);
  gain.connect(ctx.destination);
  osc.start(now);
  osc.stop(now + 0.16);
}

// Rubber stamp strike (1400ms)
function playStamp(ctx) {
  const now = ctx.currentTime;
  const osc = ctx.createOscillator();
  const gain = ctx.createGain();
  osc.type = "triangle";
  osc.frequency.setValueAtTime(180, now);
  osc.frequency.exponentialRampToValueAtTime(38, now + 0.18);
  gain.gain.setValueAtTime(0.85, now);
  gain.gain.exponentialRampToValueAtTime(0.001, now + 0.22);
  osc.connect(gain);
  gain.connect(ctx.destination);
  osc.start(now);
  osc.stop(now + 0.22);
}
```

### 6.3 macOS System Sound Honor Rule
In native Swift code, sounds play **ONLY** when macOS System Settings → Sound → **"Play user interface sound effects"** (`com.apple.sound.beep.feedback`) is enabled:

```swift
import AppKit

enum AudioPreference {
    static var isSystemSoundEnabled: Bool {
        UserDefaults.standard.persistentDomain(forName: UserDefaults.globalDomain)?["com.apple.sound.beep.feedback"] as? Bool ?? true
    }
}
```

---

## 7. Reduce Motion Fallback (`accessibilityReduceMotion`)

When the user has enabled **Reduce Motion** in macOS System Settings → Accessibility → Display → Reduce Motion:
1. **Zero Spatial Translation:** The fedora does not drop, spin, squash, or fly away. The mascot body does not tilt or squash.
2. **Deterministic Crossfade (150 ms):**
   - In Suit Up: `#hat` fades in from `0.0 → 1.0` in 150 ms; `#eye` dissolves to `#eye-sly` in 150 ms. At 150 ms, the `CLASSIFIED` stamp fades in without spatial overshoot.
   - In Suit Down: `#hat` fades out in 150 ms; `#eye-sly` dissolves back to `#eye` in 150 ms.
3. **Audio Behavior:** Tactile sounds still fire at the conclusion of the 150 ms crossfade if system sound effects are active.

---

## 8. Native SwiftUI Implementation Architecture (macOS 13+)

### 8.1 Layer Decomposition Strategy

In SwiftUI, the layered logo can be rendered using two equivalent architectures:
- **Vector Shape Layering (Recommended):** Each subpath from `icon-layered.svg` is represented as a SwiftUI `Shape` struct (`DuckBodyShape`, `HatCrownShape`, `HatBandShape`, `HatBrimShape`). This preserves infinite vector crispness on all Retina displays and enables fine-grained spring physics.
- **Pre-rendered Multi-layer Assets:** Alternatively, bundle each layer as a transparent PDF/PNG asset (`logo-body.pdf`, `logo-hat-crown.pdf`, `logo-hat-band.pdf`, `logo-hat-brim.pdf`, `logo-eye-round.pdf`, `logo-eye-sly.pdf`) layered in a SwiftUI `ZStack`.

### 8.2 Animation Drivers: macOS 14+ vs macOS 13 Fallback

#### macOS 14+ (Sonoma / Sequoia / Tahoe): `PhaseAnimator` & `KeyframeAnimator`
On macOS 14+, use SwiftUI's native keyframe animations:

```swift
import SwiftUI

enum SuitPhase: CaseIterable {
    case plain
    case blink
    case drop
    case squash
    case rebound
    case slyBrim
    case suited
}

struct VibeduckTransformingLogo: View {
    @Binding var isAgentMode: Bool
    @Environment(\.accessibilityReduceMotion) var reduceMotion

    var body: some View {
        if reduceMotion {
            // macOS Accessibility Reduce Motion Fallback
            ZStack {
                PlainDuckView()
                    .opacity(isAgentMode ? 0 : 1)
                AgentDDuckView()
                    .opacity(isAgentMode ? 1 : 0)
            }
            .animation(.easeInOut(duration: 0.15), value: isAgentMode)
        } else {
            // Full Keyframe Animation Pipeline
            KeyframeAnimator(
                initialValue: AnimationState(),
                trigger: isAgentMode
            ) { state in
                ZStack {
                    RingPulseView(scale: state.ringScale, opacity: state.ringOpacity)
                    DuckBodyView(squash: state.bodySquash, tilt: state.bodyTilt)
                    EyeView(isSly: state.isEyeSly, blinkScale: state.blinkScale)
                    FedoraView(offsetY: state.hatOffsetY, rotation: state.hatRotation, squash: state.hatSquash, brimAngle: state.brimAngle)
                        .opacity(state.hatOpacity)
                    ShineSweepView(offsetX: state.shineOffset, opacity: state.shineOpacity)
                }
            } keyframes: { _ in
                // Declare keyframe tracks matching the 1400ms / 800ms spec
            }
        }
    }
}
```

#### macOS 13 (Ventura) Fallback: Sequential `withAnimation` Chains
On macOS 13, orchestrate keyframes deterministically using scheduled animation steps:

```swift
@MainActor
class MascotMotionController: ObservableObject {
    @Published var hatOffsetY: CGFloat = -320
    @Published var hatRotation: Double = -16
    @Published var hatOpacity: Double = 0
    @Published var bodySquash: CGFloat = 1.0
    @Published var brimAngle: Double = 0
    @Published var isSlyEye: Bool = false
    @Published var ringScale: CGFloat = 0.4
    @Published var ringOpacity: Double = 0

    func suitUp() async {
        // 0ms: Blink & Look-around
        withAnimation(.easeOut(duration: 0.12)) { hatOpacity = 0 }
        try? await Task.sleep(nanoseconds: 250_000_000)

        // 250ms: Drop
        withAnimation(.interpolatingSpring(stiffness: 180, damping: 14)) {
            hatOffsetY = 0
            hatRotation = 0
            hatOpacity = 1.0
        }
        try? await Task.sleep(nanoseconds: 400_000_000)

        // 650ms: Impact Squash & Sound
        AppAudio.playThunk()
        withAnimation(.interpolatingSpring(stiffness: 300, damping: 12)) {
            bodySquash = 0.92
        }
        try? await Task.sleep(nanoseconds: 80_000_000)

        // 730ms: Rebound Settle
        withAnimation(.interpolatingSpring(stiffness: 220, damping: 16)) {
            bodySquash = 1.0
        }
        try? await Task.sleep(nanoseconds: 190_000_000)

        // 920ms: Brim Tip & Sly Eye
        withAnimation(.easeOut(duration: 0.16)) {
            brimAngle = 5.5
            isSlyEye = true
        }

        // 1050ms: Ring Pulse
        withAnimation(.easeOut(duration: 0.35)) {
            ringScale = 1.35
            ringOpacity = 0.8
        }
        withAnimation(.easeIn(duration: 0.25).delay(0.1)) {
            ringOpacity = 0.0
        }

        // 1400ms: Stamp Sound & Complete
        try? await Task.sleep(nanoseconds: 480_000_000)
        AppAudio.playStamp()
    }
}
```

### 8.3 System Dock & Menu-Bar Dynamic Swapping

At the conclusion of the animation (1400 ms on Suit Up, 800 ms on Suit Down):
1. **Dock App Icon (`NSApp.applicationIconImage`):**
   ```swift
   func updateDockIcon(isAgentMode: Bool) {
       let iconName = isAgentMode ? "AppIcon-Agent" : "AppIcon-Plain"
       if let image = NSImage(named: iconName) {
           NSApp.applicationIconImage = image
       }
   }
   ```
2. **Status Item Menu-Bar Icon (`NSStatusItem`):**
   ```swift
   func updateMenuBarIcon(isAgentMode: Bool) {
       guard let button = statusItem.button else { return }
       let templateName = isAgentMode ? "icon-hat-silhouette" : "icon-plain-silhouette"
       if let image = NSImage(named: templateName) {
           image.isTemplate = true // Ensures automatic invert on Dark/Light Menu Bar
           button.image = image
       }
   }
   ```

---

## 9. Deliverables Inventory & Asset Manifest

All deliverables are strictly co-located in `design/logo-transform/`:

| File Name | Format | Dimensions | Purpose |
| :--- | :--- | :--- | :--- |
| `icon-plain.svg` | SVG | 768 × 768 | Primary Standard Mode app mark. Re-centered and optically scaled (1.08x) with single evenodd path. Complete skull dome. |
| `icon-plain-silhouette.svg`| SVG | 768 × 768 | Menu-bar template vector for Standard Mode. Solid black (`#000000`). |
| `icon-hat-silhouette.svg` | SVG | 768 × 768 | Menu-bar template vector for Agent Mode. Solid black (`#000000`). |
| `icon-plain-silhouette-18.png`| PNG | 18 × 15 px | 1x tight-crop status bar icon for Standard Mode. Verified 18px legibility. |
| `icon-plain-silhouette-36.png`| PNG | 36 × 30 px | 2x Retina tight-crop status bar icon for Standard Mode. |
| `icon-hat-silhouette-18.png` | PNG | 18 × 18 px | 1x tight-crop status bar icon for Agent Mode. Distinct fedora silhouette. |
| `icon-hat-silhouette-36.png` | PNG | 36 × 36 px | 2x Retina tight-crop status bar icon for Agent Mode. |
| `icon-layered.svg` | SVG | 768 × 768 | Multi-layer animated master asset with `#body`, `#eye`, `#eye-sly`, `#hat-crown`, `#hat-band`, `#hat-brim`, `#shine`, `#ring`. |
| `demo.html` | HTML5 | Responsive | Self-contained interactive verification demo with macOS Settings UI, Web Audio API sounds, Reduce Motion, and Loop mode. |
| `frames.png` | PNG | 2020 × 920 px | 13-stage keyframe sequence filmstrip showing all discrete phases of Suit Up and Suit Down with timing tags. |
| `preview-plain.png` | PNG | 1024 × 1024 px| High-resolution render of the Plain Duck on a macOS dark squircle icon tile. |
| `preview-hat.png` | PNG | 1024 × 1024 px| High-resolution render of the Agent D Fedora Duck on a macOS dark squircle icon tile. |
| `spec.md` | Markdown | — | Complete motion tokens, keyframe timing tables, audio sync, and SwiftUI implementation guide. |
