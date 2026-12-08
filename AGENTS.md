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

## 用户体验与动效首要标准

- **复杂留给系统，不留给用户，用户体验至高无上**：系统能判断的，不留给用户；此刻没用的，就不出现；能替人做的，就直接做；同一件事，处处一样；按下去有回应，再按能收回；不打断人手上的事；常用的好做，会丢东西的难误碰；界面自己说明自己。
- **苹果级细腻、丝滑动效**：按“状态变化”审查界面（出现／消失／移动／变大小／展开收起／换内容／换图标／数值跳动／按下／悬停／加载／完成／出错）。动效用来解释变化关系而非装饰；全项目共用统一曲线与节奏；克制、快、轻、不抢戏，高频操作更快；拖动与调整尺寸直接跟手、动画进行中可自然打断；不付性能代价、稳定满帧；不抖、不闪、不重排、不溢出，尊重系统的“减少动态效果”；兼顾不同窗口尺寸与深浅色/外观模式。
- **交付前自查**：改完后先亲手核对真实界面和极端状态，不把低级问题留给用户；大版本或整页打磨时，可结合完整审查流程与主人确认后再推进。

## 改动后主动提醒存档

- 每次完成改动并验证通过后，主动用大白话中文问主人一句：“这轮改完了，要不要帮你 commit 存档并推送到 GitHub？”未经主人明确确认，禁止自行提交或推送。
