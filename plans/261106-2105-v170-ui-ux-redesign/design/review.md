# Vibeduck 1.7.0 — Design Review & Rationale
**Design Phase Completion Report**  
**Location:** `/Users/merlindumbledore/Projects/viaduct-opengui/plans/261106-2105-v170-ui-ux-redesign/design/`  
**Artifacts Generated:** `design-system.md`, `ia.md`, `copy.json`, `mockups/*.html`, `mockups/*.png`, `mockups/motion.html`, `mockups/easter-egg-interactive.html`, `review.html`, `review.png`

> **Superseded for 2.0.0.** The single-column mockups in `mockups/` and the 540 × 600 pt single-column main window in this review no longer describe the app. The main window is two columns with a 760 × 600 pt minimum (`ia.md` §1, `design-system.md` §6.1). The secret unlock gesture and the fedora-in-Standard mockups are also replaced by the always-visible toggle and the plain duck in Standard mode (`ia.md` §5). Where this review and the newer documents disagree, the newer documents win.

---

## 1. Executive Summary & Design Rationale

Vibeduck 1.7.0 transforms the extension converter utility into a mature, dual-personality macOS product that honors Apple HIG while preserving the full charm and narrative of Agent D:

1. **Two UIs over One Immutable Layout:**
   - **Standard Mode (Default):** Calibrated for professional developers and enterprise users. It presents a calm, uncluttered native macOS utility surface using Apple system vocabulary ("Convert to Safari", "Converted extensions", "Re-sign", "Check for Updates").
   - **Agent Mode (Toggleable Skin):** The full secret agent experience — smuggling goods out of Chromium City into the Safari Zone, Agent D's wry first-person voice, shipping crates, rubber stamps (`TUYỆT MẬT` / `CLASSIFIED`), and tactical grid overlays.
   - **Zero Cost to Implement:** Every component layout, frame bound, button position, and data flow is shared. Agent mode applies strictly as a cosmetic and copy delta layer (`Theme` tokens, copy keys, and decorative badges).
   - **Always-Visible First-Class Toggle:** Located directly in **Settings → General**, allowing instant switching on/off with zero friction.

2. **Consolidation of Settings (From 12 Cards to 4 Logical Sections):**
   - The previous release presented a 12-card vertical scroll with overlapping AppKit popups and scattered developer flags.
   - Consolidated into a native `NavigationSplitView` with 4 clear tabs:
     - **General:** Language, App Updates (Sparkle), Menu Bar behavior, Rerun Setup, and the Agent Mode toggle.
     - **Extensions:** Single unified table with health pills, per-row context actions, "Fix All" / "Re-sign All" batch actions, and Chrome Web Store Safari button integration.
     - **Advanced (Gadgets):** Engine updates, debug build wiretap, popover query override, page script stash, and Mac-to-Mac archive migration.
     - **About (Cover Story):** App version, Viaduct-CLI engine credit, and What's New changelog reader.

3. **Alive Micro-Interactions, Motion System & Audio:**
   - Designed around macOS physics: spring responses (`0.22s - 0.35s`), squash-and-stretch on drops, animated SF Symbols effects on macOS 14+, and gentle breathing animations at idle.
   - Respects `accessibilityReduceMotion` across all components (zero unwanted spatial translation or jarring shakes).
   - Approved 3-sound audio set (Reveal Fanfare, Stamp Thunk, Soft Arrival Chime) strictly gated by the macOS system preference "Play user interface sound effects".
   - An interactive, live `motion.html` showcase and `easter-egg-interactive.html` prototype provide side-by-side verification with an instant Reduce Motion toggle and Web Audio API synthesized sound previews.

4. **Natural Bilingual Experience (English & Tiếng Việt):**
   - Removed the broken "System" option that caused fallback confusion.
   - First launch inspects the system locale and auto-selects English or Tiếng Việt.
   - Built a custom segmented picker that eliminates the AppKit popup boundary-overlap bug.
   - Standard Vietnamese copy was completely re-authored to match Apple's official macOS Vietnamese localization (natural, concise, non-translated-feeling).
   - Agent Vietnamese copy preserves the beloved humor and charisma of Agent D ("Thả hàng vào đây", "Đột kích Thành phố Chromium", "Phi vụ tiếp theo").

---

## 2. What Changed vs. Vibeduck 1.6.x

| Screen / Area | Previous Implementation (1.6.x) | Redesigned Implementation (1.7.0) |
| :--- | :--- | :--- |
| **Default Persona** | Forced Agent D story across all screens; caused confusion for users wanting a clean utility. | Clean, neutral Apple utility by default; Agent D becomes an easily toggleable skin. |
| **Settings Window** | 12 vertical stacked cards; excessive scrolling; language picker popup overlapped card edges. | 4-tab native macOS sidebar (General, Extensions, Advanced, About); inline segment picker; zero overlap. |
| **Language Selection** | Contained "System", "English", "Tiếng Việt"; popup often garbled its container. | Two clean choices: "English" and "Tiếng Việt"; native segmented control; persistent preference. |
| **Drop Zone** | Static dashed box with a shipping crate icon. | Dynamic interactive Liquid Glass tile with idle breathe, drag-hover lift (-7pt) + teal halo, and physical drop squash. |
| **Conversion Progress** | Generic text progress with occasional jumpy percentages. | 6-phase atomic stepper with animated SF symbol pulses and live status feedback. |
| **Error Handling** | Raw terminal codesign log dumped directly into dialogs. | Human-readable error card with 3-cycle failure shake, clear diagnostic summary, and one-click "Copy Mission Log". |
| **Menu Bar Extra** | Basic text menu without clear categorization. | Classic macOS status utility with active activity header, recent deliveries submenu, quick actions, and settings. |
| **Mascot Animation** | Static vector SVG. | Interactive vector mark with idle eye blink, converting radar beam, and signature fedora hat-tip on success. |

---

## 3. Agent Mode Toggle & The Reveal Moment

### The Toggle
- Located prominently in **Settings → General** as an always-visible toggle row:
  - English: **"Agent Mode"** — *"Enable Agent D storyline, smuggling route, and mission stamps."*
  - Tiếng Việt: **"Chế độ Đặc vụ"** — *"Bật cốt truyện Agent D, bản đồ tuồn hàng và dấu niêm phong nhiệm vụ."*
- There are **no secret unlock codes**, no 5-click logo gestures, and no typed sequences.

### The Reveal Moment (Turning ON)
1. Window background darkens slightly with a soft cyan radial glow.
2. The fedora duck mark executes a snappy 360° flip.
3. A `CLASSIFIED` / `TUYỆT MẬT` rubber stamp slams down at `-12°` with spring overshoot.
4. Agent D greets the user:
   - English: *"Welcome back to HQ, boss. All cargo moves covertly from Chromium City into the Safari Zone."*
   - Tiếng Việt: *"Chào mừng sếp quay lại tổng hành dinh. Từ giờ, mọi chuyến hàng sẽ được vận chuyển bí mật từ Thành phố Chromium về Vùng Safari."*
5. The original reveal fanfare audio plays (if macOS UI sounds are enabled).
6. `UserDefaults.standard.set(true, forKey: "isAgentModeActive")` is persisted.

### Turning OFF
- Turning the switch OFF immediately returns the app to calm Standard Mode with a 180ms cross-fade.

### Logo Transformation
- Plain duck (Standard) ↔ Fedora duck (Agent) suit-up/suit-down transformation, with full keyframe specifications and assets authored in `design/logo-transform/` (interactive demo at `design/logo-transform/demo.html`).

---

## 4. Deliverables Index

All files are located at:  
`file:///Users/merlindumbledore/Projects/viaduct-opengui/plans/261106-2105-v170-ui-ux-redesign/design/`

1. **`design-system.md`**: Complete token ladder (light/dark colors, SF Pro typography, radii, spacing, elevation), component specifications, comprehensive motion catalogue, animated icons, SwiftUI API compatibility matrix (with macOS 13 fallbacks), and original 3-sound UI audio system specification.
2. **`ia.md`**: Navigation hierarchy, consolidated 4-tab settings structure, main window state machine, onboarding checklist flow, menu bar menu structure, Agent mode toggle specifications, Section 7 in-depth sheets & dialogs, and language selection rules.
3. **`copy.json`**: Complete dictionary of 159 user-facing keys mapped with 100% four-way parity across Standard-EN, Standard-VI, Agent-EN, and Agent-VI.
4. **`mockups/motion.html`**: Living interactive motion prototype with Reduce Motion toggle, Web Audio API sound previews, and logo transformation links.
5. **`mockups/easter-egg-interactive.html`**: Interactive Settings → General toggle prototype with live mode switching and audio previews.
6. **`mockups/*.html` & `mockups/*.png`**: **46 high-resolution 2x Retina mockup renders** covering every single state, mode, language, modal dialog, and appearance.
7. **`review.html` & `review.png`**: Master overview review board (6400 × 11200 px at 2x) capturing the entire design system at a glance.

---

## 5. Open Questions & Recommendations for the User

1. **Version Number Strategy:**
   - *Recommendation:* Release this redesign as **Vibeduck 1.7.0** (or **2.0.0** if preferred as a major milestone). We recommend keeping continuous semver (1.7.0) so existing Sparkle 2 feeds update smoothly without breaking version check assumptions.
2. **Audio Preferences Toggle:**
   - *Status:* Approved. Sounds play only when the macOS system setting *"Play user interface sound effects"* (`com.apple.sound.beep.feedback`) is enabled.
   - *Open Question:* Would the user prefer an explicit in-app mute switch inside **Settings → General** ("Play sound effects") in addition to honoring the macOS system preference? (Recommended: Follow macOS system settings to keep the General settings panel clean).

---

## 6. Next Steps: Screen-by-Screen Implementation

Now that the design system, copy dictionary, information architecture, and visual mockups are approved:
1. **Phase 1 (Tokens & Core Components):** Update `Theme.swift` with the adaptive color ladder, typography tracking modifiers, spring tokens, and Liquid Glass helpers.
2. **Phase 2 (Settings Consolidation):** Refactor `SettingsView.swift` into the 4 consolidated tabs (`General`, `Extensions`, `Advanced`, `About`) with the new segmented language picker and Agent mode toggle.
3. **Phase 3 (Main Window State Machine):** Update `UserModeView.swift` to support Standard vs Agent deltas, dynamic phase stepper, and animated drop zone.
4. **Phase 4 (Onboarding, Modals & Menu Bar):** Apply the updated checklist to `SetupView.swift`, integrate modal sheets (`ExtensionDetailView`, `CertExpiryAlertView`, `StorePromptView`, `UninstallConfirmView`), and finalize `StatusMenu` in `App.swift`.
5. **Phase 5 (Visual Regression Verification):** Run the app locally and compare actual live screenshots against the rendered 2x mockups.

---

## 7. Fixes after Review

This design package underwent a comprehensive review and refinement pass addressing all findings:

1. **Layout & Word-Wrapping in Settings → Extensions:**
   - Fixed the "Chrome Web Store Integration" block in `settings-extensions-std-en.html` and `settings-extensions-agent-vi.html`. Added `gap: 16px` to `.card-row`, `flex: 1; min-width: 0;` to the title/description column, and `flex-shrink: 0;` to the buttons/status column. Text now wraps naturally without narrow-column squashing.
2. **Raw Copy Key Resolution:**
   - Resolved the raw copy key `✓ settings.extensions.store_button.status_on` to `✓ Active` in Standard English and `✓ Đã cắm chốt` in Agent Vietnamese.
   - Grepped and audited all mockups; zero unresolved raw keys remain.
3. **Elimination of Untranslated English in Vietnamese Mockups:**
   - `briefing-mission-agent-vi.html`: Replaced all English titles and descriptions with natural agent Vietnamese copy ("Hồ sơ nhiệm vụ", "Hàng gì cũng nhận", "Đột kích Thành phố Chromium", "Tự động kiểm tra & chữa lành", "Vào việc thôi").
   - `main-converting-agent-vi.html`: Replaced "Cancel Conversion" with "Hủy nhiệm vụ".
   - `settings-advanced-agent-vi.html`: Replaced "Pass custom query parameters into Safari popovers", "Open Stash Folder", and Mac migration descriptions with Vietnamese copy.
   - `settings-extensions-agent-vi.html`: Replaced "Lost sandbox entitlement" with "Mất quyền sandbox", and "Signed via Apple Development" with "Đã ký bằng Apple Development".
   - `queue-sheet-agent-vi.html`: Replaced "Batch Queue", "Converting Batch", "Done", "Signing Xcode project…" with natural Vietnamese agent terms.
   - `setup-agent-vi.html`, `import-sheet-agent-vi.html`, and `settings-about-agent-vi.html`: Translated all remaining action buttons and changelog entries. Product names (*Vibeduck*, *Safari*, *Chrome*, *Xcode*, *Viaduct-CLI*) and Xcode menu paths stay in English as required.
4. **SwiftUI API Version Compatibility & macOS 13 Fallbacks:**
   - Corrected the Liquid Glass note in `design-system.md`: `.glassEffect` is the macOS 26 (Tahoe) SwiftUI API; on macOS 13–15 use `.ultraThinMaterial` / `.regularMaterial`.
   - Added Section 4.4 compatibility matrix explicitly documenting minimum macOS versions (`.symbolEffect` = macOS 14, `PhaseAnimator`/`KeyframeAnimator` = macOS 14, `contentTransition(.numericText())` = macOS 14, `NavigationSplitView` = macOS 13) and their deterministic macOS 13 fallback implementations.
5. **Agent Mode Toggle & Removal of Secret Unlock Codes:**
   - Completely removed the 5-click logo gesture, Konami sequence, and typed `agentd`/`duck` codes everywhere (`ia.md`, `design-system.md`, `review.md`, `copy.json`, and mockups).
   - Promoted Agent Mode to an always-visible, first-class toggle in **Settings → General** with concise one-line descriptions in English and Vietnamese.
   - Toggling ON plays the reveal moment; toggling OFF instantly returns to Standard mode.
   - Transformed `mockups/easter-egg-interactive.html` into a live Settings → General toggle demonstration.
6. **Cultural & Neutral Vietnamese Addressing:**
   - Replaced "đồng chí" with the neutral and playful "sếp" across all reveal greetings ("Chào mừng sếp quay lại tổng hành dinh. Từ giờ, mọi chuyến hàng sẽ được vận chuyển bí mật từ Thành phố Chromium về Vùng Safari."). Kept English as "Welcome back to HQ, boss."
7. **Approved UI Sound System Specification:**
   - Added Section 5.5 to `design-system.md` detailing the 3 approved sounds: Reveal Fanfare (~1.2s), Stamp Thunk (<0.3s), and Soft Arrival Chime (<0.4s).
   - Specified that sounds play only when macOS "Play user interface sound effects" (`com.apple.sound.beep.feedback`) is enabled.
   - Synthesized playable Web Audio API sound previews directly in `motion.html` and `easter-egg-interactive.html`.
8. **Logo Transformation Boundary Delegation:**
   - Described the logo transformation briefly ("plain duck ↔ hat duck suit-up/suit-down, spec in design/logo-transform/") in `design-system.md`, `ia.md`, and `review.md`. Created links in interactive mockups to `design/logo-transform/demo.html`.
9. **Six New In-Depth Dialog & Sheet Mockups:**
   - Authored and rendered 6 additional mockups specified in IA section 7:
     - `store-prompt-std-en.html` & `store-prompt-agent-vi.html` (Chrome Web Store First-Run Prompt)
     - `official-version-prompt-std-en.html` & `official-version-prompt-agent-vi.html` (Official Version Available Detection)
     - `uninstall-confirm-std-en.html` & `uninstall-confirm-agent-vi.html` (Clean Traces Uninstall Confirmation)
10. **Copy Dictionary Completeness:**
    - Expanded `copy.json` from 105 to 159 keys, covering all new dialogs, sheets, status pills, and tour items.
    - Verified 100% four-way parity (`standard`/`agent` × `en`/`vi`) with automated schema validation.
11. **Retina 2x Rendering & Master Review Board:**
    - Re-rendered all 46 HTML mockups to 2x Retina PNGs with WebKit.
    - Regenerated `review.html` and the master overview board `review.png` (6400 × 11200 px at 2x) showcasing all 46 screens categorized across 10 functional sections.
