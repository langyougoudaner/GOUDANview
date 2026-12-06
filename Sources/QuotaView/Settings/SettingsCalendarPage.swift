import AppKit
import QuotaViewCore
import SwiftUI

extension SettingsView {
    var calendarSettings: some View {
        GOUDANCalendarSettingsContent(
            workbenchStore: workbenchStore,
            calendarController: calendarController,
            copy: copy
        )
    }
}

private struct GOUDANCalendarSettingsContent: View {
    @ObservedObject var workbenchStore: GOUDANWorkbenchStore
    let calendarController: GOUDANCalendarController
    let copy: AppCopy

    @State private var importStatusMessage: String?

    var body: some View {
        VStack(alignment: .leading, spacing: SettingsLayoutMetrics.sectionSpacing) {
            VStack(alignment: .leading, spacing: SettingsLayoutMetrics.headingSpacing) {
                Text(copy.text("日历独立外观与玻璃", "Independent calendar appearance"))
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(.primary)
                    .padding(.leading, SettingsLayoutMetrics.cardInset)

                NativeSettingsCard {
                    NativeSettingsRow(
                        title: copy.text("日历外观", "Calendar appearance"),
                        subtitle: copy.text("仅影响日历面板，与灵动岛完全独立", "Applies only to the calendar panel, independent from the island"),
                        symbol: "circle.lefthalf.filled"
                    ) {
                        Picker("", selection: Binding(
                            get: { workbenchStore.calendarAppearance },
                            set: { workbenchStore.setCalendarAppearance($0) }
                        )) {
                            Text(copy.text("浅色", "Light")).tag(V5AppearancePreference.light)
                            Text(copy.text("深色", "Dark")).tag(V5AppearancePreference.dark)
                            Text(copy.text("自动", "Auto")).tag(V5AppearancePreference.system)
                        }
                        .pickerStyle(.segmented)
                        .labelsHidden()
                        .frame(width: 170)
                    }

                    NativeSettingsDivider()

                    NativeSettingsRow(
                        title: copy.text("日历玻璃材质", "Calendar glass style"),
                        subtitle: copy.text("「标准」为苹果原生菜单同款液态玻璃，边缘形变且文字清晰", "Regular matches native macOS Liquid Glass menus with crisp readability"),
                        symbol: "drop.fill"
                    ) {
                        Picker("", selection: Binding(
                            get: { workbenchStore.calendarGlassStyle },
                            set: { workbenchStore.setCalendarGlassStyle($0) }
                        )) {
                            Text(copy.text("标准（原生）", "Regular")).tag(CalendarGlassStyle.regular)
                            Text(copy.text("极透", "Clear")).tag(CalendarGlassStyle.clear)
                        }
                        .pickerStyle(.segmented)
                        .labelsHidden()
                        .frame(width: 170)
                    }

                    if workbenchStore.calendarGlassStyle == .clear {
                        NativeSettingsDivider()

                        NativeSettingsRow(
                            title: copy.text("极透深色晕染", "Clear glass tint"),
                            subtitle: copy.text("仅在「极透」模式下调节底色压暗浓度，不影响灵动岛", "Adjusts clear-mode backing tint independently from the island"),
                            symbol: "circle.bottomhalf.filled"
                        ) {
                            HStack(spacing: 8) {
                                Text(copy.text("纯透", "Clear"))
                                    .font(.system(size: 11))
                                    .foregroundStyle(.secondary)
                                Slider(
                                    value: Binding(
                                        get: { workbenchStore.calendarGlassOpacity },
                                        set: { workbenchStore.setCalendarGlassOpacity($0) }
                                    ),
                                    in: 0.0...0.75
                                )
                                .frame(width: 140)
                                Text(copy.text("深墨", "Dark"))
                                    .font(.system(size: 11))
                                    .foregroundStyle(.secondary)
                            }
                        }
                    }
                }
            }

            VStack(alignment: .leading, spacing: SettingsLayoutMetrics.headingSpacing) {
                Text(copy.text("月历与待办工作台", "Calendar & Tasks Workbench"))
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(.primary)
                    .padding(.leading, SettingsLayoutMetrics.cardInset)

                NativeSettingsCard {
                    NativeSettingsRow(
                        title: copy.text("日历与待办状态", "Calendar & tasks summary"),
                        subtitle: copy.text(
                            "进行中 \(workbenchStore.activeTaskCount) 项 · 已完成 \(workbenchStore.completedTaskCount) 项",
                            "\(workbenchStore.activeTaskCount) active · \(workbenchStore.completedTaskCount) completed"
                        ),
                        symbol: "calendar"
                    ) {
                        Button(copy.text("打开月历", "Open Calendar")) {
                            calendarController.openCalendar(pinned: true)
                        }
                        .nativeSettingsActionStyle()
                    }

                    NativeSettingsDivider()

                    NativeSettingsRow(
                        title: copy.text("菜单栏交互方式", "Menu bar interaction"),
                        subtitle: copy.text(
                            "悬停图标弹开，鼠标移开自动收回 · 点左键固定/收回 · 点右键打开 6 条快捷提示词",
                            "Hover to peek and auto-hide on exit · Left-click pins · Right-click opens quick prompts"
                        ),
                        symbol: "cursorarrow.click.2"
                    ) {}
                }
            }

            VStack(alignment: .leading, spacing: SettingsLayoutMetrics.headingSpacing) {
                Text(copy.text("本地数据与旧数据导入", "Local data & migration"))
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(.primary)
                    .padding(.leading, SettingsLayoutMetrics.cardInset)

                NativeSettingsCard {
                    NativeSettingsRow(
                        title: copy.text("GOUDANview 数据目录", "GOUDANview data directory"),
                        subtitle: workbenchStore.dataDirectoryDisplayPath,
                        symbol: "internaldrive.fill"
                    ) {
                        Button(copy.text("在 Finder 中打开", "Show in Finder")) {
                            let path = workbenchStore.dataDirectoryPath
                            let fm = FileManager.default
                            if !fm.fileExists(atPath: path) {
                                try? fm.createDirectory(atPath: path, withIntermediateDirectories: true)
                            }
                            NSWorkspace.shared.open(URL(fileURLWithPath: path))
                        }
                        .nativeSettingsActionStyle()
                    }

                    NativeSettingsDivider()

                    NativeSettingsRow(
                        title: copy.text("从桌面哨兵一键导入", "Import from Desktop Sentry"),
                        subtitle: workbenchStore.desktopSentryLegacyDataExists
                            ? copy.text("只读复制原桌面哨兵的待办、日历扩展与提示词，绝不修改原文件。", "Read-only copy of Desktop Sentry tasks and prompts.")
                            : copy.text("未检测到原桌面哨兵数据文件，可直接开始使用 GOUDANview。", "No legacy Desktop Sentry data found."),
                        symbol: "square.and.arrow.down.fill"
                    ) {
                        Button(copy.text("立即导入", "Import")) {
                            let message = workbenchStore.importFromDesktopSentry()
                            calendarController.reloadModelFromStore()
                            importStatusMessage = message
                        }
                        .nativeSettingsActionStyle()
                        .disabled(!workbenchStore.desktopSentryLegacyDataExists || workbenchStore.isPreviewMode)
                    }

                    if let importStatusMessage {
                        NativeSettingsDivider()
                        Text(importStatusMessage)
                            .font(.system(size: 12))
                            .foregroundStyle(.secondary)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(.horizontal, SettingsLayoutMetrics.cardInset + 4)
                            .padding(.vertical, 10)
                    }
                }
            }
        }
    }
}
