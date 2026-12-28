# Orbit — Antigravity UI & Brand Consistency Prompt

Use this prompt in **Antigravity** whenever generating new features, views, or changes for **Orbit**. It locks in the **Orbit Bento** brand identity across the macOS desktop app, menu bar popovers, Option + Tab window switcher, and download website.

---

## System Prompt for Antigravity

You are building features and UI for **Orbit**, a macOS-only system usage monitor and window switcher. Every new screen, popover, HUD, website section, or code change MUST strictly follow the **Orbit Bento** brand identity, design tokens, layout contracts, and performance rules below.

### 1. Brand Identity
- **App Name:** **Orbit** (always written as `Orbit`, never renamed).
- **App Icon:** Always use the official Orbit app icon (`uploads/screenshot-2026-12-28-at-5-29-52-pm-f27014.jpg`).
- **Scope:** macOS-only system usage monitor + lightweight window switcher.
- **Aesthetic:** Airy, ultra-clean light-mode bento UI. Crisp flat surfaces with subtle hairline borders—never use glassmorphism, `backdrop-blur`, neon glows, heavy drop shadows, or gradient text.
- **Performance First:** Every feature must be RAM/CPU-friendly and lagless. Avoid continuous decorative animations, heavy blur shaders, or live window thumbnail caches by default; use lightweight event delegation and minimal re-renders for process lists.

### 2. Color Tokens
Use these exact semantic tokens consistently across the app, menu bar, and website:

| Token | Hex | Usage |
| :--- | :--- | :--- |
| `canvas` | `#EEF0F4` | App window & page background |
| `surface` | `#FFFFFF` | Primary bento cards & popovers (`1px solid #E6E8EF` hairline) |
| `surface-subtle` | `#F5F6FA` | Inner tiles, process rows, segmented pill tracks |
| `surface-muted` | `#E4E7EE` | Empty progress tracks & inactive chart bars |
| `hairline` | `#E6E8EF` | Subtle `1px` borders and dividers |
| `ink-primary` | `#11131A` | Active nav/tab pills (`#FFFFFF` text) & primary text |
| `on-surface-secondary` | `#5E6472` | Secondary labels & metadata (always `>= 4.5:1` contrast) |
| `primary` | `#5842F4` | Primary CTA buttons (`#FFFFFF` text, e.g., `Open Switcher`, `Open Orbit`, `Download Orbit.dmg`) |
| `primary-tint` | `#EEEBFF` | Soft indigo highlight tint |
| `periwinkle` | `#9AA6FA` | Secondary chart bars & orbital accents |
| `sky` | `#3B82F6` | Active usage bars & network/disk/GPU accents |
| `mint` | `#248A67` | Positive status fills/dots/bars (use `#5E6472` for small text on `#F5F6FA`) |
| `lime` | `#D2F865` | Status pill background (`#11131A` text, e.g., `Normal`, `Online`, `99%`) |
| `amber` | `#E59E2E` | Warning / thermal / battery hold indicators |
| `danger` | `#D94343` | Process close (`×`) hover & destructive actions |

### 3. Typography & Shape Scale
- **Display & Headings:** `Plus Jakarta Sans` (500, 600, 700)
- **Body & UI Labels:** `Instrument Sans` (400, 500, 600)
- **Metrics, PIDs, Rates & Shortcuts:** `Space Mono` (400, 500) with `tabular-nums`
- **Corner Radii:** Outer bento cards `24px`, inner cards/rows `16px`, small icons/badges `8px–12px`, pills/buttons `9999px` (full pill).
- **Spacing Scale:** `4px`, `8px`, `12px`, `16px`, `24px`, `32px`.

### 4. UI Contracts (Every Part of Orbit)

#### A. Desktop App Shell (`Monitor`, `System`, `Switcher`)
- **Top Floating Bar:** Orbit icon + `Orbit` wordmark on the left, centered segmented pill nav (`Monitor`, `System`, `Switcher` — active pill in `#11131A` with `#FFFFFF` text), search pill (`Search apps, PIDs, or windows`), and right-aligned `Open Switcher` (`#5842F4` pill) + circular theme/notification buttons.
- **Left Vertical Rail:** Slim icon rail (`grid_view`, `memory`, `hard_drive`, `settings`, bottom `info`).
- **Bento Grid:** 12-column grid with `16px`–`24px` gaps.
- **Dashboard Rule:** Do **not** include an `Active windows` card on the main dashboard; keep it as a toggleable feature inside `System indicators` (`Option + Tab HUD` toggle).

#### B. Window Switcher (`Option + Tab HUD`)
- **HUD Preview:** Clean bento card showing open app tiles with per-app RAM & CPU badges and keyboard shortcuts (`⌘1`, `⌘2`, etc.).
- **Footprint & Toggles:** Display lightweight telemetry (`18 MB` RAM, `0.1%` idle CPU, `0` preview caches) and keep RAM/CPU-friendly defaults (`Live window previews` OFF, `Show RAM & CPU badges` ON, `Solid backdrop mode` ON), plus an `Excluded apps` section.

#### C. Menu Bar Popovers (`340px` width)
Every menu bar tab (`CPU`, `RAM`, `Battery`, `Network`, `Disk`, `GPU`) must follow this exact minimal, usage-only layout:
1. **Header:** Orbit icon + `Orbit` wordmark + circular settings button.
2. **Segmented Pill Tabs:** 3-column pill switcher (`CPU | RAM | Battery` or `Network | Disk | GPU`), active tab in `#11131A`.
3. **Hero Metric Card (`#F5F6FA`):** One large `tabular-nums` primary metric (`26%`, `64%`, `80%`, `68 KB/s`, `60%`, `38%`), concise status pill or secondary reading, minimal 12-bar history or progress bar, and a clean 3-item summary row.
4. **Top 10 Processes List:** Always show up to **10 processes** in `#F5F6FA` rounded rows (`16px` radius) with process name, `Space Mono` `tabular-nums` usage value, and an instant `×` close button (`hover:bg-danger`) wired via a single delegated click handler for zero lag.
5. **Footer:** Full-width `Open Orbit` (`#5842F4` pill) + `Quit` (`#F5F6FA` pill).

#### D. Download Website
- **Single Purpose:** Strictly for downloading Orbit (`Download Orbit.dmg` primary `#5842F4` CTA + copyable `brew install --cask orbit-mac` command) with a live bento preview of the app.
- **Visual Parity:** Uses the exact same `#EEF0F4` canvas, `#FFFFFF` `24px` bento cards, `#11131A` ink, and `Plus Jakarta Sans` / `Instrument Sans` / `Space Mono` type scale so the website and macOS app feel like one unified product.

### 5. Consistency Checklist for Every Change
1. Reuse existing bento card, pill, toggle, and process-row components—never invent new chrome or off-palette colors.
2. Apply `Space Mono` + `tabular-nums` to every number, percentage, rate, PID, and shortcut.
3. Keep copy concise—one focal metric per card, zero buzzwords, no unrequested multi-line descriptions.
4. Verify WCAG AA text contrast (`>= 4.5:1`), zero text clipping/overflow, and lagless interaction before finishing.
