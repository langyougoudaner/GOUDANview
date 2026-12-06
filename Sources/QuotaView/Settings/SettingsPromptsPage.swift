import AppKit
import QuotaViewCore
import SwiftUI

extension SettingsView {
    var promptsSettings: some View {
        GOUDANPromptsSettingsContent(
            workbenchStore: workbenchStore,
            copy: copy
        )
    }
}

private struct GOUDANPromptsSettingsContent: View {
    @ObservedObject var workbenchStore: GOUDANWorkbenchStore
    let copy: AppCopy

    @State private var newTitle = ""
    @State private var newGroup = ""
    @State private var newContent = ""
    @State private var addToQuickMenu = true
    @State private var editingPromptID: UUID?
    @State private var editTitle = ""
    @State private var editGroup = ""
    @State private var editContent = ""

    var body: some View {
        VStack(alignment: .leading, spacing: SettingsLayoutMetrics.sectionSpacing) {
            // 1. Quick 6 prompts ordering
            sectionBlock(
                copy.text(
                    "快捷提示词顺序（\(workbenchStore.quickMenuPromptIDs.count)/\(GOUDANWorkbenchStore.maxQuickPrompts)）",
                    "Quick prompts (\(workbenchStore.quickMenuPromptIDs.count)/\(GOUDANWorkbenchStore.maxQuickPrompts))"
                )
            ) {
                NativeSettingsCard {
                    if workbenchStore.quickMenuPromptIDs.isEmpty {
                        NativeSettingsRow(
                            title: copy.text("未手动指定顺序", "Automatic order"),
                            subtitle: copy.text(
                                "将自动展示前 6 条提示词；在下方列表中打开开关即可固定到日历快捷栏与右键菜单。",
                                "Shows the first 6 prompts automatically. Toggle items below to pin."
                            ),
                            symbol: "sparkles"
                        ) {}
                    } else {
                        let pinnedList = workbenchStore.quickMenuPromptIDs.compactMap { id in
                            workbenchStore.prompts.first(where: { $0.id == id })
                        }
                        ForEach(Array(pinnedList.enumerated()), id: \.element.id) { index, prompt in
                            if index > 0 { NativeSettingsDivider() }
                            HStack(spacing: 10) {
                                Text("\(index + 1)")
                                    .font(.system(size: 12, weight: .semibold, design: .monospaced))
                                    .foregroundStyle(.secondary)
                                    .frame(width: 20)
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(prompt.title)
                                        .font(SettingsLayoutMetrics.titleFont)
                                        .lineLimit(1)
                                    Text(prompt.content)
                                        .font(SettingsLayoutMetrics.detailFont)
                                        .foregroundStyle(.secondary)
                                        .lineLimit(1)
                                }
                                Spacer(minLength: 8)
                                Button {
                                    workbenchStore.moveQuickMenuPrompt(id: prompt.id, offset: -1)
                                } label: {
                                    Image(systemName: "chevron.up")
                                }
                                .buttonStyle(.borderless)
                                .disabled(index == 0)

                                Button {
                                    workbenchStore.moveQuickMenuPrompt(id: prompt.id, offset: 1)
                                } label: {
                                    Image(systemName: "chevron.down")
                                }
                                .buttonStyle(.borderless)
                                .disabled(index == pinnedList.count - 1)

                                Button {
                                    workbenchStore.setQuickMenuPrompt(id: prompt.id, enabled: false)
                                } label: {
                                    Image(systemName: "xmark.circle.fill")
                                        .foregroundStyle(.secondary)
                                }
                                .buttonStyle(.borderless)
                                .help(copy.text("移出快捷栏", "Remove from quick prompts"))
                            }
                            .padding(.horizontal, SettingsLayoutMetrics.cardInset + 4)
                            .padding(.vertical, 10)
                        }
                    }
                }
            }

            // 2. Add new prompt
            sectionBlock(copy.text("新增提示词", "Add prompt")) {
                NativeSettingsCard {
                    VStack(alignment: .leading, spacing: 10) {
                        HStack(spacing: 10) {
                            TextField(copy.text("提示词标题（如：代码审查）", "Title"), text: $newTitle)
                                .textFieldStyle(.roundedBorder)
                            TextField(copy.text("分组（可选）", "Group (optional)"), text: $newGroup)
                                .textFieldStyle(.roundedBorder)
                                .frame(width: 140)
                        }
                        TextEditor(text: $newContent)
                            .font(.system(size: 12.5))
                            .frame(height: 76)
                            .padding(6)
                            .background(
                                RoundedRectangle(cornerRadius: 8, style: .continuous)
                                    .fill(Color.primary.opacity(0.05))
                            )
                            .overlay(
                                RoundedRectangle(cornerRadius: 8, style: .continuous)
                                    .strokeBorder(Color(nsColor: .separatorColor), lineWidth: 0.75)
                            )
                        HStack {
                            Toggle(
                                copy.text("同时加入 6 条快捷栏与右键菜单", "Pin to quick bar & right-click menu"),
                                isOn: $addToQuickMenu
                            )
                            .font(.system(size: 12))
                            .toggleStyle(.checkbox)
                            Spacer()
                            Button(copy.text("添加提示词", "Add Prompt")) {
                                if workbenchStore.addPrompt(
                                    title: newTitle,
                                    content: newContent,
                                    group: newGroup,
                                    addToQuickMenu: addToQuickMenu
                                ) != nil {
                                    newTitle = ""
                                    newGroup = ""
                                    newContent = ""
                                }
                            }
                            .nativeSettingsActionStyle()
                            .disabled(
                                newTitle.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                                    || newContent.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                            )
                        }
                    }
                    .padding(SettingsLayoutMetrics.cardInset + 4)
                }
            }

            // 3. All prompts library
            sectionBlock(copy.text("全部提示词（\(workbenchStore.prompts.count)）", "All prompts (\(workbenchStore.prompts.count))")) {
                NativeSettingsCard {
                    if workbenchStore.prompts.isEmpty {
                        NativeSettingsRow(
                            title: copy.text("暂无提示词", "No prompts yet"),
                            subtitle: copy.text("在上方新增后，悬停日历或右键图标即可一键复制。", "Add a prompt above to copy with one click."),
                            symbol: "text.bubble"
                        ) {}
                    } else {
                        ForEach(Array(workbenchStore.prompts.enumerated()), id: \.element.id) { index, prompt in
                            if index > 0 { NativeSettingsDivider() }
                            if editingPromptID == prompt.id {
                                VStack(alignment: .leading, spacing: 8) {
                                    HStack(spacing: 8) {
                                        TextField(copy.text("标题", "Title"), text: $editTitle)
                                            .textFieldStyle(.roundedBorder)
                                        TextField(copy.text("分组", "Group"), text: $editGroup)
                                            .textFieldStyle(.roundedBorder)
                                            .frame(width: 130)
                                    }
                                    TextEditor(text: $editContent)
                                        .font(.system(size: 12.5))
                                        .frame(height: 76)
                                        .padding(6)
                                        .background(RoundedRectangle(cornerRadius: 8).fill(Color.primary.opacity(0.05)))
                                    HStack {
                                        Spacer()
                                        Button(copy.text("取消", "Cancel")) { editingPromptID = nil }
                                            .nativeSettingsActionStyle()
                                        Button(copy.text("保存", "Save")) {
                                            workbenchStore.updatePrompt(
                                                id: prompt.id,
                                                title: editTitle,
                                                content: editContent,
                                                group: editGroup
                                            )
                                            editingPromptID = nil
                                        }
                                        .nativeSettingsActionStyle()
                                    }
                                }
                                .padding(SettingsLayoutMetrics.cardInset + 4)
                            } else {
                                let isQuick = workbenchStore.isQuickMenuPrompt(prompt)
                                HStack(spacing: 10) {
                                    VStack(alignment: .leading, spacing: 3) {
                                        HStack(spacing: 6) {
                                            Text(prompt.title)
                                                .font(SettingsLayoutMetrics.titleFont)
                                                .lineLimit(1)
                                            if !prompt.group.isEmpty {
                                                Text(prompt.group)
                                                    .font(.system(size: 10.5, weight: .medium))
                                                    .foregroundStyle(.secondary)
                                                    .padding(.horizontal, 6)
                                                    .padding(.vertical, 2)
                                                    .background(Color.primary.opacity(0.07), in: Capsule())
                                            }
                                        }
                                        Text(prompt.content)
                                            .font(SettingsLayoutMetrics.detailFont)
                                            .foregroundStyle(.secondary)
                                            .lineLimit(2)
                                    }
                                    Spacer(minLength: 8)

                                    Toggle("", isOn: Binding(
                                        get: { isQuick },
                                        set: { workbenchStore.setQuickMenuPrompt(id: prompt.id, enabled: $0) }
                                    ))
                                    .labelsHidden()
                                    .toggleStyle(.switch)
                                    .controlSize(.mini)
                                    .disabled(!isQuick && workbenchStore.quickMenuPromptIDs.count >= GOUDANWorkbenchStore.maxQuickPrompts)
                                    .help(copy.text("加入/移出 6 条快捷栏", "Toggle quick prompt slot"))

                                    Button(copy.text("复制", "Copy")) {
                                        workbenchStore.copyPrompt(prompt)
                                    }
                                    .nativeSettingsActionStyle()

                                    Button {
                                        editingPromptID = prompt.id
                                        editTitle = prompt.title
                                        editGroup = prompt.group
                                        editContent = prompt.content
                                    } label: {
                                        Image(systemName: "pencil")
                                    }
                                    .buttonStyle(.borderless)
                                    .help(copy.text("编辑", "Edit"))

                                    Button(role: .destructive) {
                                        workbenchStore.deletePrompt(id: prompt.id)
                                    } label: {
                                        Image(systemName: "trash")
                                            .foregroundStyle(.red.opacity(0.82))
                                    }
                                    .buttonStyle(.borderless)
                                    .help(copy.text("删除", "Delete"))
                                }
                                .padding(.horizontal, SettingsLayoutMetrics.cardInset + 4)
                                .padding(.vertical, 10)
                            }
                        }
                    }
                }
            }

            // 4. Copy sound feedback
            sectionBlock(copy.text("复制反馈音效", "Copy sound")) {
                NativeSettingsCard {
                    NativeSettingsRow(
                        title: copy.text("复制时播放系统提示音", "Play sound on copy"),
                        subtitle: copy.text("使用 macOS 原生提示音", "Uses macOS system sound"),
                        symbol: "speaker.wave.2.fill"
                    ) {
                        Toggle("", isOn: Binding(
                            get: { workbenchStore.soundEnabled },
                            set: { workbenchStore.setSoundEnabled($0) }
                        ))
                        .labelsHidden()
                        .toggleStyle(.switch)
                        .controlSize(.mini)
                    }

                    if workbenchStore.soundEnabled {
                        NativeSettingsDivider()
                        NativeSettingsRow(
                            title: copy.text("提示音", "Sound effect"),
                            subtitle: copy.text("选择后即时试听", "Auditions immediately"),
                            symbol: "music.note"
                        ) {
                            Picker("", selection: Binding(
                                get: { workbenchStore.soundEffectName },
                                set: {
                                    workbenchStore.setSoundEffectName($0)
                                    workbenchStore.auditionSound()
                                }
                            )) {
                                ForEach(GOUDANWorkbenchStore.systemSoundNames, id: \.self) { name in
                                    Text(name).tag(name)
                                }
                            }
                            .labelsHidden()
                            .frame(width: 120)
                        }
                    }
                }
            }

            // 5. Recent copy history
            if !workbenchStore.copyHistory.isEmpty {
                sectionBlock(copy.text("最近复制历史", "Recent copy history")) {
                    NativeSettingsCard {
                        ForEach(Array(workbenchStore.copyHistory.prefix(6).enumerated()), id: \.element.id) { index, entry in
                            if index > 0 { NativeSettingsDivider() }
                            HStack(spacing: 10) {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(entry.promptTitle).font(SettingsLayoutMetrics.titleFont).lineLimit(1)
                                    Text(entry.promptContent).font(SettingsLayoutMetrics.detailFont).foregroundStyle(.secondary).lineLimit(1)
                                }
                                Spacer()
                                Button(copy.text("再次复制", "Copy")) {
                                    workbenchStore.copyPrompt(PromptItem(title: entry.promptTitle, content: entry.promptContent))
                                }
                                .nativeSettingsActionStyle()
                            }
                            .padding(.horizontal, SettingsLayoutMetrics.cardInset + 4)
                            .padding(.vertical, 9)
                        }
                        NativeSettingsDivider()
                        HStack {
                            Spacer()
                            Button(copy.text("清除复制历史", "Clear History"), role: .destructive) {
                                workbenchStore.clearCopyHistory()
                            }
                            .nativeSettingsActionStyle()
                        }
                        .padding(.horizontal, SettingsLayoutMetrics.cardInset + 4)
                        .padding(.vertical, 8)
                    }
                }
            }
        }
    }

    private func sectionBlock<Content: View>(_ title: String, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: SettingsLayoutMetrics.headingSpacing) {
            Text(title)
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(.primary)
                .padding(.leading, SettingsLayoutMetrics.cardInset)
            content()
        }
    }
}
