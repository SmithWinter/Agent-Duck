# Vibeduck 3.0 — Visual Mockup Suite & Design System Specification

**Target Version:** Vibeduck 3.0.0  
**Feature Scope:** Multi-drop Workspace Grid, Inline Batch Queue, Command Palette (⌘K)  
**Location:** `plans/261125-2356-v30-workspace-command-palette/design/`  
**Master Review Board:** [`review.png`](file:///Users/merlindumbledore/Projects/Vibeduck/plans/261125-2356-v30-workspace-command-palette/design/review.png)  

---

## 1. Overview & Objectives

Vibeduck 3.0 introduces a major visual and interaction upgrade built strictly on top of the established design system (`Theme.swift`, `Sources/Design/Tokens.swift`, `Sources/Design/Components.swift`):

1. **Multi-Drop Workspace:** The main window now accepts multiple `.crx`, `.zip`, `.xpi` files or unpacked directories simultaneously. The workspace expands into a 4-state card grid (`pending`, `converting`, `done`, `failed`) with batch toolbar controls.
2. **Inline Batch Queue:** Batch conversion transitions from a restrictive 480pt modal sheet (`ConversionQueueView.swift`) into an **inline main-window workspace view**, preserving access to the recent conversions sidebar, status bar, and real-time build logs.
3. **Command Palette (⌘K):** Raycast-style floating spotlight overlay providing instantaneous access to actions (convert, re-sign all, health check), deep-linking to Settings tabs via `SettingsNavigation.shared`, and quick-toggling between Standard and Agent modes.
4. **Two UIs over One Layout:** Both Standard Mode (calm native Apple HIG) and Agent Mode (Agent D secret operative story with tactical grid, route row, and `CLASSIFIED / TUYỆT MẬT` rubber stamps) share 100% identical geometry, frames, and control hit-targets.

---

## 2. Mockup Inventory

All mockups are rendered at **2× Retina resolution** (2080 × 1480 px for 1000 × 700 pt window screens, 1600 × 1280 px for 760 × 600 pt minimum-size screens, and 3200 × 8760 px for the master review board) using macOS native WebKit snapshot rendering.

| # | Screen Description | Mode | Appearance | File Path |
|---|---|---|---|---|
| **01a** | Multi-Drop Idle Workspace | Standard | Light | [`01-workspace-idle-standard-light.png`](file:///Users/merlindumbledore/Projects/Vibeduck/plans/261125-2356-v30-workspace-command-palette/design/01-workspace-idle-standard-light.png) |
| **01b** | Multi-Drop Idle Workspace | Standard | Dark | [`01-workspace-idle-standard-dark.png`](file:///Users/merlindumbledore/Projects/Vibeduck/plans/261125-2356-v30-workspace-command-palette/design/01-workspace-idle-standard-dark.png) |
| **01c** | Multi-Drop Idle Workspace | Agent | Dark | [`01-workspace-idle-agent-dark.png`](file:///Users/merlindumbledore/Projects/Vibeduck/plans/261125-2356-v30-workspace-command-palette/design/01-workspace-idle-agent-dark.png) |
| **01d** | Multi-Drop Idle Workspace | Agent | Light | [`01-workspace-idle-agent-light.png`](file:///Users/merlindumbledore/Projects/Vibeduck/plans/261125-2356-v30-workspace-command-palette/design/01-workspace-idle-agent-light.png) |
| **02a** | Workspace Multi-Card Grid | Standard | Light | [`02-workspace-grid-standard-light.png`](file:///Users/merlindumbledore/Projects/Vibeduck/plans/261125-2356-v30-workspace-command-palette/design/02-workspace-grid-standard-light.png) |
| **02b** | Workspace Multi-Card Grid | Standard | Dark | [`02-workspace-grid-standard-dark.png`](file:///Users/merlindumbledore/Projects/Vibeduck/plans/261125-2356-v30-workspace-command-palette/design/02-workspace-grid-standard-dark.png) |
| **02c** | Workspace Multi-Card Grid | Agent | Dark | [`02-workspace-grid-agent-dark.png`](file:///Users/merlindumbledore/Projects/Vibeduck/plans/261125-2356-v30-workspace-command-palette/design/02-workspace-grid-agent-dark.png) |
| **02d** | Workspace Multi-Card Grid | Agent | Light | [`02-workspace-grid-agent-light.png`](file:///Users/merlindumbledore/Projects/Vibeduck/plans/261125-2356-v30-workspace-command-palette/design/02-workspace-grid-agent-light.png) |
| **03a** | Inline Conversion Queue | Standard | Light | [`03-inline-queue-standard-light.png`](file:///Users/merlindumbledore/Projects/Vibeduck/plans/261125-2356-v30-workspace-command-palette/design/03-inline-queue-standard-light.png) |
| **03b** | Inline Conversion Queue | Standard | Dark | [`03-inline-queue-standard-dark.png`](file:///Users/merlindumbledore/Projects/Vibeduck/plans/261125-2356-v30-workspace-command-palette/design/03-inline-queue-standard-dark.png) |
| **03c** | Inline Conversion Queue | Agent | Dark | [`03-inline-queue-agent-dark.png`](file:///Users/merlindumbledore/Projects/Vibeduck/plans/261125-2356-v30-workspace-command-palette/design/03-inline-queue-agent-dark.png) |
| **03d** | Inline Conversion Queue | Agent | Light | [`03-inline-queue-agent-light.png`](file:///Users/merlindumbledore/Projects/Vibeduck/plans/261125-2356-v30-workspace-command-palette/design/03-inline-queue-agent-light.png) |
| **04a** | Command Palette Overlay ⌘K | Standard | Light | [`04-command-palette-standard-light.png`](file:///Users/merlindumbledore/Projects/Vibeduck/plans/261125-2356-v30-workspace-command-palette/design/04-command-palette-standard-light.png) |
| **04b** | Command Palette Overlay ⌘K | Standard | Dark | [`04-command-palette-standard-dark.png`](file:///Users/merlindumbledore/Projects/Vibeduck/plans/261125-2356-v30-workspace-command-palette/design/04-command-palette-standard-dark.png) |
| **04c** | Command Palette Overlay ⌘K | Agent | Dark | [`04-command-palette-agent-dark.png`](file:///Users/merlindumbledore/Projects/Vibeduck/plans/261125-2356-v30-workspace-command-palette/design/04-command-palette-agent-dark.png) |
| **04d** | Command Palette Overlay ⌘K | Agent | Light | [`04-command-palette-agent-light.png`](file:///Users/merlindumbledore/Projects/Vibeduck/plans/261125-2356-v30-workspace-command-palette/design/04-command-palette-agent-light.png) |
| **05a** | Delivered Success Screen | Standard | Light | [`05-delivered-success-standard-light.png`](file:///Users/merlindumbledore/Projects/Vibeduck/plans/261125-2356-v30-workspace-command-palette/design/05-delivered-success-standard-light.png) |
| **05b** | Delivered Success Screen | Standard | Dark | [`05-delivered-success-standard-dark.png`](file:///Users/merlindumbledore/Projects/Vibeduck/plans/261125-2356-v30-workspace-command-palette/design/05-delivered-success-standard-dark.png) |
| **05c** | Delivered Success Screen | Agent | Dark | [`05-delivered-success-agent-dark.png`](file:///Users/merlindumbledore/Projects/Vibeduck/plans/261125-2356-v30-workspace-command-palette/design/05-delivered-success-agent-dark.png) |
| **05d** | Delivered Success Screen | Agent | Light | [`05-delivered-success-agent-light.png`](file:///Users/merlindumbledore/Projects/Vibeduck/plans/261125-2356-v30-workspace-command-palette/design/05-delivered-success-agent-light.png) |
| **06a** | Workspace Grid Min-Size (760×600) | Standard | Light | [`06-workspace-grid-minsize-standard-light.png`](file:///Users/merlindumbledore/Projects/Vibeduck/plans/261125-2356-v30-workspace-command-palette/design/06-workspace-grid-minsize-standard-light.png) |
| **06b** | Workspace Grid Min-Size (760×600) | Standard | Dark | [`06-workspace-grid-minsize-standard-dark.png`](file:///Users/merlindumbledore/Projects/Vibeduck/plans/261125-2356-v30-workspace-command-palette/design/06-workspace-grid-minsize-standard-dark.png) |
| **06c** | Workspace Grid Min-Size (760×600) | Agent | Dark | [`06-workspace-grid-minsize-agent-dark.png`](file:///Users/merlindumbledore/Projects/Vibeduck/plans/261125-2356-v30-workspace-command-palette/design/06-workspace-grid-minsize-agent-dark.png) |
| **06d** | Workspace Grid Min-Size (760×600) | Agent | Light | [`06-workspace-grid-minsize-agent-light.png`](file:///Users/merlindumbledore/Projects/Vibeduck/plans/261125-2356-v30-workspace-command-palette/design/06-workspace-grid-minsize-agent-light.png) |
| **07a** | Inline Queue Min-Size (760×600) | Standard | Light | [`07-inline-queue-minsize-standard-light.png`](file:///Users/merlindumbledore/Projects/Vibeduck/plans/261125-2356-v30-workspace-command-palette/design/07-inline-queue-minsize-standard-light.png) |
| **07b** | Inline Queue Min-Size (760×600) | Standard | Dark | [`07-inline-queue-minsize-standard-dark.png`](file:///Users/merlindumbledore/Projects/Vibeduck/plans/261125-2356-v30-workspace-command-palette/design/07-inline-queue-minsize-standard-dark.png) |
| **07c** | Inline Queue Min-Size (760×600) | Agent | Dark | [`07-inline-queue-minsize-agent-dark.png`](file:///Users/merlindumbledore/Projects/Vibeduck/plans/261125-2356-v30-workspace-command-palette/design/07-inline-queue-minsize-agent-dark.png) |
| **07d** | Inline Queue Min-Size (760×600) | Agent | Light | [`07-inline-queue-minsize-agent-light.png`](file:///Users/merlindumbledore/Projects/Vibeduck/plans/261125-2356-v30-workspace-command-palette/design/07-inline-queue-minsize-agent-light.png) |
| **REV** | Master Design Review Board | Dual | Dark/All | [`review.png`](file:///Users/merlindumbledore/Projects/Vibeduck/plans/261125-2356-v30-workspace-command-palette/design/review.png) |

---

## 3. Code Correspondence & Architectural Mapping

The mockups map directly to existing and planned SwiftUI source files:

| Mockup Element | Primary SwiftUI View / File | Implementation Note |
|---|---|---|
| **Multi-Drop Drop Zone** | `Sources/UserModeView.swift` & `Sources/Features/Main/MainCards.swift` (`EmptyDropCard`) | `onDrop(of: [.fileURL, .url])` updated to receive multiple `NSItemProvider` items. |
| **Drop Rejection & Hint** | `Sources/Features/Main/DropGlyph.swift` & `DropRejection.swift` | Floating cards indicate `.crx`, `.zip`, `.xpi` and directory drop support. |
| **Workspace Multi-Grid** | `Sources/Features/Main/WorkspaceGrid.swift` & `MainCards.swift` | Adaptive `LazyVGrid` (`minCardWidth = 220pt`): 2+ columns in normal window, automatically collapses to 1 card per row inside the 360+ pt action column at 760×600 min-size (`06-*`). |
| **Inline Conversion Queue** | `Sources/Features/Shared/ConversionQueueView.swift` | Modal `.sheet(isPresented:)` is retired in favor of an inline main column panel; rows well shrinks cleanly and footer uses `ViewThatFits` to stack action buttons at 760×600 min-size (`07-*`). |
| **Live Log Console** | `Sources/Features/Shared/ConversionQueueView.swift` (Bottom Drawer) | Integrated collapsible terminal view displaying real-time compiler/linker stdout. |
| **Command Palette (⌘K)** | `Sources/Features/CommandPalette/CommandPaletteView.swift` (New Feature) | Centered floating modal overlay using liquid glass material, keyboard navigation (`↑`/`↓`/`⏎`), category grouping, and filter text field. |
| **Route Row (Agent Mode)** | `Sources/Features/Main/AgentChrome.swift` (`RouteRow`) | Preserved 26pt header strip under titlebar with crate progress tracker. |
| **Delivered Rubber Stamp** | `Sources/Features/Main/AgentChrome.swift` (`AgentStamp`) | `CLASSIFIED / TUYỆT MẬT` badge stamped at -12° tilt on batch completion. |
| **Recent Extensions Panel** | `Sources/UserModeView.swift` (`RecentConversions`) | Right-hand 290pt column remains intact across all states. |
| **Main Status Bar** | `Sources/Features/Main/MainDashboard.swift` (`MainStatusBar`) | Bottom thin line displaying engine version, Xcode readiness, signing identity, and ⌘K trigger. |

---

## 4. Discrepancies & Evolution from Vibeduck 2.x

1. **Drop Acceptance Cardinality:**
   - *2.x:* `ConverterViewModel` held a single `options.inputPath: String`.
   - *3.0:* `ConverterViewModel` expands to hold a staging collection `workspaceItems: [WorkspaceItem]` when multiple files are dropped, automatically switching `UserModeView` from single-drop to workspace-grid mode.
2. **Sheet vs. Inline Queue:**
   - *2.x:* Dropping multiple files or running batch triggered a modal `.sheet` with fixed `frame(width: 480)`.
   - *3.0:* Renders inline within `actionColumn()`, giving 620pt+ width for rich progress rows, live logs, and inline retry actions while keeping recent conversions visible.
3. **Command Palette Integration:**
   - *2.x:* Actions were scattered across macOS menu bar items and Settings tabs.
   - *3.0:* Unified searchable palette bound to `⌘K` and the titlebar pill button. Deep-links directly to Settings tabs via `SettingsNavigation.shared.selectedTab = ...`.
4. **Clean-Room Enforcement:**
   - Zero competitor identifiers or references in all mockups, SVGs, and documentation. All design elements strictly derive from the clean-room specification.

---

## 5. Artifact Reproduction

All HTML templates reside in `mockups/`. To regenerate the PNG mockups at any time:

```bash
# 1. Generate HTML templates and render task manifest
python3 plans/261125-2356-v30-workspace-command-palette/design/generate.py

# 2. Render all 29 PNG mockups via native macOS WebKit
swift -O plans/261125-2356-v30-workspace-command-palette/design/batch_render.swift \
  plans/261125-2356-v30-workspace-command-palette/design/tasks.json
```
