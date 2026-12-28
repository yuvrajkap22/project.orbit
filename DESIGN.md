# Orbit — Design System & Brand Identity (`Orbit Bento`)

Canonical design decisions for **Orbit** (native macOS Apple Silicon system usage monitor & lightweight window switcher). Read this before building or changing any view, popover, HUD, or web page.

> Source of truth saved in [.agents/rules/orbit-brand-identity.md](.agents/rules/orbit-brand-identity.md) (imported from `orbit_antigravity_prompt.md`).

## 1. Brand Identity
- **App Name:** **Orbit** (always written as `Orbit`, never renamed).
- **App Icon:** Always use the official Orbit app icon (`ORBIT/Resources/AppIcon.icns` / `OrbitMark`).
- **Aesthetic:** Airy, ultra-clean light-mode bento UI. Crisp flat surfaces with subtle `1px` hairline borders — never use glassmorphism, `backdrop-blur`, neon glows, heavy drop shadows, or gradient text. (Dark Mode stays available as a matching high-contrast companion when toggled.)
- **Performance First:** RAM/CPU-friendly and lagless. No continuous decorative animations, heavy blur shaders, or live window thumbnail caches enabled by default.
- **Honesty in Data:** Never fabricate metrics (no fake temps, wattage, FPS, or RAM-clearing). Unavailable readings show `—`, `N/A`, `Calc…`, or `On hold`.

## 2. Color Tokens

| Token | Hex | Usage |
| :--- | :--- | :--- |
| `canvas` | `#EEF0F4` | App window & page background |
| `surface` | `#FFFFFF` | Primary bento cards & popovers (`1px solid #E6E8EF` hairline) |
| `surface-subtle` | `#F5F6FA` | Inner tiles, process rows, segmented pill tracks |
| `surface-muted` | `#E4E7EE` | Empty progress tracks & inactive chart bars |
| `hairline` | `#E6E8EF` | Subtle `1px` borders and dividers |
| `ink-primary` | `#11131A` | Active nav/tab pills (`#FFFFFF` text) & primary text |
| `on-surface-secondary` | `#5E6472` | Secondary labels & metadata (`>= 4.5:1` contrast) |
| `primary` | `#5842F4` | Primary CTA buttons (`#FFFFFF` text) |
| `primary-tint` | `#EEEBFF` | Soft indigo highlight tint |
| `periwinkle` | `#9AA6FA` | Secondary chart bars & orbital accents |
| `sky` | `#3B82F6` | Active usage bars & network/disk/GPU accents |
| `mint` | `#248A67` | Positive status fills/dots/bars |
| `lime` | `#D2F865` | Status pill background (`#11131A` text: `Normal`, `Online`, `Optimal`) |
| `amber` | `#E59E2E` | Warning / thermal / battery hold indicators |
| `danger` | `#D94343` | Process close (`×`) hover & destructive actions |

## 3. Typography & Shape Scale
- **Display & Headings:** `Plus Jakarta Sans` (500, 600, 700) on web; SF Rounded / SF Pro in native SwiftUI.
- **Body & UI Labels:** `Instrument Sans` (400, 500, 600) on web; SF Pro in native SwiftUI.
- **Metrics, PIDs, Rates & Shortcuts:** `Space Mono` (400, 500) with `tabular-nums` / `.monospacedDigit()`.
- **Corner Radii:** Outer bento cards `24px`, inner cards/rows `16px`, small icons/badges `8px–12px`, pills/buttons `9999px` (full pill).
- **Spacing Scale:** `4px`, `8px`, `12px`, `16px`, `24px`, `32px`.

## 4. UI Contracts
- **Desktop App Shell:** Floating top bar (`Orbit` brand pill, `Monitor | System | Switcher` segmented pill nav, search pill, `Open Switcher` `#5842F4` pill, circular appearance/alerts buttons), slim left vertical icon rail, and 12-column bento grid. Do **not** include a separate `Active windows` card on the main dashboard — keep it inside `System indicators` (`Option + Tab HUD` toggle).
- **Window Switcher:** Lightweight HUD with clean bento tiles, per-app RAM/CPU badges, shortcuts, and RAM/CPU-friendly defaults (`Live window previews` OFF, `Show RAM & CPU badges` ON, `Solid backdrop mode` ON).
- **Menu Bar Popovers (`340px`):** Single tight `NSStatusItem` strip with independently clickable segments. Strictly toggle-gated (only show tabs for widgets toggled ON in Settings). Direct non-collapsing Top 10 processes list with Stats.app-style inline `Quit` / `Force` kill controls (`lock` icon on protected system processes).
- **Download Website:** Single purpose (`Download Orbit.dmg` + `brew install --cask orbit-mac`) using the exact same `Orbit Bento` visual language.

## 5. Consistency Checklist
1. Reuse existing bento card, pill, toggle, and process-row components.
2. Apply `.monospacedDigit()` / `tabular-nums` to every number, percentage, rate, PID, and shortcut.
3. Keep copy concise — one focal metric per card, zero buzzwords.
4. Verify WCAG AA contrast (`>= 4.5:1`), zero clipping/overflow, and lagless interaction.
