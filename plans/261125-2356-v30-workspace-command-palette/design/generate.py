import os
import json
import subprocess

BASE_DIR = os.path.dirname(os.path.abspath(__file__))
MOCKUPS_DIR = os.path.join(BASE_DIR, "mockups")
os.makedirs(MOCKUPS_DIR, exist_ok=True)

DUCK_PLAIN_SVG = '''<svg viewBox="0 0 768 768" width="32" height="32">
  <defs>
    <linearGradient id="vTealP" x1="15%" y1="5%" x2="85%" y2="95%">
      <stop offset="0%" stop-color="#2CD5C4" />
      <stop offset="50%" stop-color="#16A094" />
      <stop offset="100%" stop-color="#0C625B" />
    </linearGradient>
  </defs>
  <path fill="url(#vTealP)" fill-rule="evenodd" d="
    M 416.0 252.0 C 456.0 252.0 520.0 256.0 570.0 262.0 C 580.0 274.0 584.0 298.0 575.8 326.7
    L 643.0 326.7 C 673.2 326.7 691.7 348.6 688.4 377.1 C 683.3 405.7 658.1 425.0 617.8 425.0
    L 552.3 425.0 C 574.1 467.0 588.4 517.4 588.4 572.0 C 588.4 639.2 542.2 681.2 458.2 681.2
    L 197.8 681.2 C 147.4 681.2 112.1 639.2 109.6 588.8 C 105.4 530.0 101.2 475.4 101.2 458.6
    C 101.2 439.3 118.0 429.2 134.8 441.8 C 164.2 462.8 218.8 496.4 269.2 500.6 C 319.6 504.8
    357.4 475.4 382.6 429.2 C 407.8 387.2 424.6 341.0 424.6 294.8 C 422.9 273.8 416.0 265.0 416.0 252.0 Z
    M 473.0 292.0 C 485.0 288.0 515.0 292.0 528.0 297.0 C 522.0 312.0 495.0 316.0 473.0 292.0 Z
    M 354.0 630.8 L 461.6 630.8 Q 475.0 630.8 475.0 617.4 L 475.0 546.8 C 475.0 509.0 445.6 479.6 407.8 479.6
    C 370.0 479.6 340.6 509.0 340.6 546.8 L 340.6 617.4 Q 340.6 630.8 354.0 630.8 Z
  "/>
</svg>'''

DUCK_FEDORA_SVG = '''<svg viewBox="0 0 768 768" width="32" height="32">
  <defs>
    <linearGradient id="vTealF" x1="15%" y1="5%" x2="85%" y2="95%">
      <stop offset="0%" stop-color="#2CD5C4" />
      <stop offset="50%" stop-color="#16A094" />
      <stop offset="100%" stop-color="#0C625B" />
    </linearGradient>
  </defs>
  <path fill="url(#vTealF)" fill-rule="evenodd" d="
    M 416.0 252.0 C 456.0 252.0 520.0 256.0 570.0 262.0 C 580.0 274.0 584.0 298.0 575.8 326.7
    L 643.0 326.7 C 673.2 326.7 691.7 348.6 688.4 377.1 C 683.3 405.7 658.1 425.0 617.8 425.0
    L 552.3 425.0 C 574.1 467.0 588.4 517.4 588.4 572.0 C 588.4 639.2 542.2 681.2 458.2 681.2
    L 197.8 681.2 C 147.4 681.2 112.1 639.2 109.6 588.8 C 105.4 530.0 101.2 475.4 101.2 458.6
    C 101.2 439.3 118.0 429.2 134.8 441.8 C 164.2 462.8 218.8 496.4 269.2 500.6 C 319.6 504.8
    357.4 475.4 382.6 429.2 C 407.8 387.2 424.6 341.0 424.6 294.8 C 422.9 273.8 416.0 265.0 416.0 252.0 Z
    M 473.0 292.0 C 485.0 288.0 515.0 292.0 528.0 297.0 C 522.0 312.0 495.0 316.0 473.0 292.0 Z
    M 354.0 630.8 L 461.6 630.8 Q 475.0 630.8 475.0 617.4 L 475.0 546.8 C 475.0 509.0 445.6 479.6 407.8 479.6
    C 370.0 479.6 340.6 509.0 340.6 546.8 L 340.6 617.4 Q 340.6 630.8 354.0 630.8 Z
  "/>
  <g transform="rotate(-5 505 215)">
    <path fill="url(#vTealF)" d="M 602 206 C 608 170 604 130 590 108 C 574 96 546 98 524 110 C 502 118 474 106 446 110 C 432 114 428 132 428 150 C 428 170 424 190 422 206 C 482 200 550 200 602 206 Z" />
    <path fill="#0C625B" d="M 604 182 C 552 176 476 178 424 184 L 422 206 C 482 200 550 200 602 206 Z" />
    <path fill="url(#vTealF)" d="M 682 202 C 686 192 674 188 658 192 C 610 198 552 204 502 206 C 440 208 380 210 332 222 C 316 226 316 242 332 242 C 382 238 442 230 502 228 C 562 226 622 222 664 216 C 678 214 684 210 682 202 Z" />
  </g>
</svg>'''

PUZZLE_SVG = '''<svg viewBox="0 0 24 24" width="28" height="28" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round">
  <path d="M19.439 7.85c-.049-.322.059-.648.289-.878l1.568-1.568c.47-.47.47-1.233 0-1.704l-.707-.707a1.205 1.205 0 0 0-1.704 0l-1.568 1.568a.86.86 0 0 1-.878.29c-.322-.049-.648.059-.878.289l-.707.707a1.205 1.205 0 0 0 0 1.704l1.568 1.568c.23.23.338.556.289.878-.049.322.059.648.289.878l.707.707a1.205 1.205 0 0 0 1.704 0l1.568-1.568c.23-.23.556-.338.878-.289.322.049.648-.059.878-.289l.707-.707a1.205 1.205 0 0 0 0-1.704l-1.568-1.568a.86.86 0 0 1-.29-.878z" />
  <path d="M14 4h-4a2 2 0 0 0-2 2v2a2 2 0 1 1 0 4v2a2 2 0 0 0 2 2h2a2 2 0 1 1 4 0h2a2 2 0 0 0 2-2v-4" />
</svg>'''

CRATE_SVG = '''<svg viewBox="0 0 24 24" width="28" height="28" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round">
  <path d="M21 8a2 2 0 0 0-1-1.73l-7-4a2 2 0 0 0-2 0l-7 4A2 2 0 0 0 3 8v8a2 2 0 0 0 1 1.73l7 4a2 2 0 0 0 2 0l7-4A2 2 0 0 0 21 16Z" />
  <path d="m3.3 7 8.7 5 8.7-5" />
  <path d="M12 22V12" />
</svg>'''

def get_base_css(theme):
    if theme == "light":
        return '''
        :root {
            --canvas: #F5F5F7;
            --surface: #FFFFFF;
            --surface-elevated: #F0F0F2;
            --surface-card: #EAEAEC;
            --hairline: rgba(0, 0, 0, 0.10);
            --hairline-soft: rgba(0, 0, 0, 0.05);
            --hairline-strong: rgba(0, 0, 0, 0.18);
            --ink: #1D1D1F;
            --body: #3A3A3C;
            --mute: #6E6E73;
            --ash: #9A9AA0;
            --stone: #BFBFC4;
            --primary: #16746F;
            --primary-pressed: #0F5551;
            --on-primary: #FFFFFF;
            --accent-green: #1A9D5A;
            --accent-green-text: #147A46;
            --accent-yellow: #D4A017;
            --accent-yellow-text: #8A680F;
            --accent-red: #E5484D;
            --accent-red-text: #CE1D23;
            --grid-line: rgba(22, 116, 111, 0.04);
            --window-shadow: 0 24px 64px rgba(0,0,0,0.18), 0 4px 16px rgba(0,0,0,0.08);
            --glass-bg: rgba(255, 255, 255, 0.85);
            --overlay-dim: rgba(0, 0, 0, 0.32);
        }
        '''
    else:
        return '''
        :root {
            --canvas: #1A1A1C;
            --surface: #222225;
            --surface-elevated: #2A2A2E;
            --surface-card: #323237;
            --hairline: rgba(255, 255, 255, 0.12);
            --hairline-soft: rgba(255, 255, 255, 0.06);
            --hairline-strong: rgba(255, 255, 255, 0.22);
            --ink: #F5F5F7;
            --body: #D4D4D8;
            --mute: #98989F;
            --ash: #68686E;
            --stone: #49494E;
            --primary: #21AF9F;
            --primary-pressed: #1B958A;
            --on-primary: #0A1A1E;
            --accent-green: #30D158;
            --accent-green-text: #30D158;
            --accent-yellow: #FFC53D;
            --accent-yellow-text: #FFC53D;
            --accent-red: #FF6369;
            --accent-red-text: #FF7378;
            --grid-line: rgba(44, 213, 196, 0.03);
            --window-shadow: 0 32px 72px rgba(0,0,0,0.65), 0 8px 24px rgba(0,0,0,0.4);
            --glass-bg: rgba(34, 34, 37, 0.85);
            --overlay-dim: rgba(0, 0, 0, 0.65);
        }
        '''

COMMON_CSS = '''
* { box-sizing: border-box; margin: 0; padding: 0; }
body {
    background-color: transparent;
    color: var(--body);
    font-family: -apple-system, BlinkMacSystemFont, "SF Pro Text", "SF Pro Display", system-ui, sans-serif;
    display: flex;
    align-items: center;
    justify-content: center;
    min-height: 100vh;
    padding: 20px;
    -webkit-font-smoothing: antialiased;
}
.window-frame {
    width: 1000px;
    height: 700px;
    background: var(--canvas);
    border: 1px solid var(--hairline-strong);
    border-radius: 16px;
    box-shadow: var(--window-shadow);
    display: flex;
    flex-direction: column;
    overflow: hidden;
    position: relative;
}
.window-frame.minsize {
    width: 760px;
    height: 600px;
}
.window-frame.minsize .titlebar {
    height: 42px;
    padding: 0 14px;
}
.window-frame.minsize .app-header {
    padding: 10px 16px;
}
.window-frame.minsize .app-header svg {
    width: 28px;
    height: 28px;
}
.window-frame.minsize .app-title-group h1 {
    font-size: 16px;
}
.window-frame.minsize .app-title-group p {
    font-size: 11px;
    white-space: nowrap;
    overflow: hidden;
    text-overflow: ellipsis;
    max-width: 500px;
}
.window-frame.minsize .route-row {
    padding: 5px 16px;
    font-size: 10px;
}
.window-frame.minsize .dashboard-body {
    padding: 16px;
    gap: 16px;
}
.window-frame.minsize .sidebar-col {
    width: 300px;
}
.window-frame.minsize .status-bar {
    height: 28px;
    padding: 0 16px;
    font-size: 10px;
}
.window-frame.minsize .status-bar-left {
    gap: 10px;
}
.window-frame.agent {
    background-image: 
        linear-gradient(var(--grid-line) 1px, transparent 1px),
        linear-gradient(90deg, var(--grid-line) 1px, transparent 1px);
    background-size: 24px 24px;
}
.window-frame::before {
    content: "";
    position: absolute;
    top: 0; left: 0; right: 0; height: 1px;
    background: linear-gradient(90deg, transparent 5%, rgba(255,255,255,0.2) 20%, rgba(255,255,255,0.2) 80%, transparent 95%);
    z-index: 100;
}
.titlebar {
    height: 48px;
    display: flex;
    align-items: center;
    justify-content: space-between;
    padding: 0 16px;
    border-bottom: 1px solid var(--hairline-soft);
    user-select: none;
    background: var(--glass-bg);
    backdrop-filter: blur(20px);
    flex-shrink: 0;
}
.traffic-lights {
    display: flex;
    gap: 8px;
    align-items: center;
}
.light {
    width: 12px;
    height: 12px;
    border-radius: 50%;
}
.light.red { background: #FF5F56; border: 1px solid #E0443E; }
.light.yellow { background: #FFBD2E; border: 1px solid #DEA123; }
.light.green { background: #27C93F; border: 1px solid #1AAB29; }
.title-center {
    display: flex;
    align-items: center;
    gap: 8px;
    font-size: 13px;
    font-weight: 600;
    color: var(--ink);
}
.badge-agent {
    font-size: 9px;
    font-weight: 700;
    color: var(--primary);
    border: 1px solid var(--primary);
    padding: 1px 7px;
    border-radius: 999px;
    letter-spacing: 0.6px;
    background: rgba(44, 213, 196, 0.08);
}
.titlebar-actions {
    display: flex;
    align-items: center;
    gap: 8px;
}
.btn-palette-hint {
    font-size: 11px;
    font-weight: 600;
    color: var(--mute);
    background: var(--surface-elevated);
    border: 1px solid var(--hairline);
    padding: 3px 8px;
    border-radius: 6px;
    display: flex;
    align-items: center;
    gap: 4px;
}
.btn-icon {
    width: 28px;
    height: 28px;
    display: flex;
    align-items: center;
    justify-content: center;
    border-radius: 6px;
    border: 1px solid var(--hairline-soft);
    background: transparent;
    color: var(--mute);
}
.app-header {
    padding: 14px 24px;
    display: flex;
    align-items: center;
    justify-content: space-between;
    border-bottom: 1px solid var(--hairline-soft);
    background: var(--surface);
    flex-shrink: 0;
}
.header-left {
    display: flex;
    align-items: center;
    gap: 14px;
}
.app-title-group h1 {
    font-size: 18px;
    font-weight: 600;
    color: var(--ink);
    letter-spacing: -0.2px;
}
.app-title-group p {
    font-size: 12px;
    color: var(--mute);
    margin-top: 1px;
}
.route-row {
    padding: 6px 24px;
    background: var(--surface-elevated);
    border-bottom: 1px solid var(--hairline-soft);
    display: flex;
    align-items: center;
    justify-content: space-between;
    font-size: 11px;
    flex-shrink: 0;
}
.route-chip {
    display: inline-flex;
    align-items: center;
    gap: 8px;
    background: var(--surface);
    border: 1px solid var(--hairline);
    padding: 3px 12px;
    border-radius: 999px;
    font-weight: 500;
    color: var(--mute);
}
.route-chip .destination {
    color: var(--primary);
    font-weight: 600;
}
.route-track {
    display: flex;
    align-items: center;
    gap: 6px;
    color: var(--mute);
    font-size: 10px;
}
.route-dot {
    width: 6px;
    height: 6px;
    border-radius: 50%;
    background: var(--hairline-strong);
}
.route-dot.active {
    background: var(--primary);
    box-shadow: 0 0 6px var(--primary);
}
.dashboard-body {
    flex: 1;
    display: flex;
    gap: 16px;
    padding: 16px 20px;
    overflow: hidden;
    position: relative;
}
.workspace-col {
    flex: 1;
    display: flex;
    flex-direction: column;
    min-width: 0;
    gap: 12px;
}
.sidebar-col {
    width: 290px;
    background: var(--surface);
    border: 1px solid var(--hairline);
    border-radius: 12px;
    display: flex;
    flex-direction: column;
    overflow: hidden;
    flex-shrink: 0;
}
.sidebar-header {
    padding: 12px 14px 8px;
    border-bottom: 1px solid var(--hairline-soft);
}
.sidebar-title-row {
    display: flex;
    justify-content: space-between;
    align-items: center;
    margin-bottom: 8px;
}
.sidebar-title {
    font-size: 12px;
    font-weight: 600;
    color: var(--ink);
    text-transform: uppercase;
    letter-spacing: 0.5px;
}
.sidebar-count {
    font-size: 11px;
    color: var(--mute);
    background: var(--surface-elevated);
    padding: 1px 6px;
    border-radius: 4px;
}
.search-box {
    width: 100%;
    padding: 6px 8px 6px 24px;
    background: var(--surface-elevated);
    border: 1px solid var(--hairline);
    border-radius: 6px;
    font-size: 11px;
    color: var(--ink);
    outline: none;
    position: relative;
}
.search-wrapper {
    position: relative;
    display: flex;
    align-items: center;
}
.search-icon {
    position: absolute;
    left: 8px;
    font-size: 11px;
    color: var(--mute);
}
.sidebar-list {
    flex: 1;
    overflow-y: auto;
    padding: 6px 8px;
    display: flex;
    flex-direction: column;
    gap: 4px;
}
.recent-item {
    padding: 8px 10px;
    border-radius: 8px;
    display: flex;
    align-items: center;
    gap: 10px;
    background: transparent;
    border: 1px solid transparent;
}
.recent-item:hover, .recent-item.active {
    background: var(--surface-elevated);
    border-color: var(--hairline-soft);
}
.recent-icon {
    width: 28px;
    height: 28px;
    border-radius: 6px;
    display: flex;
    align-items: center;
    justify-content: center;
    font-size: 13px;
    font-weight: 700;
    color: #fff;
    flex-shrink: 0;
}
.recent-info {
    flex: 1;
    min-width: 0;
}
.recent-name {
    font-size: 12px;
    font-weight: 500;
    color: var(--ink);
    white-space: nowrap;
    overflow: hidden;
    text-overflow: ellipsis;
}
.recent-meta {
    font-size: 10px;
    color: var(--mute);
    display: flex;
    align-items: center;
    gap: 6px;
    margin-top: 1px;
}
.pill {
    display: inline-flex;
    align-items: center;
    gap: 4px;
    font-size: 10px;
    font-weight: 600;
    padding: 2px 7px;
    border-radius: 999px;
    white-space: nowrap;
}
.pill.healthy {
    background: rgba(48, 209, 88, 0.14);
    color: var(--accent-green-text);
}
.pill.adhoc {
    background: rgba(152, 152, 159, 0.15);
    color: var(--body);
}
.pill.warning {
    background: rgba(255, 197, 61, 0.15);
    color: var(--accent-yellow-text);
}
.pill.error {
    background: rgba(255, 99, 105, 0.15);
    color: var(--accent-red-text);
}
.pill.converting {
    background: rgba(33, 175, 159, 0.15);
    color: var(--primary);
}
.pill.pending {
    background: rgba(154, 154, 160, 0.15);
    color: var(--ash);
}
.btn-primary {
    background: var(--primary);
    color: var(--on-primary);
    font-size: 13px;
    font-weight: 600;
    padding: 8px 18px;
    border-radius: 8px;
    border: none;
    display: inline-flex;
    align-items: center;
    gap: 6px;
    cursor: pointer;
}
.btn-secondary {
    background: var(--surface);
    color: var(--ink);
    font-size: 13px;
    font-weight: 500;
    padding: 8px 16px;
    border-radius: 8px;
    border: 1px solid var(--hairline-strong);
    display: inline-flex;
    align-items: center;
    gap: 6px;
}
.btn-small {
    padding: 5px 10px;
    font-size: 11px;
    font-weight: 500;
    border-radius: 6px;
}
.status-bar {
    height: 30px;
    background: var(--surface);
    border-top: 1px solid var(--hairline-soft);
    display: flex;
    align-items: center;
    justify-content: space-between;
    padding: 0 18px;
    font-size: 11px;
    color: var(--mute);
    flex-shrink: 0;
}
.status-bar-left {
    display: flex;
    align-items: center;
    gap: 16px;
}
.status-item {
    display: flex;
    align-items: center;
    gap: 5px;
}
.stamp {
    display: inline-block;
    padding: 4px 10px;
    font-size: 12px;
    font-weight: 800;
    text-transform: uppercase;
    letter-spacing: 1.5px;
    border: 2px solid var(--primary);
    color: var(--primary);
    border-radius: 4px;
    transform: rotate(-10deg);
    box-shadow: 0 0 12px rgba(44, 213, 196, 0.2);
}
'''

def build_sidebar(mode, theme):
    active_class = "active"
    return f'''
    <div class="sidebar-col">
        <div class="sidebar-header">
            <div class="sidebar-title-row">
                <span class="sidebar-title">{"Smuggled Dossiers" if mode == "agent" else "Recent Extensions"}</span>
                <span class="sidebar-count">3 installed</span>
            </div>
            <div class="search-wrapper">
                <span class="search-icon">🔍</span>
                <input class="search-box" type="text" placeholder="Filter extensions…" />
            </div>
        </div>
        <div class="sidebar-list">
            <div class="recent-item {active_class}">
                <div class="recent-icon" style="background: #E5484D;">uB</div>
                <div class="recent-info">
                    <div class="recent-name">uBlock Origin</div>
                    <div class="recent-meta">
                        <span>v1.56.0</span>
                        <span class="pill healthy">✓ Healthy</span>
                    </div>
                </div>
            </div>
            <div class="recent-item">
                <div class="recent-icon" style="background: #3B3838;">DR</div>
                <div class="recent-info">
                    <div class="recent-name">Dark Reader</div>
                    <div class="recent-meta">
                        <span>v4.9.77</span>
                        <span class="pill adhoc">Ad-hoc</span>
                    </div>
                </div>
            </div>
            <div class="recent-item">
                <div class="recent-icon" style="background: #175DDC;">BW</div>
                <div class="recent-info">
                    <div class="recent-name">Bitwarden Vault</div>
                    <div class="recent-meta">
                        <span>v2024.3.0</span>
                        <span class="pill healthy">✓ Healthy</span>
                    </div>
                </div>
            </div>
        </div>
    </div>
    '''

def build_window(content_html, mode="standard", theme="dark", overlay_html="", minsize=False):
    duck_icon = DUCK_FEDORA_SVG if mode == "agent" else DUCK_PLAIN_SVG
    agent_badge = '<span class="badge-agent">AGENT OPERATION</span>' if mode == "agent" else ''
    minsize_class = " minsize" if minsize else ""
    route_row = ''
    if mode == "agent":
        route_row = '''
        <div class="route-row">
            <div class="route-chip">
                <span>🏢 Chromium City</span>
                <span style="color:var(--mute);">➔</span>
                <span class="destination">🧭 Safari Operation Base</span>
            </div>
            <div class="route-track">
                <span>ROUTE RUN:</span>
                <span class="route-dot active"></span>
                <span class="route-dot active"></span>
                <span class="route-dot"></span>
                <span class="route-dot"></span>
                <span style="font-family:monospace; margin-left:4px;">SEC-ALPHA</span>
            </div>
        </div>
        '''

    status_bar = f'''
    <div class="status-bar">
        <div class="status-bar-left">
            <span class="status-item">⚡ Native Engine 2.0.19</span>
            <span class="status-item">✓ Xcode 15.4 Ready</span>
            <span class="status-item">{"🛡 Operative Channel" if mode == "agent" else "🔑 Apple Development"}</span>
        </div>
        <div>
            <span class="btn-palette-hint">⌘K Command Palette</span>
        </div>
    </div>
    '''

    return f'''<!DOCTYPE html>
<html>
<head>
<meta charset="utf-8">
<style>
{get_base_css(theme)}
{COMMON_CSS}
</style>
</head>
<body>
<div class="window-frame {mode}{minsize_class}">
    <div class="titlebar">
        <div class="traffic-lights">
            <div class="light red"></div>
            <div class="light yellow"></div>
            <div class="light green"></div>
        </div>
        <div class="title-center">
            {duck_icon}
            <span>Agent Duck</span>
            {agent_badge}
        </div>
        <div class="titlebar-actions">
            <span class="btn-palette-hint">⌘K</span>
            <button class="btn-icon">⚙</button>
        </div>
    </div>

    <div class="app-header">
        <div class="header-left">
            {duck_icon}
            <div class="app-title-group">
                <h1>Agent Duck 3.0</h1>
                <p>{"Smuggle multiple Chromium crates across into the Safari Zone." if mode == "agent" else "Convert Chrome, Firefox & Edge extensions to native Safari Web Extensions."}</p>
            </div>
        </div>
        <div>
            <span class="pill {"converting" if mode == "agent" else "healthy"}">{"OPERATIVE READY" if mode == "agent" else "v3.0.0"}</span>
        </div>
    </div>

    {route_row}

    <div class="dashboard-body">
        <div class="workspace-col">
            {content_html}
        </div>
        {build_sidebar(mode, theme)}
    </div>

    {status_bar}

    {overlay_html}
</div>
</body>
</html>
'''

# 1. Screen 01: Multi-Drop Idle
def render_screen_01(mode, theme):
    glyph = CRATE_SVG if mode == "agent" else PUZZLE_SVG
    title = "Drop the crates here" if mode == "agent" else "Choose or drop extensions"
    subtitle = "Toss me multiple .crx, .zip, .xpi or unpacked crates at once. Batch route ready." if mode == "agent" else "Drop multiple .crx, .zip, .xpi files or unpacked folders to build your workspace"
    
    content = f'''
    <div style="flex:1; border: 2px dashed var(--hairline-strong); border-radius: 14px; background: var(--surface-card); display:flex; flex-direction:column; align-items:center; justify-content:center; text-align:center; padding: 30px 20px; position:relative; overflow:hidden;">
        <!-- Multi-card drop ghost visual -->
        <div style="display:flex; gap:12px; margin-bottom: 20px; opacity:0.9;">
            <div style="width:56px; height:68px; border-radius:8px; background:var(--surface); border:1px solid var(--hairline-strong); box-shadow:0 8px 16px rgba(0,0,0,0.15); display:flex; flex-direction:column; align-items:center; justify-content:center; transform: rotate(-8deg);">
                <span style="font-size:20px;">📦</span>
                <span style="font-size:9px; font-weight:700; color:var(--primary); margin-top:4px;">.crx</span>
            </div>
            <div style="width:64px; height:76px; border-radius:10px; background:var(--surface); border:2px solid var(--primary); box-shadow:0 12px 24px rgba(33,175,159,0.25); display:flex; flex-direction:column; align-items:center; justify-content:center; transform: translateY(-6px); z-index:2;">
                <span style="font-size:26px;">🧩</span>
                <span style="font-size:10px; font-weight:800; color:var(--primary); margin-top:4px;">MULTI</span>
            </div>
            <div style="width:56px; height:68px; border-radius:8px; background:var(--surface); border:1px solid var(--hairline-strong); box-shadow:0 8px 16px rgba(0,0,0,0.15); display:flex; flex-direction:column; align-items:center; justify-content:center; transform: rotate(8deg);">
                <span style="font-size:20px;">🗂</span>
                <span style="font-size:9px; font-weight:700; color:var(--mute); margin-top:4px;">.zip</span>
            </div>
        </div>

        <h2 style="font-size:17px; font-weight:600; color:var(--ink); margin-bottom:6px;">{title}</h2>
        <p style="font-size:12px; color:var(--mute); max-width:380px; line-height:1.4; margin-bottom:20px;">{subtitle}</p>

        <div style="display:flex; gap:10px; align-items:center;">
            <button class="btn-primary">
                <span>📂</span>
                <span>Choose Files… (⌘O)</span>
            </button>
            <button class="btn-secondary">
                <span>🌐</span>
                <span>Import Browser</span>
            </button>
            <button class="btn-secondary">
                <span>🔗</span>
                <span>Paste Store Link (⌘V)</span>
            </button>
        </div>

        <div style="position:absolute; bottom:12px; font-size:11px; color:var(--ash); display:flex; align-items:center; gap:6px;">
            <span>💡 Tip: Select 10+ extensions at once in Finder and drag right here</span>
        </div>
    </div>
    '''
    return build_window(content, mode, theme)

# 2. Screen 02: Workspace Grid
def render_screen_02(mode, theme):
    content = f'''
    <div style="display:flex; flex-direction:column; height:100%; gap:12px;">
        <!-- Workspace Toolbar -->
        <div style="display:flex; justify-content:space-between; align-items:center; background:var(--surface); padding:10px 16px; border-radius:10px; border:1px solid var(--hairline);">
            <div style="display:flex; align-items:center; gap:10px;">
                <span style="font-size:13px; font-weight:600; color:var(--ink);">Workspace</span>
                <span class="pill converting">4 EXTENSIONS LOADED</span>
                <span style="font-size:11px; color:var(--mute);">1 converting • 1 delivered • 1 pending • 1 failed</span>
            </div>
            <div style="display:flex; gap:8px;">
                <button class="btn-secondary btn-small">+ Add More…</button>
                <button class="btn-secondary btn-small">Clear Done</button>
                <button class="btn-primary btn-small">Convert All (⏎)</button>
            </div>
        </div>

        <!-- 2x2 Grid -->
        <div style="flex:1; display:grid; grid-template-columns: 1fr 1fr; grid-template-rows: 1fr 1fr; gap:12px;">
            <!-- Card 1: Delivered -->
            <div style="background:var(--surface); border:1px solid var(--hairline); border-radius:12px; padding:14px; display:flex; flex-direction:column; justify-content:space-between; box-shadow:0 2px 8px rgba(0,0,0,0.04);">
                <div>
                    <div style="display:flex; justify-content:space-between; align-items:flex-start;">
                        <div style="display:flex; gap:10px; align-items:center;">
                            <div style="width:36px; height:36px; border-radius:8px; background:#E5484D; color:#fff; display:flex; align-items:center; justify-content:center; font-weight:700; font-size:15px;">uB</div>
                            <div>
                                <div style="font-size:13px; font-weight:600; color:var(--ink);">uBlock Origin</div>
                                <div style="font-size:11px; color:var(--mute);">v1.56.0 • 840 KB • CRX</div>
                            </div>
                        </div>
                        <span class="pill healthy">✓ Delivered</span>
                    </div>
                    <div style="margin-top:12px; font-size:11px; color:var(--body); line-height:1.4;">
                        Safari Web Extension generated & ad-hoc signed. Ready to enable.
                    </div>
                </div>
                <div style="display:flex; justify-content:space-between; align-items:center; border-top:1px solid var(--hairline-soft); padding-top:8px; margin-top:8px;">
                    <span style="font-size:10px; color:var(--ash);">ID: com.smithwinter.ublock</span>
                    <button class="btn-secondary btn-small">Open Safari</button>
                </div>
            </div>

            <!-- Card 2: Converting (Active) -->
            <div style="background:var(--surface); border:1.5px solid var(--primary); border-radius:12px; padding:14px; display:flex; flex-direction:column; justify-content:space-between; box-shadow:0 4px 16px rgba(33,175,159,0.15);">
                <div>
                    <div style="display:flex; justify-content:space-between; align-items:flex-start;">
                        <div style="display:flex; gap:10px; align-items:center;">
                            <div style="width:36px; height:36px; border-radius:8px; background:#3B3838; color:#fff; display:flex; align-items:center; justify-content:center; font-weight:700; font-size:15px;">DR</div>
                            <div>
                                <div style="font-size:13px; font-weight:600; color:var(--ink);">Dark Reader</div>
                                <div style="font-size:11px; color:var(--mute);">v4.9.77 • 1.2 MB • ZIP</div>
                            </div>
                        </div>
                        <span class="pill converting">⚙ Converting 68%</span>
                    </div>
                    <div style="margin-top:12px;">
                        <div style="display:flex; justify-content:space-between; font-size:11px; color:var(--ink); font-weight:500; margin-bottom:4px;">
                            <span>Step 3/4: Creating Safari App Extension wrapper…</span>
                            <span>68%</span>
                        </div>
                        <div style="height:6px; background:var(--surface-elevated); border-radius:3px; overflow:hidden;">
                            <div style="height:100%; width:68%; background:var(--primary); border-radius:3px;"></div>
                        </div>
                    </div>
                </div>
                <div style="display:flex; justify-content:space-between; align-items:center; border-top:1px solid var(--hairline-soft); padding-top:8px; margin-top:8px;">
                    <span style="font-size:10px; color:var(--mute);">Time remaining: ~2s</span>
                    <button class="btn-secondary btn-small">Cancel</button>
                </div>
            </div>

            <!-- Card 3: Pending -->
            <div style="background:var(--surface); border:1px solid var(--hairline); border-radius:12px; padding:14px; display:flex; flex-direction:column; justify-content:space-between;">
                <div>
                    <div style="display:flex; justify-content:space-between; align-items:flex-start;">
                        <div style="display:flex; gap:10px; align-items:center;">
                            <div style="width:36px; height:36px; border-radius:8px; background:#175DDC; color:#fff; display:flex; align-items:center; justify-content:center; font-weight:700; font-size:15px;">BW</div>
                            <div>
                                <div style="font-size:13px; font-weight:600; color:var(--ink);">Bitwarden Vault</div>
                                <div style="font-size:11px; color:var(--mute);">v2024.3.0 • 2.4 MB • CRX</div>
                            </div>
                        </div>
                        <span class="pill pending">Queued</span>
                    </div>
                    <div style="margin-top:12px; font-size:11px; color:var(--mute); line-height:1.4;">
                        Waiting for available build slot. Manifest V3 with 12 permissions inspected.
                    </div>
                </div>
                <div style="display:flex; justify-content:space-between; align-items:center; border-top:1px solid var(--hairline-soft); padding-top:8px; margin-top:8px;">
                    <span style="font-size:10px; color:var(--ash);">Queue position: #1</span>
                    <button class="btn-secondary btn-small">Convert Now</button>
                </div>
            </div>

            <!-- Card 4: Failed -->
            <div style="background:var(--surface); border:1px solid rgba(255,99,105,0.4); border-radius:12px; padding:14px; display:flex; flex-direction:column; justify-content:space-between;">
                <div>
                    <div style="display:flex; justify-content:space-between; align-items:flex-start;">
                        <div style="display:flex; gap:10px; align-items:center;">
                            <div style="width:36px; height:36px; border-radius:8px; background:#4A5568; color:#fff; display:flex; align-items:center; justify-content:center; font-weight:700; font-size:15px;">DL</div>
                            <div>
                                <div style="font-size:13px; font-weight:600; color:var(--ink);">Legacy Downloader</div>
                                <div style="font-size:11px; color:var(--mute);">v0.9.1 • 320 KB • CRX</div>
                            </div>
                        </div>
                        <span class="pill error">✕ Failed</span>
                    </div>
                    <div style="margin-top:10px; font-size:11px; color:var(--accent-red-text); line-height:1.4;">
                        Error: Missing background script entry in manifest.json.
                    </div>
                </div>
                <div style="display:flex; justify-content:space-between; align-items:center; border-top:1px solid var(--hairline-soft); padding-top:8px; margin-top:8px;">
                    <button class="btn-secondary btn-small" style="color:var(--accent-red-text);">View Log</button>
                    <button class="btn-secondary btn-small">Retry</button>
                </div>
            </div>
        </div>
    </div>
    '''
    return build_window(content, mode, theme)

# 3. Screen 03: Inline Batch Queue
def render_screen_03(mode, theme):
    content = f'''
    <div style="display:flex; flex-direction:column; height:100%; gap:12px;">
        <!-- Top Batch Progress Header -->
        <div style="background:var(--surface); border:1px solid var(--hairline); border-radius:12px; padding:14px 18px;">
            <div style="display:flex; justify-content:space-between; align-items:center; margin-bottom:8px;">
                <div>
                    <h2 style="font-size:15px; font-weight:600; color:var(--ink);">
                        {"Smuggling Run: Batch of 4 Crates" if mode == "agent" else "Converting Batch: 4 Extensions"}
                    </h2>
                    <p style="font-size:11px; color:var(--mute); margin-top:2px;">
                        Processed 2 of 4 • Active: Dark Reader v4.9.77 • Elapsed: 00:04.2
                    </p>
                </div>
                <div style="display:flex; gap:8px;">
                    <button class="btn-secondary btn-small">Pause</button>
                    <button class="btn-secondary btn-small" style="color:var(--accent-red-text);">Cancel</button>
                </div>
            </div>
            <!-- Progress Bar -->
            <div style="height:8px; background:var(--surface-elevated); border-radius:4px; overflow:hidden; border:1px solid var(--hairline-soft);">
                <div style="height:100%; width:60%; background:var(--primary); border-radius:4px;"></div>
            </div>
        </div>

        <!-- Inline Queue Table Card -->
        <div style="flex:1; background:var(--surface); border:1px solid var(--hairline); border-radius:12px; overflow:hidden; display:flex; flex-direction:column;">
            <div style="padding:10px 14px; background:var(--surface-elevated); border-bottom:1px solid var(--hairline-soft); font-size:11px; font-weight:600; color:var(--mute); display:flex; justify-content:space-between;">
                <span>EXTENSION QUEUE ITEM</span>
                <span>STATUS / ACTION</span>
            </div>
            <div style="flex:1; overflow-y:auto; padding:6px 8px; display:flex; flex-direction:column; gap:4px;">
                <!-- Row 1 -->
                <div style="padding:8px 10px; border-radius:8px; display:flex; align-items:center; justify-content:space-between; background:var(--surface-card);">
                    <div style="display:flex; align-items:center; gap:10px;">
                        <span style="font-size:14px;">✓</span>
                        <div>
                            <div style="font-size:12px; font-weight:600; color:var(--ink);">uBlock Origin v1.56.0</div>
                            <div style="font-size:10px; color:var(--mute);">Converted in 1.4s • Ready in Safari</div>
                        </div>
                    </div>
                    <span class="pill healthy">✓ Converted</span>
                </div>

                <!-- Row 2: Converting -->
                <div style="padding:8px 10px; border-radius:8px; display:flex; align-items:center; justify-content:space-between; background:var(--surface); border:1px solid var(--primary);">
                    <div style="display:flex; align-items:center; gap:10px;">
                        <span style="font-size:14px; color:var(--primary);">⚙</span>
                        <div>
                            <div style="font-size:12px; font-weight:600; color:var(--ink);">Dark Reader v4.9.77</div>
                            <div style="font-size:10px; color:var(--primary);">Step 3/4: Creating Safari Extension bundle (68%)</div>
                        </div>
                    </div>
                    <span class="pill converting">Converting…</span>
                </div>

                <!-- Row 3: Pending -->
                <div style="padding:8px 10px; border-radius:8px; display:flex; align-items:center; justify-content:space-between; background:transparent;">
                    <div style="display:flex; align-items:center; gap:10px;">
                        <span style="font-size:14px; color:var(--ash);">⏳</span>
                        <div>
                            <div style="font-size:12px; font-weight:500; color:var(--body);">Bitwarden Vault v2024.3.0</div>
                            <div style="font-size:10px; color:var(--ash);">Waiting in queue (#1)</div>
                        </div>
                    </div>
                    <span class="pill pending">Queued</span>
                </div>

                <!-- Row 4: Failed -->
                <div style="padding:8px 10px; border-radius:8px; display:flex; align-items:center; justify-content:space-between; background:transparent;">
                    <div style="display:flex; align-items:center; gap:10px;">
                        <span style="font-size:14px; color:var(--accent-red-text);">✕</span>
                        <div>
                            <div style="font-size:12px; font-weight:500; color:var(--body);">Legacy Downloader v0.9.1</div>
                            <div style="font-size:10px; color:var(--accent-red-text);">Failed: Missing background service worker</div>
                        </div>
                    </div>
                    <button class="btn-secondary btn-small" style="color:var(--accent-red-text);">View Log</button>
                </div>
            </div>

            <!-- Inline Live Log Drawer -->
            <div style="height:110px; background:var(--surface-elevated); border-top:1px solid var(--hairline); padding:8px 12px; font-family:monospace; font-size:10px; color:var(--body); line-height:1.5; overflow:hidden;">
                <div style="color:var(--mute); font-weight:700; margin-bottom:4px; display:flex; justify-content:space-between;">
                    <span>LIVE LOG CONSOLE</span>
                    <span>DarkReader.xcodeproj</span>
                </div>
                <div style="color:var(--primary);">[engine] reading manifest.json (v3)... OK</div>
                <div>[engine] compiling content scripts: content/index.js (324 KB)</div>
                <div>[engine] generating Safari Web Extension native container... OK</div>
                <div style="color:var(--ink); font-weight:600;">[codesign] signing with Apple Development (Smith & Winter)... in progress</div>
            </div>
        </div>
    </div>
    '''
    return build_window(content, mode, theme)

# 4. Screen 04: Command Palette Overlay (⌘K)
def render_screen_04(mode, theme):
    base_window = render_screen_02(mode, theme)
    
    # Palette overlay HTML
    overlay = f'''
    <div style="position:absolute; top:0; left:0; right:0; bottom:0; background:var(--overlay-dim); backdrop-filter:blur(10px); display:flex; align-items:flex-start; justify-content:center; padding-top:70px; z-index:200;">
        <div style="width:620px; background:var(--surface); border:1px solid var(--hairline-strong); border-radius:14px; box-shadow:0 32px 80px rgba(0,0,0,0.6); overflow:hidden; display:flex; flex-direction:column;">
            <!-- Palette Search Header -->
            <div style="display:flex; align-items:center; gap:12px; padding:14px 18px; border-bottom:1px solid var(--hairline);">
                <span style="font-size:18px; color:var(--primary);">🔍</span>
                <input type="text" value="resign" style="flex:1; background:transparent; border:none; outline:none; font-size:16px; font-weight:500; color:var(--ink); font-family:inherit;" autofocus />
                <span style="font-size:10px; font-weight:700; color:var(--mute); background:var(--surface-elevated); padding:3px 8px; border-radius:6px; border:1px solid var(--hairline);">ESC</span>
            </div>

            <!-- Command List -->
            <div style="max-height:320px; overflow-y:auto; padding:8px;">
                <div style="padding:6px 12px; font-size:10px; font-weight:700; color:var(--mute); letter-spacing:0.8px;">ACTIONS</div>
                
                <!-- Selected Command -->
                <div style="display:flex; align-items:center; justify-content:space-between; padding:10px 14px; border-radius:8px; background:rgba(33,175,159,0.18); border:1px solid var(--primary); margin-bottom:4px;">
                    <div style="display:flex; align-items:center; gap:12px;">
                        <span style="font-size:16px; color:var(--primary);">⚡</span>
                        <div>
                            <div style="font-size:13px; font-weight:600; color:var(--ink);">{"Emergency Re-sign All Crates" if mode == "agent" else "Re-sign All Converted Extensions"}</div>
                            <div style="font-size:11px; color:var(--body);">Update expired ad-hoc signatures for all 4 installed extensions</div>
                        </div>
                    </div>
                    <span style="font-size:11px; font-weight:700; color:var(--primary); font-family:monospace; background:var(--surface); padding:3px 8px; border-radius:4px; border:1px solid var(--primary);">⇧⌘R</span>
                </div>

                <div style="display:flex; align-items:center; justify-content:space-between; padding:10px 14px; border-radius:8px; background:transparent; margin-bottom:4px;">
                    <div style="display:flex; align-items:center; gap:12px;">
                        <span style="font-size:16px; color:var(--mute);">🔑</span>
                        <div>
                            <div style="font-size:13px; font-weight:500; color:var(--ink);">Re-sign Single Extension…</div>
                            <div style="font-size:11px; color:var(--mute);">Select a specific extension to sign with current team</div>
                        </div>
                    </div>
                    <span style="font-size:11px; font-weight:600; color:var(--mute); font-family:monospace; background:var(--surface-elevated); padding:3px 8px; border-radius:4px;">⌥⌘R</span>
                </div>

                <div style="padding:6px 12px; font-size:10px; font-weight:700; color:var(--mute); letter-spacing:0.8px; margin-top:6px;">SETTINGS & PREFERENCES</div>

                <div style="display:flex; align-items:center; justify-content:space-between; padding:10px 14px; border-radius:8px; background:transparent; margin-bottom:4px;">
                    <div style="display:flex; align-items:center; gap:12px;">
                        <span style="font-size:16px; color:var(--mute);">⚙</span>
                        <div>
                            <div style="font-size:13px; font-weight:500; color:var(--ink);">Settings → Extensions & Signing</div>
                            <div style="font-size:11px; color:var(--mute);">Manage developer accounts, signing team and ad-hoc fallback</div>
                        </div>
                    </div>
                    <span style="font-size:11px; font-weight:600; color:var(--mute); font-family:monospace; background:var(--surface-elevated); padding:3px 8px; border-radius:4px;">⌘2</span>
                </div>

                <div style="display:flex; align-items:center; justify-content:space-between; padding:10px 14px; border-radius:8px; background:transparent; margin-bottom:4px;">
                    <div style="display:flex; align-items:center; gap:12px;">
                        <span style="font-size:16px; color:var(--mute);">🕶</span>
                        <div>
                            <div style="font-size:13px; font-weight:500; color:var(--ink);">Toggle Agent Mode (Covert Skin)</div>
                            <div style="font-size:11px; color:var(--mute);">Switch between Standard HIG and Agent D operative story</div>
                        </div>
                    </div>
                    <span style="font-size:11px; font-weight:600; color:var(--mute); font-family:monospace; background:var(--surface-elevated); padding:3px 8px; border-radius:4px;">⌃⌘A</span>
                </div>

                <div style="padding:6px 12px; font-size:10px; font-weight:700; color:var(--mute); letter-spacing:0.8px; margin-top:6px;">DIAGNOSTICS & SYSTEM</div>

                <div style="display:flex; align-items:center; justify-content:space-between; padding:10px 14px; border-radius:8px; background:transparent;">
                    <div style="display:flex; align-items:center; gap:12px;">
                        <span style="font-size:16px; color:var(--mute);">🩺</span>
                        <div>
                            <div style="font-size:13px; font-weight:500; color:var(--ink);">Run Health Check Monitor</div>
                            <div style="font-size:11px; color:var(--mute);">Scan installed extensions for expired signatures or missing bundles</div>
                        </div>
                    </div>
                    <span style="font-size:11px; font-weight:600; color:var(--mute); font-family:monospace; background:var(--surface-elevated); padding:3px 8px; border-radius:4px;">⌘H</span>
                </div>
            </div>

            <!-- Footer -->
            <div style="padding:10px 16px; background:var(--surface-elevated); border-top:1px solid var(--hairline); display:flex; justify-content:space-between; align-items:center; font-size:11px; color:var(--mute);">
                <div style="display:flex; gap:12px;">
                    <span>↑↓ Navigate</span>
                    <span>⏎ Execute</span>
                    <span>ESC Dismiss</span>
                </div>
                <span>5 commands matching "resign"</span>
            </div>
        </div>
    </div>
    '''
    # Insert overlay before </div></body>
    idx = base_window.rfind('</div>\n</body>')
    if idx == -1:
        idx = base_window.rfind('</div></body>')
    return base_window[:idx] + overlay + base_window[idx:]

# 5. Screen 05: Delivered Success
def render_screen_05(mode, theme):
    agent_stamp = '''
    <div style="position:absolute; right:24px; top:20px; z-index:10;">
        <div class="stamp">CLASSIFIED / TUYỆT MẬT</div>
    </div>
    ''' if mode == "agent" else ''

    hero_title = "Crates Delivered Past the Checkpoint" if mode == "agent" else "Batch Conversion Complete"
    hero_subtitle = "3 crates cleared customs and reached Safari Operation Base. 1 crate flagged." if mode == "agent" else "3 extensions successfully converted into native Safari Web Extensions. 1 item skipped."

    content = f'''
    <div style="flex:1; border: 1px solid var(--hairline); border-radius: 14px; background: var(--surface); display:flex; flex-direction:column; padding: 24px; position:relative; overflow:hidden; justify-content:space-between;">
        {agent_stamp}
        <div>
            <!-- Hero Icon -->
            <div style="display:flex; align-items:center; gap:16px; margin-bottom:18px;">
                <div style="width:54px; height:54px; border-radius:50%; background:rgba(48,209,88,0.15); border:2px solid var(--accent-green); display:flex; align-items:center; justify-content:center; font-size:26px; color:var(--accent-green-text);">
                    ✓
                </div>
                <div>
                    <h2 style="font-size:18px; font-weight:600; color:var(--ink);">{hero_title}</h2>
                    <p style="font-size:12px; color:var(--mute); margin-top:2px;">{hero_subtitle}</p>
                </div>
            </div>

            <!-- Delivered Items List -->
            <div style="background:var(--surface-elevated); border:1px solid var(--hairline-soft); border-radius:10px; padding:12px; display:flex; flex-direction:column; gap:8px;">
                <div style="display:flex; justify-content:space-between; align-items:center; font-size:12px; padding:4px 6px;">
                    <span style="font-weight:600; color:var(--ink);">✓ uBlock Origin (com.smithwinter.ublock)</span>
                    <span class="pill healthy">Ready in Safari</span>
                </div>
                <div style="display:flex; justify-content:space-between; align-items:center; font-size:12px; padding:4px 6px; border-top:1px solid var(--hairline-soft);">
                    <span style="font-weight:600; color:var(--ink);">✓ Dark Reader (com.smithwinter.darkreader)</span>
                    <span class="pill healthy">Ready in Safari</span>
                </div>
                <div style="display:flex; justify-content:space-between; align-items:center; font-size:12px; padding:4px 6px; border-top:1px solid var(--hairline-soft);">
                    <span style="font-weight:600; color:var(--ink);">✓ Bitwarden Vault (com.smithwinter.bitwarden)</span>
                    <span class="pill healthy">Ready in Safari</span>
                </div>
            </div>

            <!-- Instructions Notice -->
            <div style="margin-top:14px; background:rgba(33,175,159,0.08); border:1px solid var(--primary); border-radius:8px; padding:10px 14px; font-size:11px; color:var(--ink); line-height:1.4;">
                <span style="font-weight:700; color:var(--primary);">Safari Setup:</span>
                {"To deploy these crates, open Safari Settings → Extensions, enable them, and turn on Developer unsigned extensions if on ad-hoc." if mode == "agent" else "Open Safari Settings → Extensions, check the box next to each extension to activate it."}
            </div>
        </div>

        <!-- Action Row -->
        <div style="display:flex; justify-content:space-between; align-items:center; border-top:1px solid var(--hairline-soft); padding-top:14px; margin-top:16px;">
            <div style="display:flex; gap:10px;">
                <button class="btn-primary">
                    <span>🧭</span>
                    <span>{"Deploy into Safari Zone" if mode == "agent" else "Open Safari Extensions Settings…"}</span>
                </button>
                <button class="btn-secondary">
                    <span>📂</span>
                    <span>Reveal in Finder</span>
                </button>
            </div>
            <button class="btn-secondary">
                <span>+ Start New Batch</span>
            </button>
        </div>
    </div>
    '''
    return build_window(content, mode, theme)

# 6. Screen 06: Workspace Grid Min-Size (760x600)
def render_screen_06(mode, theme):
    title = "Smuggling crate 2 of 4" if mode == "agent" else "Converting 2 of 4"
    subtitle = "1 cleared • 1 in transit • 2 waiting" if mode == "agent" else "1 done • 1 converting • 2 waiting"
    content = f'''
    <div style="flex:1; min-height:0; background:var(--surface); border:1px solid var(--hairline); border-radius:14px; padding:16px; display:flex; flex-direction:column; gap:12px; overflow:hidden;">
        <!-- WorkspaceGrid Header (WorkspaceGrid.swift:36-61) -->
        <div style="display:flex; justify-content:space-between; align-items:flex-start; gap:10px; flex-shrink:0;">
            <div style="min-width:0;">
                <div style="font-size:15px; font-weight:600; color:var(--ink); letter-spacing:-0.1px;">{title}</div>
                <div style="font-size:11px; color:var(--mute); margin-top:2px;">{subtitle}</div>
            </div>
            <button class="btn-secondary btn-small" style="flex-shrink:0;">Cancel</button>
        </div>

        <!-- Linear Batch Progress (WorkspaceGrid.swift:65-72) -->
        <div style="height:6px; background:var(--surface-elevated); border-radius:3px; overflow:hidden; flex-shrink:0;">
            <div style="height:100%; width:35%; background:var(--primary); border-radius:3px;"></div>
        </div>

        <!-- Adaptive LazyVGrid (minCardWidth 220pt -> 1 column at 760x600) -->
        <div style="flex:1; min-height:0; position:relative; padding-right:8px; display:flex; flex-direction:column; gap:10px; overflow:hidden;">
            <!-- Subtle macOS scroll indicator -->
            <div style="position:absolute; right:0; top:4px; width:4px; height:148px; border-radius:2px; background:var(--hairline-strong); opacity:0.65;"></div>

            <!-- Card 1: Done -->
            <div style="background:var(--surface-elevated); border:1px solid var(--hairline); border-radius:10px; padding:12px; min-height:84px; display:flex; flex-direction:column; justify-content:space-between; flex-shrink:0;">
                <div style="display:flex; justify-content:space-between; align-items:flex-start; gap:8px;">
                    <div style="display:flex; gap:10px; align-items:center; min-width:0;">
                        <div style="width:32px; height:32px; border-radius:7px; background:#E5484D; color:#fff; display:flex; align-items:center; justify-content:center; font-weight:700; font-size:13px; flex-shrink:0;">uB</div>
                        <div style="font-size:13px; font-weight:600; color:var(--ink); white-space:nowrap; overflow:hidden; text-overflow:ellipsis;">uBlock Origin</div>
                    </div>
                    <span class="pill healthy" style="flex-shrink:0;">✓ Done</span>
                </div>
                <div style="font-size:11px; color:var(--mute);">Ready in Safari • Ad-hoc signed</div>
            </div>

            <!-- Card 2: Converting (Active) -->
            <div style="background:var(--surface-elevated); border:1.5px solid var(--primary); border-radius:10px; padding:12px; min-height:106px; display:flex; flex-direction:column; justify-content:space-between; gap:8px; box-shadow:0 4px 14px rgba(33,175,159,0.14); flex-shrink:0;">
                <div style="display:flex; justify-content:space-between; align-items:flex-start; gap:8px;">
                    <div style="display:flex; gap:10px; align-items:center; min-width:0;">
                        <div style="width:32px; height:32px; border-radius:7px; background:#3B3838; color:#fff; display:flex; align-items:center; justify-content:center; font-weight:700; font-size:13px; flex-shrink:0;">DR</div>
                        <div style="font-size:13px; font-weight:600; color:var(--ink); white-space:nowrap; overflow:hidden; text-overflow:ellipsis;">Dark Reader</div>
                    </div>
                    <span class="pill converting" style="flex-shrink:0;">⚙ Converting</span>
                </div>
                <div style="font-size:11px; color:var(--body); line-height:1.35;">Step 3/4: Creating Safari App Extension wrapper…</div>
                <div style="display:flex; align-items:center; gap:8px;">
                    <div style="flex:1; height:5px; background:var(--surface-card); border-radius:3px; overflow:hidden;">
                        <div style="height:100%; width:68%; background:var(--primary); border-radius:3px;"></div>
                    </div>
                    <span style="font-size:10px; font-weight:600; color:var(--mute); font-variant-numeric:tabular-nums;">68%</span>
                </div>
            </div>

            <!-- Card 3: Pending -->
            <div style="background:var(--surface-elevated); border:1px solid var(--hairline); border-radius:10px; padding:12px; min-height:84px; display:flex; flex-direction:column; justify-content:space-between; flex-shrink:0;">
                <div style="display:flex; justify-content:space-between; align-items:flex-start; gap:8px;">
                    <div style="display:flex; gap:10px; align-items:center; min-width:0;">
                        <div style="width:32px; height:32px; border-radius:7px; background:#175DDC; color:#fff; display:flex; align-items:center; justify-content:center; font-weight:700; font-size:13px; flex-shrink:0;">BW</div>
                        <div style="font-size:13px; font-weight:600; color:var(--body); white-space:nowrap; overflow:hidden; text-overflow:ellipsis;">Bitwarden Vault</div>
                    </div>
                    <span class="pill pending" style="flex-shrink:0;">Queued</span>
                </div>
                <div style="font-size:11px; color:var(--mute);">3 of 4 in queue</div>
            </div>

            <!-- Card 4: Failed (partially visible in scroll container) -->
            <div style="background:var(--surface-elevated); border:1px solid rgba(255,99,105,0.42); border-radius:10px; padding:12px; min-height:84px; display:flex; flex-direction:column; justify-content:space-between; flex-shrink:0;">
                <div style="display:flex; justify-content:space-between; align-items:flex-start; gap:8px;">
                    <div style="display:flex; gap:10px; align-items:center; min-width:0;">
                        <div style="width:32px; height:32px; border-radius:7px; background:#4A5568; color:#fff; display:flex; align-items:center; justify-content:center; font-weight:700; font-size:13px; flex-shrink:0;">DL</div>
                        <div style="font-size:13px; font-weight:600; color:var(--ink); white-space:nowrap; overflow:hidden; text-overflow:ellipsis;">Legacy Downloader</div>
                    </div>
                    <span class="pill error" style="flex-shrink:0;">✕ Failed</span>
                </div>
                <div style="font-size:11px; color:var(--accent-red-text);">Missing background script entry in manifest.json</div>
            </div>
        </div>
    </div>
    '''
    return build_window(content, mode, theme, minsize=True)

# 7. Screen 07: Inline Queue Min-Size (760x600)
def render_screen_07(mode, theme):
    title = "Smuggling run complete" if mode == "agent" else "Batch complete"
    subtitle = "2 cleared customs, 1 flagged. Enable them in Safari Settings." if mode == "agent" else "2 delivered, 1 failed. Turn them on in Safari Settings."
    primary_cta = "Deploy into Safari Zone" if mode == "agent" else "Open Safari Settings…"
    content = f'''
    <div style="flex:1; min-height:0; background:var(--surface); border:1px solid var(--hairline); border-radius:14px; padding:16px; display:flex; flex-direction:column; gap:12px; overflow:hidden;">
        <!-- Header (ConversionQueueView.swift:21-31) -->
        <div style="flex-shrink:0;">
            <div style="font-size:15px; font-weight:600; color:var(--ink);">{title}</div>
            <div style="font-size:11px; color:var(--mute); margin-top:2px; line-height:1.35;">{subtitle}</div>
        </div>

        <!-- Scrollable Rows Well (ConversionQueueView.swift:72-85) -->
        <div style="flex:1; min-height:0; background:var(--canvas); border:1px solid var(--hairline); border-radius:10px; padding:8px; display:flex; flex-direction:column; gap:6px; overflow:hidden;">
            <!-- Row 1: Done -->
            <div style="padding:8px 10px; border-radius:7px; background:var(--surface-elevated); display:flex; align-items:center; justify-content:space-between; gap:8px;">
                <div style="display:flex; align-items:center; gap:8px; min-width:0;">
                    <div style="width:24px; height:24px; border-radius:6px; background:#E5484D; color:#fff; display:flex; align-items:center; justify-content:center; font-weight:700; font-size:10px; flex-shrink:0;">uB</div>
                    <span style="font-size:12px; font-weight:500; color:var(--ink); white-space:nowrap; overflow:hidden; text-overflow:ellipsis;">uBlock Origin</span>
                </div>
                <span style="font-size:11px; font-weight:600; color:var(--accent-green-text); flex-shrink:0;">✓ Done</span>
            </div>

            <!-- Row 2: Done -->
            <div style="padding:8px 10px; border-radius:7px; background:var(--surface-elevated); display:flex; align-items:center; justify-content:space-between; gap:8px;">
                <div style="display:flex; align-items:center; gap:8px; min-width:0;">
                    <div style="width:24px; height:24px; border-radius:6px; background:#3B3838; color:#fff; display:flex; align-items:center; justify-content:center; font-weight:700; font-size:10px; flex-shrink:0;">DR</div>
                    <span style="font-size:12px; font-weight:500; color:var(--ink); white-space:nowrap; overflow:hidden; text-overflow:ellipsis;">Dark Reader</span>
                </div>
                <span style="font-size:11px; font-weight:600; color:var(--accent-green-text); flex-shrink:0;">✓ Done</span>
            </div>

            <!-- Row 3: Failed with Show Log -->
            <div style="padding:8px 10px; border-radius:7px; background:var(--surface-elevated); display:flex; align-items:center; justify-content:space-between; gap:8px;">
                <div style="display:flex; align-items:center; gap:8px; min-width:0;">
                    <div style="width:24px; height:24px; border-radius:6px; background:#4A5568; color:#fff; display:flex; align-items:center; justify-content:center; font-weight:700; font-size:10px; flex-shrink:0;">DL</div>
                    <span style="font-size:12px; font-weight:500; color:var(--ink); white-space:nowrap; overflow:hidden; text-overflow:ellipsis;">Legacy Downloader</span>
                </div>
                <div style="display:flex; align-items:center; gap:8px; flex-shrink:0;">
                    <span style="font-size:10px; color:var(--accent-red-text); max-width:110px; text-align:right; line-height:1.2;">Missing manifest entry</span>
                    <span style="font-size:10px; font-weight:600; color:var(--primary); white-space:nowrap;">Show Log</span>
                </div>
            </div>

            <!-- Row 4: Skipped -->
            <div style="padding:8px 10px; border-radius:7px; background:var(--surface-elevated); display:flex; align-items:center; justify-content:space-between; gap:8px;">
                <div style="display:flex; align-items:center; gap:8px; min-width:0;">
                    <div style="width:24px; height:24px; border-radius:6px; background:#68686E; color:#fff; display:flex; align-items:center; justify-content:center; font-weight:700; font-size:10px; flex-shrink:0;">OH</div>
                    <span style="font-size:12px; font-weight:500; color:var(--body); white-space:nowrap; overflow:hidden; text-overflow:ellipsis;">Old Helper</span>
                </div>
                <span style="font-size:11px; color:var(--mute); flex-shrink:0;">Cancelled</span>
            </div>
        </div>

        <!-- ViewThatFits Stacked Footer at Min-Size (ConversionQueueView.swift:195-215) -->
        <div style="display:flex; flex-direction:column; gap:8px; flex-shrink:0;">
            <button class="btn-primary" style="width:100%; justify-content:center; padding:7px 14px; font-size:12px;">{primary_cta}</button>
            <div style="display:flex; gap:8px;">
                <button class="btn-secondary" style="flex:1; justify-content:center; padding:6px 12px; font-size:12px;">Retry Failed</button>
                <button class="btn-secondary" style="flex:1; justify-content:center; padding:6px 12px; font-size:12px;">Close</button>
            </div>
        </div>
    </div>
    '''
    return build_window(content, mode, theme, minsize=True)

# 8. Master Review Board
def render_review_board():
    # Master review board HTML that showcases all key screens in an elegant layout
    return '''<!DOCTYPE html>
<html>
<head>
<meta charset="utf-8">
<style>
:root {
    --canvas: #121316;
    --surface: #1E2024;
    --surface-card: #272A30;
    --hairline: rgba(255, 255, 255, 0.14);
    --ink: #F5F5F7;
    --mute: #9FA2AC;
    --primary: #21AF9F;
    --accent-green: #30D158;
    --accent-yellow: #FFC53D;
    --accent-red: #FF6369;
}
* { box-sizing: border-box; margin: 0; padding: 0; }
body {
    background: var(--canvas);
    color: var(--ink);
    font-family: -apple-system, BlinkMacSystemFont, "SF Pro Display", "SF Pro Text", system-ui, sans-serif;
    padding: 32px;
    -webkit-font-smoothing: antialiased;
}
.header-board {
    margin-bottom: 28px;
    border-bottom: 1px solid var(--hairline);
    padding-bottom: 20px;
    display: flex;
    justify-content: space-between;
    align-items: flex-end;
}
.header-board h1 {
    font-size: 26px;
    font-weight: 700;
    letter-spacing: -0.3px;
    color: var(--ink);
}
.header-board p {
    font-size: 13px;
    color: var(--mute);
    margin-top: 4px;
}
.review-grid {
    display: grid;
    grid-template-columns: repeat(2, 1fr);
    gap: 24px;
}
.screen-card {
    background: var(--surface);
    border: 1px solid var(--hairline);
    border-radius: 14px;
    overflow: hidden;
    box-shadow: 0 16px 36px rgba(0,0,0,0.4);
    display: flex;
    flex-direction: column;
}
.screen-card-header {
    padding: 12px 18px;
    background: var(--surface-card);
    border-bottom: 1px solid var(--hairline);
    display: flex;
    justify-content: space-between;
    align-items: center;
}
.screen-title {
    font-size: 13px;
    font-weight: 600;
    color: var(--ink);
}
.screen-tag {
    font-size: 10px;
    font-weight: 700;
    padding: 2px 8px;
    border-radius: 999px;
    text-transform: uppercase;
}
.tag-standard { background: rgba(255,255,255,0.1); color: #fff; }
.tag-agent { background: rgba(44,213,196,0.15); color: var(--primary); border: 1px solid var(--primary); }
.screen-frame {
    height: 480px;
    overflow: hidden;
    position: relative;
    background: #000;
}
.screen-frame iframe {
    width: 1000px;
    height: 700px;
    transform: scale(0.68);
    transform-origin: top left;
    border: none;
    pointer-events: none;
}
.screen-frame.minsize-frame {
    display: flex;
    align-items: center;
    justify-content: center;
}
.screen-frame.minsize-frame iframe {
    width: 800px;
    height: 640px;
    transform: scale(0.74);
    transform-origin: center center;
    flex-shrink: 0;
}
.screen-footer {
    padding: 10px 16px;
    font-size: 11px;
    color: var(--mute);
    border-top: 1px solid var(--hairline);
    background: var(--surface);
    display: flex;
    justify-content: space-between;
}
.spec-box {
    margin-top: 28px;
    background: var(--surface);
    border: 1px solid var(--hairline);
    border-radius: 12px;
    padding: 20px;
    font-size: 12px;
    line-height: 1.6;
}
.spec-box h3 {
    font-size: 14px;
    color: var(--primary);
    margin-bottom: 8px;
}
</style>
</head>
<body>

<div class="header-board">
    <div>
        <h1>Vibeduck 3.0 — Master Design Review Board</h1>
        <p>Multi-Drop Workspace Grid, Inline Batch Queue & Command Palette (⌘K) — Standard vs. Agent Mode Visual Verification</p>
    </div>
    <div style="text-align:right;">
        <span style="font-size:12px; font-weight:700; color:var(--primary); background:rgba(33,175,159,0.15); padding:4px 12px; border-radius:6px; border:1px solid var(--primary);">VERSION 3.0.0 MOCKUPS</span>
    </div>
</div>

<div class="review-grid">
    <!-- Card 1: Multi-Drop Idle Standard Light -->
    <div class="screen-card">
        <div class="screen-card-header">
            <span class="screen-title">01. Multi-Drop Idle Workspace (Standard Light)</span>
            <span class="screen-tag tag-standard">Standard • Light</span>
        </div>
        <div class="screen-frame">
            <iframe src="mockups/01-workspace-idle-standard-light.html"></iframe>
        </div>
        <div class="screen-footer">
            <span>Empty state multi-file drop area with Finder drag hint</span>
            <span>File: 01-workspace-idle-standard-light.png</span>
        </div>
    </div>

    <!-- Card 2: Multi-Drop Idle Agent Dark -->
    <div class="screen-card">
        <div class="screen-card-header">
            <span class="screen-title">01. Multi-Drop Idle Workspace (Agent Dark)</span>
            <span class="screen-tag tag-agent">Agent D • Dark</span>
        </div>
        <div class="screen-frame">
            <iframe src="mockups/01-workspace-idle-agent-dark.html"></iframe>
        </div>
        <div class="screen-footer">
            <span>Smuggle route row + tactical shipping crate drop card</span>
            <span>File: 01-workspace-idle-agent-dark.png</span>
        </div>
    </div>

    <!-- Card 3: Workspace Grid Standard Dark -->
    <div class="screen-card">
        <div class="screen-card-header">
            <span class="screen-title">02. Multi-Card Workspace Grid (Standard Dark)</span>
            <span class="screen-tag tag-standard">Standard • Dark</span>
        </div>
        <div class="screen-frame">
            <iframe src="mockups/02-workspace-grid-standard-dark.html"></iframe>
        </div>
        <div class="screen-footer">
            <span>4-card grid showing pending / converting / done / failed states</span>
            <span>File: 02-workspace-grid-standard-dark.png</span>
        </div>
    </div>

    <!-- Card 4: Workspace Grid Agent Dark -->
    <div class="screen-card">
        <div class="screen-card-header">
            <span class="screen-title">02. Multi-Card Workspace Grid (Agent Dark)</span>
            <span class="screen-tag tag-agent">Agent D • Dark</span>
        </div>
        <div class="screen-frame">
            <iframe src="mockups/02-workspace-grid-agent-dark.html"></iframe>
        </div>
        <div class="screen-footer">
            <span>Crate status matrix with batch actions and route monitoring</span>
            <span>File: 02-workspace-grid-agent-dark.png</span>
        </div>
    </div>

    <!-- Card 5: Inline Batch Queue Standard Light -->
    <div class="screen-card">
        <div class="screen-card-header">
            <span class="screen-title">03. Inline Conversion Queue (Standard Light)</span>
            <span class="screen-tag tag-standard">Standard • Light</span>
        </div>
        <div class="screen-frame">
            <iframe src="mockups/03-inline-queue-standard-light.html"></iframe>
        </div>
        <div class="screen-footer">
            <span>Integrated inline batch queue replacing old modal sheet</span>
            <span>File: 03-inline-queue-standard-light.png</span>
        </div>
    </div>

    <!-- Card 6: Inline Batch Queue Agent Dark -->
    <div class="screen-card">
        <div class="screen-card-header">
            <span class="screen-title">03. Inline Conversion Queue (Agent Dark)</span>
            <span class="screen-tag tag-agent">Agent D • Dark</span>
        </div>
        <div class="screen-frame">
            <iframe src="mockups/03-inline-queue-agent-dark.html"></iframe>
        </div>
        <div class="screen-footer">
            <span>Smuggling run queue with live console drawer</span>
            <span>File: 03-inline-queue-agent-dark.png</span>
        </div>
    </div>

    <!-- Card 7: Command Palette Standard Dark -->
    <div class="screen-card">
        <div class="screen-card-header">
            <span class="screen-title">04. Command Palette Overlay ⌘K (Standard Dark)</span>
            <span class="screen-tag tag-standard">Standard • Dark</span>
        </div>
        <div class="screen-frame">
            <iframe src="mockups/04-command-palette-standard-dark.html"></iframe>
        </div>
        <div class="screen-footer">
            <span>Raycast-style floating palette with keyboard shortcut triggers</span>
            <span>File: 04-command-palette-standard-dark.png</span>
        </div>
    </div>

    <!-- Card 8: Command Palette Agent Dark -->
    <div class="screen-card">
        <div class="screen-card-header">
            <span class="screen-title">04. Command Palette Overlay ⌘K (Agent Dark)</span>
            <span class="screen-tag tag-agent">Agent D • Dark</span>
        </div>
        <div class="screen-frame">
            <iframe src="mockups/04-command-palette-agent-dark.html"></iframe>
        </div>
        <div class="screen-footer">
            <span>Operative commands, filtered query "resign", tactical styling</span>
            <span>File: 04-command-palette-agent-dark.png</span>
        </div>
    </div>

    <!-- Card 9: Delivered Success Standard Light -->
    <div class="screen-card">
        <div class="screen-card-header">
            <span class="screen-title">05. Delivered Success Screen (Standard Light)</span>
            <span class="screen-tag tag-standard">Standard • Light</span>
        </div>
        <div class="screen-frame">
            <iframe src="mockups/05-delivered-success-standard-light.html"></iframe>
        </div>
        <div class="screen-footer">
            <span>Clean HIG completion banner with 1-click Safari settings activation</span>
            <span>File: 05-delivered-success-standard-light.png</span>
        </div>
    </div>

    <!-- Card 10: Delivered Success Agent Dark -->
    <div class="screen-card">
        <div class="screen-card-header">
            <span class="screen-title">05. Delivered Success Screen (Agent Dark)</span>
            <span class="screen-tag tag-agent">Agent D • Dark</span>
        </div>
        <div class="screen-frame">
            <iframe src="mockups/05-delivered-success-agent-dark.html"></iframe>
        </div>
        <div class="screen-footer">
            <span>Rubber stamp CLASSIFIED / TUYỆT MẬT at -12° and delivery manifest</span>
            <span>File: 05-delivered-success-agent-dark.png</span>
        </div>
    </div>

    <!-- Card 11: Workspace Grid Min-Size Standard Light -->
    <div class="screen-card">
        <div class="screen-card-header">
            <span class="screen-title">06. Workspace Grid Min-Size 760×600 (Standard Light)</span>
            <span class="screen-tag tag-standard">Standard • Light</span>
        </div>
        <div class="screen-frame minsize-frame">
            <iframe src="mockups/06-workspace-grid-minsize-standard-light.html"></iframe>
        </div>
        <div class="screen-footer">
            <span>1-column adaptive grid (minCardWidth 220pt) at 760×600 with 300pt sidebar</span>
            <span>File: 06-workspace-grid-minsize-standard-light.png</span>
        </div>
    </div>

    <!-- Card 12: Workspace Grid Min-Size Agent Dark -->
    <div class="screen-card">
        <div class="screen-card-header">
            <span class="screen-title">06. Workspace Grid Min-Size 760×600 (Agent Dark)</span>
            <span class="screen-tag tag-agent">Agent D • Dark</span>
        </div>
        <div class="screen-frame minsize-frame">
            <iframe src="mockups/06-workspace-grid-minsize-agent-dark.html"></iframe>
        </div>
        <div class="screen-footer">
            <span>Route row + 1-column scrollable crate grid at minimum window size</span>
            <span>File: 06-workspace-grid-minsize-agent-dark.png</span>
        </div>
    </div>

    <!-- Card 13: Inline Queue Min-Size Standard Light -->
    <div class="screen-card">
        <div class="screen-card-header">
            <span class="screen-title">07. Inline Queue Min-Size 760×600 (Standard Light)</span>
            <span class="screen-tag tag-standard">Standard • Light</span>
        </div>
        <div class="screen-frame minsize-frame">
            <iframe src="mockups/07-inline-queue-minsize-standard-light.html"></iframe>
        </div>
        <div class="screen-footer">
            <span>Shrinking rows well + ViewThatFits stacked footer actions at 760×600</span>
            <span>File: 07-inline-queue-minsize-standard-light.png</span>
        </div>
    </div>

    <!-- Card 14: Inline Queue Min-Size Agent Dark -->
    <div class="screen-card">
        <div class="screen-card-header">
            <span class="screen-title">07. Inline Queue Min-Size 760×600 (Agent Dark)</span>
            <span class="screen-tag tag-agent">Agent D • Dark</span>
        </div>
        <div class="screen-frame minsize-frame">
            <iframe src="mockups/07-inline-queue-minsize-agent-dark.html"></iframe>
        </div>
        <div class="screen-footer">
            <span>Finished smuggling summary + stacked action footer at 760×600</span>
            <span>File: 07-inline-queue-minsize-agent-dark.png</span>
        </div>
    </div>
</div>

<div class="spec-box">
    <h3>Design System Compliance & Architecture Notes</h3>
    <p>• <strong>Two UIs over One Layout:</strong> Standard Mode and Agent Mode share identical geometry (1000×700pt baseline), ensuring zero layout shift when switching modes.</p>
    <p>• <strong>Palette Adherence:</strong> Brand Teal (#2CD5C4 → #16A094 → #0C625B) applied consistently as interactive accent over neutral Charcoal (#1A1A1C) in dark and Apple Grey (#F5F5F7) in light.</p>
    <p>• <strong>Modal Sheet Elimination:</strong> Batch queue is now fully inline in the main window column, preserving user context and sidebar visibility during batch operations.</p>
    <p>• <strong>Clean-Room Status:</strong> 100% clean-room native implementation; zero competitor identifiers or assets.</p>
</div>

</body>
</html>
'''

def main():
    screens = [
        ("01-workspace-idle", render_screen_01, 1040, 740),
        ("02-workspace-grid", render_screen_02, 1040, 740),
        ("03-inline-queue", render_screen_03, 1040, 740),
        ("04-command-palette", render_screen_04, 1040, 740),
        ("05-delivered-success", render_screen_05, 1040, 740),
        ("06-workspace-grid-minsize", render_screen_06, 800, 640),
        ("07-inline-queue-minsize", render_screen_07, 800, 640),
    ]

    variants = [
        ("standard", "light"),
        ("standard", "dark"),
        ("agent", "dark"),
        ("agent", "light"),
    ]

    render_tasks = []

    for prefix, render_fn, width, height in screens:
        for mode, theme in variants:
            filename = f"{prefix}-{mode}-{theme}.html"
            html_path = os.path.join(MOCKUPS_DIR, filename)
            png_name = f"{prefix}-{mode}-{theme}.png"
            png_path = os.path.join(BASE_DIR, png_name)

            html_content = render_fn(mode, theme)
            with open(html_path, "w", encoding="utf-8") as f:
                f.write(html_content)

            render_tasks.append({
                "htmlPath": html_path,
                "outPath": png_path,
                "width": width,
                "height": height
            })

    # Master Review Board
    review_html_path = os.path.join(BASE_DIR, "review.html")
    review_png_path = os.path.join(BASE_DIR, "review.png")
    with open(review_html_path, "w", encoding="utf-8") as f:
        f.write(render_review_board())

    render_tasks.append({
        "htmlPath": review_html_path,
        "outPath": review_png_path,
        "width": 1600,
        "height": 4380
    })

    tasks_json_path = os.path.join(BASE_DIR, "tasks.json")
    with open(tasks_json_path, "w", encoding="utf-8") as f:
        json.dump(render_tasks, f, indent=2)

    print(f"Generated {len(render_tasks)} HTML mockups and written tasks.json")

if __name__ == "__main__":
    main()
