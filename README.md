<p align="center">
  <img src="docs/assets/app-icon.png" alt="GOUDANview App Icon" width="112" height="112">
</p>

<h1 align="center">GOUDANview</h1>

<p align="center">
  <strong>Native macOS Multi-Agent Dynamic Island, Liquid Glass Calendar Workbench &amp; Quick Prompt Hub</strong>
</p>

<p align="center">
  <img src="https://img.shields.io/badge/version-1.3.0-0A84FF" alt="Version 1.3.0">
  <img src="https://img.shields.io/badge/macOS-26%2B%20Liquid%20Glass-111111" alt="macOS 26+">
  <img src="https://img.shields.io/badge/Swift-6.0-F05138" alt="Swift 6">
  <a href="LICENSE"><img src="https://img.shields.io/badge/License-GPL--3.0--only-blue.svg" alt="GPL-3.0-only"></a>
</p>

<p align="center">
  <strong>English</strong> · <a href="README.zh-CN.md">简体中文</a> · <a href="CHANGELOG.md">Changelog</a> · <a href="#upstream-attribution">Attribution</a> · <a href="#build-from-source">Build</a>
</p>

---

## Overview

**GOUDANview** is a local-first native macOS productivity app that brings **multi-Agent live monitoring**, a **Liquid Glass calendar & todo workbench**, and **one-click prompt copying** together into two clean top-bar entry points:

- **Top-Notch Dynamic Island**: Track live session states, approvals, interactive questions, 30-day per-agent token/cost heatmaps, and quota snapshots across 17 local AI agents (Codex, Claude Code, Antigravity, DeepSeek Harness, Kimi Code CLI, Grok Build, Gemini CLI, OpenCode, GitHub Copilot CLI, Devin Desktop / CLI, Orca, T3 Code, WorkBuddy, ZCode, Pi, and Qoder).
- **Single Menu-Bar Calendar Icon**: Hover to peek at the native macOS 26 **Liquid Glass** calendar workbench and bottom quick-prompt strip; move away to auto-dismiss cleanly without interrupting your active window.

<a name="upstream-attribution"></a>
## Upstream Attribution & License Compliance

GOUDANview is an open-source derivative and feature consolidation:

1. **Dynamic Island & Multi-Agent Core** is derived from **[Duoasa/QuotaView](https://github.com/Duoasa/QuotaView)** (initial baseline `v0.9.9-build.4` `7c2bce1`, synced through open-source `v0.9.9-build.6` + PR `#191` `6eae047`, licensed under **`GPL-3.0-only`**).
2. **V5 Liquid Glass Calendar, Task Reminders & Quick Prompt System** is integrated from the author's previous standalone project, **Desktop Sentry**.
3. In compliance with `GPL-3.0-only`, GOUDANview is distributed under **`GPL-3.0-only`** with all upstream licenses and third-party notices preserved ([`LICENSE`](LICENSE), [`LICENSES/MIT.txt`](LICENSES/MIT.txt), [`ProviderIconNotices.txt`](Sources/QuotaView/Resources/ProviderIconNotices.txt), [`YamsNotices.txt`](Sources/QuotaView/Resources/YamsNotices.txt), and [`AstaSans-OFL.txt`](Resources/Fonts/AstaSans-OFL.txt)).

> A read-only baseline branch `upstream/quotaview-0.9.9` is kept in this repository so anyone can inspect all modifications directly via `git diff upstream/quotaview-0.9.9..main`.

---

## Key Features & Changes Beyond Upstream QuotaView

### 1. Minimal Dual Top-Bar Entry
- **Smooth 120Hz Dynamic Island Motion**: Fixed AppKit `constrainFrameRect` single-frame snapping and added true-geometry 120Hz ease-out interpolation (`0.42s` expand / `0.28s` collapse) while keeping notch ears and corner radii optically crisp.
- **Uncluttered Defaults**: The bottom floating usage pill is disabled by default (toggle retained in Settings).
- **Single Menu-Bar Calendar Entry**:
  - Hover for `0.12s` to peek at the calendar workbench; move away (`0.20s`) to auto-dismiss;
  - Left-click to pin or dismiss immediately;
  - Right-click for instant access to up to **6 pinned quick prompts** (click to copy), All Prompts, Settings, and Quit.

### 2. V5 Liquid Glass Calendar Workbench
- **Native macOS 26 Optical Refraction**: Uses Apple's native `.glassEffect(.regular)` material (with `.clear` optional) inside a `42pt` transparent outer shadow margin so drop shadows never hard-clip.
- **Full Calendar & Task Workflow**: Month grid with Chinese lunar dates and 2026 holiday/workday badges, drag-to-reschedule across days, right-hand daily task/completed sidebar, overdue pulse rings, and local notification reminders.
- **Independent Appearance Controls**: Calendar appearance (`system` / `light` / `dark`), glass style, and tint opacity live in `~/Library/Application Support/GOUDANview/workbench.json`, completely decoupled from Notch Island appearance settings.

### 3. Embedded Quick Prompt Bar & Native Settings Integration
- **Bottom 52pt Quick-Prompt Copy Strip**: One-click copy right inside the hover-peek calendar (with visual confirmation and subtle audio feedback, without pinning the panel).
- **Unified Settings Pages**: Added native **Calendar & Data** and **Quick Prompts** pages built on QuotaView's `NativeSettingsCard` design system.
- **Drag-Reorder Window Fix**: Disabled `isMovableByWindowBackground` on the Settings window and exported the drag UTType in `Info.plist` so reordering Agents never drags the window background.
- **Custom Liquid Glass `G` Icon**: Pure frosted-glass `G` app icon synced across `.icns`, `.xcassets`, and in-app About views.

### 4. Local-First Privacy & Legacy Data Migration
- **Zero Telemetry / Local-Only Storage**: All workbench data stays in `~/Library/Application Support/GOUDANview/`. Removed upstream Sparkle auto-updater, remote announcement polling, QQ feedback links, Windows port, R&D prototypes, and the legacy Skill Sentry module.
- **One-Click Read-Only Import from Desktop Sentry**: Reads legacy `~/Library/Application Support/DesktopSentry/` tasks, V5 calendar metadata, and quick prompts (supporting both Apple ReferenceDate float timestamps and ISO-8601 strings) without modifying source files.

---

<a name="build-from-source"></a>
## Build from Source (No Xcode Required)

### Requirements
- **OS**: macOS 26+ recommended for native Liquid Glass rendering (SwiftPM minimum platform: macOS 14+)
- **Toolchain**: Apple Command Line Tools with Swift 6.0+ (full Xcode.app is **not** required)

### Build Command

```bash
git clone https://github.com/langyougoudaner/GOUDANview.git
cd GOUDANview
./scripts/build-goudanview.sh
```

This builds the release `QuotaView` binary and `QuotaViewActivityHook` helper via SwiftPM, packages `dist/GOUDANview.app`, and ad-hoc signs & verifies the bundle.

> **Optional `Assets.car` note for Xcode-free builds**:  
> Apple Command Line Tools does not include `actool`. To bundle pre-compiled provider vector assets on a machine without Xcode, set `GOUDANVIEW_REFERENCE_ZIP` to the upstream `QuotaView-v0.9.9-build.4.zip` release archive before running `./scripts/build-goudanview.sh`. Without it, the app still builds and runs cleanly with bundled fallbacks.

---

## Project Layout

```text
GOUDANview/
├── Package.swift                        # SwiftPM manifest (Sparkle-free)
├── Sources/
│   ├── QuotaView/
│   │   ├── App/                         # App lifecycle, preferences, status bar wiring
│   │   ├── Island/                      # Dynamic Island & 120Hz geometry engine
│   │   ├── Runtimes/                    # Local AI agent bridges & quota probes
│   │   ├── Settings/                    # Native Settings (incl. Calendar & Prompts)
│   │   ├── Workbench/                   # V5 Liquid Glass Calendar, Reminders & Quick Prompts
│   │   └── Resources/                   # Custom icon, Metal shaders, translations, notices
│   ├── QuotaViewCore/                   # Core models & provider parsing
│   ├── QuotaViewActivityHook/           # Lightweight activity hook helper
│   └── QuotaViewActivityHookSupport/    # Shared hook contract
├── Resources/                           # AppIcon.icns, Assets.xcassets, AstaSans fonts
├── Tests/                               # Unit tests
├── scripts/
│   ├── build-goudanview.sh              # Xcode-free release build & signing script
│   ├── pre-push-privacy-check.sh        # Pre-push secret/path/user-data gate
│   ├── check-localizations.py           # Localization catalog check
│   └── start-codex-shared-answers.command
├── LICENSE                              # GNU GPL v3.0
├── LICENSES/MIT.txt                     # Upstream MIT notice
└── CHANGELOG.md                         # Release notes
```

---

## Privacy & Pre-Push Verification

- All workbench data stays strictly local on your Mac.
- Before pushing commits, run the bundled privacy gate to verify no secrets, machine-local `/Users/` paths, user data, or build artifacts are included:

```bash
bash scripts/pre-push-privacy-check.sh
```

---

## License & Credits

- Licensed under the [GNU General Public License v3.0 (`GPL-3.0-only`)](LICENSE).
- Built upon **[Duoasa/QuotaView](https://github.com/Duoasa/QuotaView)** (`v0.9.9-build.4`).
- Third-party notices are preserved in [`LICENSES/MIT.txt`](LICENSES/MIT.txt), [`Sources/QuotaView/Resources/ProviderIconNotices.txt`](Sources/QuotaView/Resources/ProviderIconNotices.txt), [`Sources/QuotaView/Resources/YamsNotices.txt`](Sources/QuotaView/Resources/YamsNotices.txt), and [`Resources/Fonts/AstaSans-OFL.txt`](Resources/Fonts/AstaSans-OFL.txt).
