import AppKit
import QuotaViewCore
import SwiftUI

extension SettingsView {
    private var aboutIdentity: some View {
        VStack(spacing: 16) {
            Image(nsImage: SettingsFeedbackResources.appIcon)
                .resizable().interpolation(.high).scaledToFit()
                .frame(width: 92, height: 92)
                .accessibilityLabel(copy.text("GOUDANview 应用图标", "GOUDANview app icon"))
            Text("GOUDANview")
                .font(.system(size: 22, weight: .semibold))
                .foregroundStyle(.primary)
                .accessibilityAddTraits(.isHeader)
            VStack(spacing: 4) {
                Text(copy.text("狗蛋 view · AI 灵动岛 · 日历待办 · 快捷提示词", "GOUDANview · AI Island · Calendar & Prompts"))
                Text(versionAndBuildLabel)
                    .monospacedDigit()
                    .textSelection(.enabled)
            }
            .font(.system(size: 12))
            .foregroundStyle(.secondary)
            .fixedSize(horizontal: false, vertical: true)
            if let buildDateLabel {
                Text(buildDateLabel)
                    .font(.system(size: 12))
                    .foregroundStyle(.secondary)
            }
        }
        .multilineTextAlignment(.center)
        .frame(maxWidth: .infinity)
        .padding(.vertical, 20)
    }

    var aboutSettings: some View {
        VStack(alignment: .leading, spacing: SettingsLayoutMetrics.sectionSpacing) {
            aboutIdentity

            settingsSection(copy.text("运行环境", "Environment")) {
                NativeSettingsCard {
                    NativeSettingsRow(
                        title: copy.text("本地桌面版", "Local desktop build"),
                        subtitle: copy.text("纯原生 macOS Swift 构建，所有待办、提示词与任务记录均保存在本机。", "Native macOS Swift build. All tasks, prompts, and activity stay local."),
                        symbol: "desktopcomputer"
                    ) {}
                    NativeSettingsDivider()
                    NativeSettingsRow(
                        title: copy.text("数据目录", "Data directory"),
                        subtitle: workbenchStore.dataDirectoryDisplayPath,
                        symbol: "folder.fill"
                    ) {
                        Button(copy.text("打开", "Open")) {
                            let path = workbenchStore.dataDirectoryPath
                            let fm = FileManager.default
                            if !fm.fileExists(atPath: path) {
                                try? fm.createDirectory(atPath: path, withIntermediateDirectories: true)
                            }
                            NSWorkspace.shared.open(URL(fileURLWithPath: path))
                        }
                        .nativeSettingsActionStyle()
                    }
                }
            }
        }
    }

    private var buildDateLabel: String? {
        guard let executableURL = Bundle.main.executableURL,
              let date = try? executableURL.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate
        else { return nil }
        let formatter = DateFormatter()
        formatter.locale = preferences.locale
        formatter.dateStyle = .medium
        formatter.timeStyle = .none
        let formatted = formatter.string(from: date)
        return copy.text("构建于 \(formatted)", "Built on \(formatted)")
    }

    private var versionAndBuildLabel: String {
        let version = Bundle.main.object(
            forInfoDictionaryKey: "CFBundleShortVersionString"
        ) as? String ?? "1.0.0"
        let build = Bundle.main.object(
            forInfoDictionaryKey: "CFBundleVersion"
        ) as? String ?? "1"
        return copy.text("版本 \(version) (\(build))", "Version \(version) (\(build))")
    }
}
