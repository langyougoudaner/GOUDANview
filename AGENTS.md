# GOUDANview Repository Guidelines

## Architecture & Build

- **SwiftPM-first (No Xcode required)**: Build and package the macOS app via `./scripts/build-goudanview.sh`, which compiles `QuotaView` and `QuotaViewActivityHook`, packages `dist/GOUDANview.app`, and verifies the ad-hoc signature.
- **No `@Entry` SwiftUI macros** in production sources while keeping Apple Command Line Tools compatibility; use standard `EnvironmentKey` declarations instead.
- **Keep Liquid Glass & Island boundaries clean**:
  - Calendar workbench appearance (`system` / `light` / `dark`), glass style (`.regular` / `.clear`), and tint opacity live in `GOUDANWorkbenchStore` and must remain decoupled from Notch Island appearance.
  - Keep `IslandNotchPanel.constrainFrameRect(_:to:)` overridden and avoid non-uniform layer scaling on the glass shell so 120Hz expand/collapse geometry stays crisp.
  - Keep `isMovableByWindowBackground = false` on the Settings window so Agent drag-reordering never moves the window.

## License & Attribution

- Derived from `Duoasa/QuotaView` (`v0.9.9-build.4`, `GPL-3.0-only`). Never remove `LICENSE`, `LICENSES/MIT.txt`, or third-party notice files.

## Mandatory Pre-Push Privacy Gate

- Before any remote push, run `bash scripts/pre-push-privacy-check.sh` and ensure it passes.
- Never commit secrets, `/Users/` local paths, real user tasks/prompts/calendar JSON, or build artifacts (`dist/`, `.build/`, `*.app`, `*.zip`, `*.dmg`).
- Fresh installs must start with empty user tasks and prompts; legacy Desktop Sentry migration must remain strictly read-only on source files.
