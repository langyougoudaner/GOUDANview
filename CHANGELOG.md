# Changelog

All notable changes to **GOUDANview** are documented in this file.

## [1.1.0] - 2026-12-09

### Added
- **Native Launch at Login (`SMAppService.mainApp`)**: Added `LaunchAtLoginManager` backed directly by `ServiceManagement` (no legacy `LaunchAgents` plists) and a top-level Launch at Login control in **Settings › General**, including `.requiresApproval` guidance and a direct **Open Login Items** action.

### Fixed
- **Liquid Glass Calendar Click-Through**: Removed `.allowsHitTesting(false)` on the visible `.glassEffect(.regular / .clear)` surface, added an invisible hit-testing backing (`Color.white.opacity(0.001)`) plus `.contentShape(shape)`, and overrode `GOUDANCalendarHoverContainer.hitTest(_:)` so clicks inside the visible card never pass through while clicks in the `42pt` outer transparent shadow margin continue to pass through and dismiss cleanly.

### Changed
- **Interruptible Calendar Open/Dismiss Motion (`GOUDANCalendarController`)**: Replaced hard open pops and uninterruptible dismisses with GPU-composited vertical glide + fade transitions (`0.22s` open / `0.15s` dismiss) guarded by a generation token (`GOUDANCalendarVisibilityTransition`) so re-entering mid-dismiss seamlessly reverses back into view without flicker, while honoring macOS Reduce Motion.
- **Synchronized Dynamic Island Motion (`IslandNotchWindow`)**: Aligned `IslandGlassGeometry` and CoreAnimation `shell`/`clipping` layers on the exact same cubic-bezier curve `(0.22, 1.0, 0.36, 1.0)` and matching expand/collapse durations (`0.42s` / `0.28s`), upgraded frame stepping to VSync-locked `CADisplayLink` (with timer fallback offscreen), and synced post-collapse hit-testing release timing.
- **Zero-Reflow Quick Prompt Bar (`GOUDANQuickPromptBar`)**: Kept prompt capsule widths locked during copy confirmation (in-place `.symbolEffect(.replace)` checkmark morph + emerald confirmation state + fixed-width header indicator), added subtle press compression, and added hover/press feedback to the Manage button.
- **Unified Settings Transitions**: Aligned Settings sidebar selection, detail page crossfade, header title transition, and Launch at Login conditional status rows to the shared Apple ease-out curve with Reduce Motion support.

## [1.0.0] - 2026-12-06

### Upstream Base
- Derived from **[Duoasa/QuotaView](https://github.com/Duoasa/QuotaView) `v0.9.9-build.4`** (commit `7c2bce1`, `GPL-3.0-only`).
- Integrated calendar, reminder, and quick-prompt capabilities from **Desktop Sentry (V5)**.

### Added
- **Single Menu-Bar Calendar Entry (`GOUDANCalendarController`)**: Hover `0.12s` to peek, exit `0.20s` to auto-dismiss, left-click to pin/dismiss, right-click for up to 6 pinned quick prompts, All Prompts, Settings, and Quit.
- **V5 Liquid Glass Calendar Workbench (`Sources/QuotaView/Workbench/`)**:
  - Native macOS 26 `.glassEffect(.regular)` refraction (plus `.clear` style option) with `42pt` outer transparent margin for unclipped drop shadows.
  - Month grid with Chinese lunar calendar, 2026 holiday & workday badges, cross-day drag-to-reschedule, daily todo/completed sidebar, overdue pulse rings, and local notification reminders.
  - Independent appearance (`system` / `light` / `dark`), glass style, and tint opacity stored in `~/Library/Application Support/GOUDANview/workbench.json`.
- **Embedded Quick-Prompt Copy Bar (`GOUDANQuickPromptBar`)**: Bottom `52pt` bar inside the calendar for one-click prompt copy with visual confirmation and audio cue without pinning hover-opened panels.
- **Native Settings Integration**: Added **Calendar & Data** (`SettingsCalendarPage`) and **Quick Prompts** (`SettingsPromptsPage`) using `NativeSettingsCard`.
- **One-Click Legacy Data Import**: Read-only migration from `~/Library/Application Support/DesktopSentry/` with dual-format date decoding (Apple ReferenceDate floats + ISO-8601 strings) and V5 metadata restoration.
- **Custom Liquid Glass `G` App Icon**: Generated and synced into `Resources/AppIcon.icns`, `Resources/Assets.xcassets/AppIcon.appiconset`, `Sources/QuotaView/Resources/GOUDANviewAppIcon.png`, and `docs/assets/app-icon.png`.
- **Xcode-Free SwiftPM Build Pipeline (`scripts/build-goudanview.sh`)**: Builds, packages, ad-hoc signs, and verifies `dist/GOUDANview.app` using only Apple Command Line Tools.
- **Pre-Push Privacy Gate (`scripts/pre-push-privacy-check.sh`)**: Scans outgoing commits, staged index, and worktree for credentials, `/Users/` paths, user runtime data, and build artifacts.

### Changed
- **Smooth 120Hz Notch Island Expand/Collapse**: Overrode `constrainFrameRect(_:to:)` on `IslandNotchPanel`, tracked `lastRequestedWindowFrame`, and implemented 120Hz true-geometry ease-out interpolation (`0.42s` expand / `0.28s` collapse).
- **Minimal Top-Bar Defaults**: Disabled the floating usage pill by default (toggle preserved in Settings).
- **Agent Drag-Reorder Fix**: Disabled `isMovableByWindowBackground` on the Settings window and declared `com.quotaview.agent-settings-item` in `Info.plist` so dragging agents never moves the Settings window.
- **Xcode-Free SwiftPM Compatibility**: Replaced SwiftUI `@Entry` macros with `EnvironmentKey` equivalents and `.process` asset-catalog rules with `.copy`.

### Removed
- Removed upstream Sparkle auto-updater dependency, remote announcement polling (`quotaview.app`), QQ feedback group assets, Windows port (`Windows/`), upstream R&D prototypes (`Prototypes/`), upstream marketing/release archive (`docs/`, `Resources/QuotaView-*`, `Resources/0.8.1/`), and legacy Xcode/Appcast release scripts (`QuotaView.xcodeproj/`, `Configs/`, `Support/`, `scripts/build-app.sh`, `scripts/generate-appcast.sh`).
- Excluded legacy Skill Sentry functionality by design.
