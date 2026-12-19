<p align="center">
  <img src="docs/assets/app-icon.png" alt="GOUDANview App Icon" width="112" height="112">
</p>

<h1 align="center">GOUDANview（狗蛋 view）</h1>

<p align="center">
  <strong>macOS 原生多 Agent 灵动岛 + 液态玻璃日历工作台与快捷提示词中心</strong>
</p>

<p align="center">
  <img src="https://img.shields.io/badge/version-1.3.0-0A84FF" alt="Version 1.3.0">
  <img src="https://img.shields.io/badge/macOS-26%2B%20Liquid%20Glass-111111" alt="macOS 26+">
  <img src="https://img.shields.io/badge/Swift-6.0-F05138" alt="Swift 6">
  <a href="LICENSE"><img src="https://img.shields.io/badge/License-GPL--3.0--only-blue.svg" alt="GPL-3.0-only"></a>
</p>

<p align="center">
  <a href="README.md">English</a> · <strong>简体中文</strong> · <a href="CHANGELOG.md">更新日志</a> · <a href="#upstream-attribution">上游致谢</a> · <a href="#build-from-source">源码构建</a>
</p>

---

## 简介

**GOUDANview** 是一款本地优先（Local-First）的原生 macOS 效率工具。它把 **AI Agent 实时状态监控** 与 **日常日程待办、快捷提示词复用** 收敛进屏幕顶部极简双入口：

- **屏幕顶部刘海灵动岛**：抬眼查看 17 款 AI Agent（Codex、Claude Code、Antigravity、DeepSeek Harness、Kimi Code CLI、Grok Build、Gemini CLI、OpenCode、GitHub Copilot CLI、Devin Desktop / CLI、Orca、T3 Code、WorkBuddy、ZCode、Pi、Qoder）的实时状态、审批请求、问题回复、剩余额度与近 30 天 Token/费用热图。
- **单一菜单栏日历图标**：鼠标悬停即可唤出 macOS 26 原生 **Liquid Glass** 液态玻璃日历工作台与底部快捷提示词一键复制栏，移开自动收回，不打断当前窗口工作流。

<a name="upstream-attribution"></a>
## 上游来源与开源声明（Attribution）

本项目为开源二次开发与功能整合作品：

1. **核心灵动岛与多 Agent 框架** 基于开源项目 **[Duoasa/QuotaView](https://github.com/Duoasa/QuotaView)**（初始基线 `v0.9.9-build.4` `7c2bce1`，已同步吸收开源终版 `v0.9.9-build.6` 及 PR `#191` `6eae047`，授权协议 **`GPL-3.0-only`**）。
2. **V5 液态玻璃日历、任务提醒与快捷提示词体系** 整合自作者原有独立项目 **Desktop Sentry（桌面哨兵）**。
3. 依据 `GPL-3.0-only` 协议要求，本项目继续以 **`GPL-3.0-only`** 开源，完整保留根目录 [`LICENSE`](LICENSE)、[`LICENSES/MIT.txt`](LICENSES/MIT.txt) 以及全部第三方声明文件（[`ProviderIconNotices.txt`](Sources/QuotaView/Resources/ProviderIconNotices.txt)、[`YamsNotices.txt`](Sources/QuotaView/Resources/YamsNotices.txt)、[`AstaSans-OFL.txt`](Resources/Fonts/AstaSans-OFL.txt)）。

> 仓库中同时保留了只读基线分支 `upstream/quotaview-0.9.9`（精确指向 `Duoasa/QuotaView v0.9.9-build.4`），方便随时通过 `git diff upstream/quotaview-0.9.9..main` 审阅全部增量改动。

---

## 核心功能与相对上游的改动

### 1. 顶部极简双入口
- **刘海灵动岛 120Hz 原生缓动动画**：修复 AppKit `constrainFrameRect` 触发的单帧几何跳变，改为 120Hz 真几何缓动插值（展开 `0.42s`、收起 `0.28s`），保持圆角与刘海贴合自然顺滑。
- **清爽默认策略**：桌面底部悬浮用量药丸默认关闭（设置页保留开关），减少屏幕干扰。
- **单一菜单栏日历入口**：
  - 鼠标悬停 `0.12s` 自动展开日历速览，移开 `0.20s` 自动收回；
  - 左键点击可固定面板或立即收起；
  - 右键菜单直达最多 **6 条置顶快捷提示词**（点击即复制）、全部提示词、打开设置与退出应用。

### 2. V5 液态玻璃日历工作台
- **原生 Liquid Glass 折射**：默认采用 macOS 26 原生 `.glassEffect(.regular)` 材质（支持切换 `.clear` 清透风格），搭配 `42pt` 外围透明阴影缓冲区域，避免窗口阴影硬裁切。
- **完整日程能力**：月历视图、中国农历、2026 法定节假日与调休角标、跨日期拖拽改期、右侧当日待办与已完成列表、逾期任务呼吸脉动提醒环与本地系统通知提醒。
- **与灵动岛完全解耦的独立设置**：日历外观（跟随系统 / 浅色 / 深色）、玻璃样式与底色透明度独立存储在 `~/Library/Application Support/GOUDANview/workbench.json`，不再联动覆盖灵动岛外观。

### 3. 嵌入式快捷提示词与原生设置中心
- **日历底部 52pt 快捷提示词栏**：悬停打开日历时即可单次点击复制常用提示词（附带绿色已复制确认与提示音，不强制锁住悬停面板）。
- **原生设置融合**：在设置窗口中新增 **「日历与数据」** 和 **「快捷提示词」** 两个独立页面，沿用统一的 `NativeSettingsCard` 视觉体系。
- **修复 Agent 拖拽误移窗口**：关闭设置窗口 `isMovableByWindowBackground` 并补充 `UTExportedTypeDeclarations`，拖拽调整 Agent 展示顺序时不再拖动整个设置窗口背景。
- **纯液态玻璃 `G` 自定义图标**：重新设计并生成全尺寸 `.icns` 与 `.xcassets` 应用图标。

### 4. 本地优先与旧版数据迁移
- **纯本地运行**：所有日程、提示词与偏好仅存放在本机 `~/Library/Application Support/GOUDANview/`；已移除上游 Sparkle 自动更新、远程公告轮询、QQ 反馈入口及外部追踪链接。
- **一键只读导入 Desktop Sentry 历史数据**：支持在设置页直接读取 `~/Library/Application Support/DesktopSentry/` 的历史待办、V5 扩展元数据与提示词（自动兼容 Apple ReferenceDate 浮点时间戳与 ISO-8601 双格式），源数据保持只读不破坏。
- **架构精简**：移除旧版 Skill Sentry 模块，同时清理上游 Windows 端、实验原型目录、营销素材与旧 Xcode/Sparkle 打包脚本，专注 macOS 轻量化交付。

---

<a name="build-from-source"></a>
## 从源码构建（无需完整 Xcode）

### 环境要求
- **系统**：macOS 26+（推荐，获得完整原生 Liquid Glass 光学折射效果；SwiftPM 最低平台声明为 macOS 14+）
- **工具链**：Apple Command Line Tools（Swift 6.0+），**无需安装完整 Xcode.app**

### 构建步骤

```bash
git clone https://github.com/langyougoudaner/GOUDANview.git
cd GOUDANview
./scripts/build-goudanview.sh
```

构建脚本会通过 SwiftPM 编译发布版主程序与 `QuotaViewActivityHook` 辅助进程，组装并 ad-hoc 签名到：

```text
dist/GOUDANview.app
```

> **关于无 Xcode 环境下的 `Assets.car` 说明**：  
> Apple Command Line Tools 不含 `actool`。如果在未安装 Xcode 的机器上构建，且希望复用上游预编译的供应商矢量图标资产，可将 `GOUDANVIEW_REFERENCE_ZIP` 环境变量指向原版 `QuotaView-v0.9.9-build.4.zip` 后再运行脚本（未提供时仍可正常编译和运行，系统会自动回退到内置图标与资源包）。

### 安装与权限
将 `dist/GOUDANview.app` 复制到 `/Applications/` 并启动即可。首次切换回运行中的终端或 Agent 客户端时，macOS 会按需申请 **自动化（AppleEvents）** 权限，仅用于激活对应终端窗口。

---

## 目录结构

```text
GOUDANview/
├── Package.swift                        # SwiftPM 清单（无 Sparkle 外部更新依赖）
├── Sources/
│   ├── QuotaView/
│   │   ├── App/                         # 应用入口、本地配置、菜单栏装配
│   │   ├── Island/                      # 刘海灵动岛与 120Hz 缓动几何引擎
│   │   ├── Runtimes/                    # 多 Agent 本地会话与额度探测桥接
│   │   ├── Settings/                    # 原生设置页（含日历与数据、快捷提示词）
│   │   ├── Workbench/                   # V5 液态玻璃日历、提醒、快捷提示词与本地存储
│   │   └── Resources/                   # 自定义图标、着色器、多语言与第三方声明
│   ├── QuotaViewCore/                   # 核心模型与提供商解析逻辑
│   ├── QuotaViewActivityHook/           # 轻量活动 Hook 辅助进程
│   └── QuotaViewActivityHookSupport/    # Hook 协议支持层
├── Resources/                           # AppIcon.icns、Assets.xcassets、AstaSans 字体
├── Tests/                               # 单元测试套件
├── scripts/
│   ├── build-goudanview.sh              # 无 Xcode 一键构建与签名脚本
│   ├── pre-push-privacy-check.sh        # 推送前本地隐私与密钥门禁脚本
│   ├── check-localizations.py           # 多语言文案校验脚本
│   └── start-codex-shared-answers.command
├── LICENSE                              # GNU GPL v3.0
├── LICENSES/MIT.txt                     # 上游 MIT 片段声明
└── CHANGELOG.md                         # 版本变更日志
```

---

## 隐私与安全

- 数据默认**只保存在本机**，不会上传待办事项、快捷提示词、会话日志或个人配置。
- 提交或推送代码前，建议运行内置门禁脚本检查是否误带密钥、本机绝对路径或运行时数据：

```bash
bash scripts/pre-push-privacy-check.sh
```

---

## 开源协议与致谢

- 主协议：[GNU General Public License v3.0 (`GPL-3.0-only`)](LICENSE)
- 特别感谢 **[Duoasa/QuotaView](https://github.com/Duoasa/QuotaView)** 优秀的原生 macOS 灵动岛与多 Agent 架构设计。
- 第三方依赖与资产许可详见 [`LICENSES/MIT.txt`](LICENSES/MIT.txt)、[`Sources/QuotaView/Resources/ProviderIconNotices.txt`](Sources/QuotaView/Resources/ProviderIconNotices.txt)、[`Sources/QuotaView/Resources/YamsNotices.txt`](Sources/QuotaView/Resources/YamsNotices.txt) 与 [`Resources/Fonts/AstaSans-OFL.txt`](Resources/Fonts/AstaSans-OFL.txt)。
