import AppKit
import Foundation

enum CalendarGlassStyle: String, Codable, CaseIterable {
    case regular
    case clear
}

/// Independent persistence model for GOUDANview's calendar tasks and quick prompts.
/// Never overwrites or modifies Desktop Sentry's Application Support files.
struct GOUDANWorkbenchEnvelope: Codable, Equatable {
    var schemaVersion: Int = 1
    var tasks: [TaskItem] = []
    var prompts: [PromptItem] = []
    var quickMenuPromptIDs: [UUID] = []
    var copyHistory: [CopyHistoryEntry] = []
    var soundEnabled: Bool = true
    var soundEffectName: String = "Pop"
    var calendarAppearanceRaw: String = V5AppearancePreference.dark.rawValue
    var calendarGlassStyleRaw: String = CalendarGlassStyle.regular.rawValue
    var calendarGlassOpacity: Double = 0.46

    init() {}

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        schemaVersion = try c.decodeIfPresent(Int.self, forKey: .schemaVersion) ?? 1
        tasks = try c.decode([TaskItem].self, forKey: .tasks)
        prompts = try c.decode([PromptItem].self, forKey: .prompts)
        quickMenuPromptIDs = try c.decodeIfPresent([UUID].self, forKey: .quickMenuPromptIDs) ?? []
        copyHistory = try c.decodeIfPresent([CopyHistoryEntry].self, forKey: .copyHistory) ?? []
        soundEnabled = try c.decodeIfPresent(Bool.self, forKey: .soundEnabled) ?? true
        soundEffectName = try c.decodeIfPresent(String.self, forKey: .soundEffectName) ?? "Pop"
        calendarAppearanceRaw = try c.decodeIfPresent(String.self, forKey: .calendarAppearanceRaw) ?? V5AppearancePreference.dark.rawValue
        calendarGlassStyleRaw = try c.decodeIfPresent(String.self, forKey: .calendarGlassStyleRaw) ?? CalendarGlassStyle.regular.rawValue
        calendarGlassOpacity = try c.decodeIfPresent(Double.self, forKey: .calendarGlassOpacity) ?? 0.46
    }
}

/// Read-only decoder matching Desktop Sentry's legacy `data.json` layout for safe one-click import.
private struct LegacyDesktopSentryEnvelope: Decodable {
    var tasks: [TaskItem] = []
    var prompts: [PromptItem] = []
    var quickMenuPromptIDs: [UUID] = []
    var copyHistory: [CopyHistoryEntry] = []

    enum CodingKeys: String, CodingKey {
        case tasks, prompts, quickMenuPromptIDs, copyHistory
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        tasks = try c.decodeIfPresent([TaskItem].self, forKey: .tasks) ?? []
        prompts = try c.decodeIfPresent([PromptItem].self, forKey: .prompts) ?? []
        quickMenuPromptIDs = try c.decodeIfPresent([UUID].self, forKey: .quickMenuPromptIDs) ?? []
        copyHistory = try c.decodeIfPresent([CopyHistoryEntry].self, forKey: .copyHistory) ?? []
    }
}

private extension JSONDecoder {
    /// Decodes both ISO-8601 strings (GOUDANview & V5 metadata) and Apple
    /// ReferenceDate numeric timestamps (legacy Desktop Sentry `data.json`).
    static func makeGoudanCompatible() -> JSONDecoder {
        let decoder = JSONDecoder()
        let isoWithFractional = ISO8601DateFormatter()
        isoWithFractional.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        let isoStandard = ISO8601DateFormatter()
        isoStandard.formatOptions = [.withInternetDateTime]

        decoder.dateDecodingStrategy = .custom { singleDecoder in
            let container = try singleDecoder.singleValueContainer()
            if let seconds = try? container.decode(Double.self) {
                return Date(timeIntervalSinceReferenceDate: seconds)
            }
            let text = try container.decode(String.self)
            if let parsed = isoWithFractional.date(from: text) ?? isoStandard.date(from: text) {
                return parsed
            }
            throw DecodingError.dataCorruptedError(
                in: container,
                debugDescription: "Unsupported date value: \(text)"
            )
        }
        return decoder
    }
}

// 初始化后只在串行 ioQueue 上读写。用最后成功落盘的值判断变更，
// 这样快速编辑后撤销、排队中的旧保存和退出补写都走同一套判断。
private final class WorkbenchDiskState: @unchecked Sendable {
    typealias Metadata = [UUID: V5TaskMetadata]
    var envelope = GOUDANWorkbenchEnvelope()
    var metadata: Metadata = [:]
    var mainBytes: Data?
    var metaBytes: Data?

    static func read(_ url: URL) throws -> Data? {
        do { return try Data(contentsOf: url) }
        catch CocoaError.fileReadNoSuchFile { return nil }
    }

    func save(_ next: GOUDANWorkbenchEnvelope, _ nextMeta: Metadata, main: URL, meta: URL) throws {
        let mainChanged = next != envelope
        let metaChanged = nextMeta != metadata
        guard mainChanged || metaChanged else { return }
        // 外部修复、删除或另一实例写入后，不能再用启动时的旧快照覆盖。
        guard try Self.read(main) == mainBytes, try Self.read(meta) == metaBytes else {
            throw CocoaError(.fileWriteFileExists)
        }
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        let mainData = mainChanged ? try encoder.encode(next) : nil
        let metaData = metaChanged ? try encoder.encode(V5TaskMetadataStore.Envelope(tasks: nextMeta)) : nil
        try FileManager.default.createDirectory(at: main.deletingLastPathComponent(), withIntermediateDirectories: true)
        // 两个备份都准备好才替换原件，副文件备份失败时不能先更新主文件。
        if let mainData { try Self.backUp(main, valid: mainBytes ?? mainData) }
        if let metaData { try Self.backUp(meta, valid: metaBytes ?? metaData) }
        if let mainData {
            try mainData.write(to: main, options: .atomic)
            mainBytes = mainData
            envelope = next
        }
        if let metaData {
            try metaData.write(to: meta, options: .atomic)
            metaBytes = metaData
            metadata = nextMeta
        }
    }

    private static func backUp(_ file: URL, valid: Data) throws {
        let backup = file.appendingPathExtension("bak")
        // 首次保存也留一份可恢复数据。备份失败时保留原件，下次继续尝试。
        if try read(backup) != valid {
            try valid.write(to: backup, options: .atomic)
        }
    }
}

@MainActor
final class GOUDANWorkbenchStore: ObservableObject {
    static let maxQuickPrompts = 6
    static let systemSoundNames: [String] = [
        "Pop", "Glass", "Tink", "Purr", "Hero", "Blow", "Bottle", "Frog", "Funk", "Morse", "Ping", "Submarine"
    ]

    @Published private(set) var tasks: [TaskItem] = []
    @Published private(set) var v5Metadata: [UUID: V5TaskMetadata] = [:]
    @Published private(set) var prompts: [PromptItem] = []
    @Published private(set) var quickMenuPromptIDs: [UUID] = []
    @Published private(set) var copyHistory: [CopyHistoryEntry] = []
    @Published var soundEnabled: Bool = true
    @Published var soundEffectName: String = "Pop"
    @Published var calendarAppearance: V5AppearancePreference = .dark
    @Published var calendarGlassStyle: CalendarGlassStyle = .regular
    @Published var calendarGlassOpacity: Double = 0.46

    @Published private(set) var lastCopiedPromptID: UUID?
    @Published private(set) var lastCopiedMessage: String?

    let isPreviewMode: Bool
    private let dataDirectoryURL: URL
    private let workbenchFileURL: URL
    private let metadataStore: V5TaskMetadataStore
    private let reminderScheduler: V5TaskNotificationScheduler?
    enum LoadState { case firstLaunch, loaded, failed }
    private(set) var loadState: LoadState = .firstLaunch
    private let disk = WorkbenchDiskState()
    var onSaveFailure: ((String) -> Void)?
    private let ioQueue = DispatchQueue(label: "com.goudanview.workbench-io", qos: .utility)
    private var saveWorkItem: DispatchWorkItem?
    private var copyToastWorkItem: DispatchWorkItem?

    var onTasksOrPromptsChanged: (() -> Void)?

    init(isPreviewMode: Bool = false, dataDirectory: URL? = nil) {
        // 独立资料目录不能清掉正式应用的系统提醒。
        reminderScheduler = dataDirectory == nil ? V5TaskNotificationScheduler() : nil
        self.isPreviewMode = isPreviewMode
        let base = dataDirectory ?? FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("GOUDANview", isDirectory: true)
        self.dataDirectoryURL = base
        self.workbenchFileURL = base.appendingPathComponent("workbench.json")
        self.metadataStore = V5TaskMetadataStore(fileURL: base.appendingPathComponent("task-calendar-v5.json"))

        if isPreviewMode {
            loadPreviewSamples()
        } else {
            loadFromDisk()
        }
    }

    var dataDirectoryPath: String { dataDirectoryURL.path }
    var dataDirectoryDisplayPath: String {
        let home = FileManager.default.homeDirectoryForCurrentUser.path
        if dataDirectoryURL.path.hasPrefix(home) {
            return "~" + dataDirectoryURL.path.dropFirst(home.count)
        }
        return dataDirectoryURL.path
    }

    var desktopSentryLegacyDataExists: Bool {
        FileManager.default.fileExists(atPath: Self.desktopSentryDataURL.path)
    }

    private static var desktopSentryDirectoryURL: URL {
        FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("DesktopSentry", isDirectory: true)
    }

    private static var desktopSentryDataURL: URL {
        desktopSentryDirectoryURL.appendingPathComponent("data.json")
    }

    private static var desktopSentryV5URL: URL {
        desktopSentryDirectoryURL.appendingPathComponent("task-calendar-v5.json")
    }

    // MARK: - Quick prompts

    var quickMenuPrompts: [PromptItem] {
        let byID = Dictionary(uniqueKeysWithValues: prompts.map { ($0.id, $0) })
        let explicit = quickMenuPromptIDs.compactMap { byID[$0] }
        if !explicit.isEmpty {
            return Array(explicit.prefix(Self.maxQuickPrompts))
        }
        return Array(
            prompts
                .sorted { ($0.sortOrder, $0.title) < ($1.sortOrder, $1.title) }
                .prefix(Self.maxQuickPrompts)
        )
    }

    func isQuickMenuPrompt(_ prompt: PromptItem) -> Bool {
        quickMenuPromptIDs.contains(prompt.id)
    }

    func setQuickMenuPrompt(id: UUID, enabled: Bool) {
        if enabled {
            guard !quickMenuPromptIDs.contains(id), quickMenuPromptIDs.count < Self.maxQuickPrompts else { return }
            quickMenuPromptIDs.append(id)
        } else {
            quickMenuPromptIDs.removeAll { $0 == id }
        }
        scheduleSave()
        onTasksOrPromptsChanged?()
    }

    func moveQuickMenuPrompt(id: UUID, offset: Int) {
        guard let index = quickMenuPromptIDs.firstIndex(of: id) else { return }
        let target = index + offset
        guard quickMenuPromptIDs.indices.contains(target) else { return }
        let item = quickMenuPromptIDs.remove(at: index)
        quickMenuPromptIDs.insert(item, at: target)
        scheduleSave()
        onTasksOrPromptsChanged?()
    }

    // MARK: - Prompt CRUD

    @discardableResult
    func addPrompt(title: String, content: String, group: String = "", addToQuickMenu: Bool = false) -> PromptItem? {
        let trimmedTitle = title.trimmingCharacters(in: .whitespacesAndNewlines)
        let trimmedContent = content.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedTitle.isEmpty, !trimmedContent.isEmpty else { return nil }
        let nextOrder = (prompts.map(\.sortOrder).max() ?? -1) + 1
        let item = PromptItem(
            title: trimmedTitle,
            content: trimmedContent,
            group: group.trimmingCharacters(in: .whitespacesAndNewlines),
            sortOrder: nextOrder
        )
        prompts.append(item)
        if addToQuickMenu && quickMenuPromptIDs.count < Self.maxQuickPrompts {
            quickMenuPromptIDs.append(item.id)
        }
        scheduleSave()
        onTasksOrPromptsChanged?()
        return item
    }

    func updatePrompt(id: UUID, title: String, content: String, group: String) {
        guard let idx = prompts.firstIndex(where: { $0.id == id }) else { return }
        let trimmedTitle = title.trimmingCharacters(in: .whitespacesAndNewlines)
        let trimmedContent = content.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedTitle.isEmpty, !trimmedContent.isEmpty else { return }
        prompts[idx].title = trimmedTitle
        prompts[idx].content = trimmedContent
        prompts[idx].group = group.trimmingCharacters(in: .whitespacesAndNewlines)
        scheduleSave()
        onTasksOrPromptsChanged?()
    }

    func deletePrompt(id: UUID) {
        prompts.removeAll { $0.id == id }
        quickMenuPromptIDs.removeAll { $0 == id }
        scheduleSave()
        onTasksOrPromptsChanged?()
    }

    // MARK: - Copy with feedback

    func copyPrompt(_ prompt: PromptItem) {
        let pb = NSPasteboard.general
        pb.clearContents()
        pb.setString(prompt.content, forType: .string)

        copyHistory.insert(
            CopyHistoryEntry(promptTitle: prompt.title, promptContent: prompt.content),
            at: 0
        )
        if copyHistory.count > 30 {
            copyHistory = Array(copyHistory.prefix(30))
        }
        scheduleSave()

        if soundEnabled {
            let soundName = soundEffectName
            DispatchQueue.global(qos: .userInitiated).async {
                if let sound = NSSound(named: soundName) { sound.play() }
                else { NSSound.beep() }
            }
        }

        lastCopiedPromptID = prompt.id
        lastCopiedMessage = "已复制 · \(prompt.title)"
        copyToastWorkItem?.cancel()
        let work = DispatchWorkItem { [weak self] in
            self?.lastCopiedPromptID = nil
            self?.lastCopiedMessage = nil
        }
        copyToastWorkItem = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.35, execute: work)
    }

    func clearCopyHistory() {
        copyHistory.removeAll()
        scheduleSave()
    }

    func setSoundEnabled(_ enabled: Bool) {
        soundEnabled = enabled
        scheduleSave()
    }

    func setSoundEffectName(_ name: String) {
        soundEffectName = name
        scheduleSave()
    }

    func setCalendarAppearance(_ appearance: V5AppearancePreference) {
        guard calendarAppearance != appearance else { return }
        calendarAppearance = appearance
        scheduleSave()
    }

    func setCalendarGlassStyle(_ style: CalendarGlassStyle) {
        guard calendarGlassStyle != style else { return }
        calendarGlassStyle = style
        scheduleSave()
    }

    func setCalendarGlassOpacity(_ value: Double) {
        let clamped = min(0.75, max(0.0, value))
        guard abs(calendarGlassOpacity - clamped) > 0.001 else { return }
        calendarGlassOpacity = clamped
        scheduleSave()
    }

    func auditionSound() {
        let name = soundEffectName
        DispatchQueue.global(qos: .userInitiated).async {
            if let sound = NSSound(named: name) { sound.play() }
            else { NSSound.beep() }
        }
    }

    // MARK: - V5 calendar mutation bridge

    func applyCalendarMutation(tasks updatedTasks: [TaskItem], metadata updatedMetadata: [UUID: V5TaskMetadata]) {
        self.tasks = updatedTasks
        self.v5Metadata = updatedMetadata
        syncReminders(requestAuthorizationIfNeeded: true)
        scheduleSave()
        onTasksOrPromptsChanged?()
    }

    var activeTaskCount: Int { tasks.filter { !$0.isCompleted && $0.deletedAt == nil }.count }
    var completedTaskCount: Int { tasks.filter { $0.isCompleted && $0.deletedAt == nil }.count }

    // MARK: - One-click read-only import from Desktop Sentry

    func importFromDesktopSentry() -> String {
        guard !isPreviewMode else {
            return "预览模式不读取真实桌面哨兵数据。"
        }
        guard loadState != .failed else { return "工作台读取失败，已暂停导入以保护原件。" }
        guard FileManager.default.fileExists(atPath: Self.desktopSentryDataURL.path) else {
            return "未找到桌面哨兵数据目录（~/Library/Application Support/DesktopSentry/data.json）。"
        }

        do {
            let rawData = try Data(contentsOf: Self.desktopSentryDataURL)
            let decoder = JSONDecoder.makeGoudanCompatible()
            let legacy = try decoder.decode(LegacyDesktopSentryEnvelope.self, from: rawData)

            let legacyV5Store = V5TaskMetadataStore(fileURL: Self.desktopSentryV5URL)
            let legacyMeta = (try? legacyV5Store.load()) ?? [:]

            let existingTaskIDs = Set(tasks.map(\.id))
            let newTasks = legacy.tasks.filter { !existingTaskIDs.contains($0.id) }
            tasks.append(contentsOf: newTasks)

            var mergedMeta = v5Metadata
            for (taskID, meta) in legacyMeta where mergedMeta[taskID] == nil {
                mergedMeta[taskID] = meta
            }
            v5Metadata = V5TaskMetadataMigration.merge(
                tasks: tasks,
                existing: mergedMeta,
                defaultDate: Date(),
                calendar: .autoupdatingCurrent
            )

            let existingPromptIDs = Set(prompts.map(\.id))
            let newPrompts = legacy.prompts.filter { !existingPromptIDs.contains($0.id) }
            prompts.append(contentsOf: newPrompts)

            for qid in legacy.quickMenuPromptIDs {
                if !quickMenuPromptIDs.contains(qid),
                   quickMenuPromptIDs.count < Self.maxQuickPrompts,
                   prompts.contains(where: { $0.id == qid }) {
                    quickMenuPromptIDs.append(qid)
                }
            }

            syncReminders(requestAuthorizationIfNeeded: false)
            guard saveImmediately() else { return "导入内容未能完整保存，请检查资料目录。" }
            onTasksOrPromptsChanged?()
            return "已从桌面哨兵只读导入 \(newTasks.count) 条新待办、\(newPrompts.count) 条新提示词（原数据未改动）。"
        } catch {
            return "读取桌面哨兵数据失败：\(error.localizedDescription)"
        }
    }

    // MARK: - Persistence

    private func loadFromDisk() {
        let loadedEnvelope: GOUDANWorkbenchEnvelope
        let loadedMeta: WorkbenchDiskState.Metadata
        do {
            let main = try WorkbenchDiskState.read(workbenchFileURL)
            let meta = try WorkbenchDiskState.read(metadataStore.fileURL)
            // 有备份却找不到原件时，也要保护最后一份可恢复的资料。
            if main == nil && (meta != nil || FileManager.default.fileExists(atPath: workbenchFileURL.appendingPathExtension("bak").path)) {
                throw CocoaError(.fileReadNoSuchFile)
            }
            if meta == nil && FileManager.default.fileExists(atPath: metadataStore.fileURL.appendingPathExtension("bak").path) {
                throw CocoaError(.fileReadNoSuchFile)
            }
            let decoder = JSONDecoder.makeGoudanCompatible()
            loadedEnvelope = try main.map { try decoder.decode(GOUDANWorkbenchEnvelope.self, from: $0) } ?? .init()
            let companion = try meta.map { try decoder.decode(V5TaskMetadataStore.Envelope.self, from: $0) }
            guard loadedEnvelope.schemaVersion == 1, (companion?.schemaVersion ?? 1) == 1,
                  Set(loadedEnvelope.tasks.map(\.id)).count == loadedEnvelope.tasks.count,
                  Set(loadedEnvelope.prompts.map(\.id)).count == loadedEnvelope.prompts.count else {
                throw CocoaError(.fileReadCorruptFile)
            }
            loadedMeta = companion?.tasks ?? [:]
            disk.mainBytes = main
            disk.metaBytes = meta
            loadState = main == nil ? .firstLaunch : .loaded
        } catch {
            loadState = .failed
            NSLog("[GOUDANWorkbenchStore] load failed: %@", error.localizedDescription)
            return
        }
        self.tasks = loadedEnvelope.tasks
        self.prompts = loadedEnvelope.prompts
        self.quickMenuPromptIDs = loadedEnvelope.quickMenuPromptIDs
        self.copyHistory = loadedEnvelope.copyHistory
        self.soundEnabled = loadedEnvelope.soundEnabled
        self.soundEffectName = loadedEnvelope.soundEffectName
        self.calendarAppearance = V5AppearancePreference(rawValue: loadedEnvelope.calendarAppearanceRaw) ?? .dark
        self.calendarGlassStyle = CalendarGlassStyle(rawValue: loadedEnvelope.calendarGlassStyleRaw) ?? .regular
        self.calendarGlassOpacity = min(0.75, max(0.0, loadedEnvelope.calendarGlassOpacity))

        self.v5Metadata = V5TaskMetadataMigration.merge(
            tasks: loadedEnvelope.tasks,
            existing: loadedMeta,
            defaultDate: Date(),
            calendar: .autoupdatingCurrent
        )
        disk.envelope = makeEnvelope()
        disk.metadata = v5Metadata
        syncReminders(requestAuthorizationIfNeeded: false)
    }

    private func loadPreviewSamples() {
        let p1 = PromptItem(
            title: "代码审查",
            content: "请先只读审查当前改动，指出边界风险与回归点，先不修改代码。",
            group: "开发",
            sortOrder: 0
        )
        let p2 = PromptItem(
            title: "简洁中文总结",
            content: "请用简单的大白话中文总结当前进度、发现的问题以及下一步最小改动。",
            group: "沟通",
            sortOrder: 1
        )
        let p3 = PromptItem(
            title: "先讨论再执行",
            content: "先别改代码，先说说你的理解和方案，我确认后再开始。",
            group: "工作流",
            sortOrder: 2
        )
        let p4 = PromptItem(
            title: "精准定位 Bug",
            content: "先复现失败，给出最小可复现证据，再做最小改动修复。",
            group: "开发",
            sortOrder: 3
        )
        prompts = [p1, p2, p3, p4]
        quickMenuPromptIDs = [p1.id, p2.id, p3.id, p4.id]
    }

    private func syncReminders(requestAuthorizationIfNeeded: Bool) {
        guard !isPreviewMode, loadState != .failed else { return }
        let reminders = V5TaskReminderPlanner.pendingRequests(tasks: tasks, metadata: v5Metadata)
        reminderScheduler?.sync(
            reminders,
            requestAuthorizationIfNeeded: requestAuthorizationIfNeeded && !reminders.isEmpty
        )
    }

    private func makeEnvelope() -> GOUDANWorkbenchEnvelope {
        var env = GOUDANWorkbenchEnvelope()
        env.tasks = tasks
        env.prompts = prompts
        env.quickMenuPromptIDs = quickMenuPromptIDs
        env.copyHistory = copyHistory
        env.soundEnabled = soundEnabled
        env.soundEffectName = soundEffectName
        env.calendarAppearanceRaw = calendarAppearance.rawValue
        env.calendarGlassStyleRaw = calendarGlassStyle.rawValue
        env.calendarGlassOpacity = calendarGlassOpacity
        return env
    }

    func scheduleSave() {
        guard !isPreviewMode, loadState != .failed else { return }
        saveWorkItem?.cancel()
        let work = DispatchWorkItem { [weak self] in
            guard let self else { return }
            self.saveWorkItem = nil
            let snapshot = self.makeEnvelope()
            let metadata = self.v5Metadata
            self.ioQueue.async { [disk = self.disk, main = self.workbenchFileURL, meta = self.metadataStore.fileURL, weak self] in
                do { try disk.save(snapshot, metadata, main: main, meta: meta) }
                catch {
                    DispatchQueue.main.async { [weak self] in self?.reportFailure(error) }
                }
            }
        }
        saveWorkItem = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.35, execute: work)
    }

    @discardableResult
    func saveImmediately() -> Bool {
        guard !isPreviewMode, loadState != .failed else { return false }
        saveWorkItem?.cancel()
        saveWorkItem = nil
        let snapshot = makeEnvelope()
        let metadata = v5Metadata
        do {
            try ioQueue.sync {
                try disk.save(snapshot, metadata, main: workbenchFileURL, meta: metadataStore.fileURL)
            }
            return true
        } catch {
            reportFailure(error)
            return false
        }
    }

    private func reportFailure(_ error: Error) {
        NSLog("[GOUDANWorkbenchStore] save failed: %@", error.localizedDescription)
        onSaveFailure?(error.localizedDescription)
    }
}
