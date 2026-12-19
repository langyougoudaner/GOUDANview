import AppKit
import Combine
import Foundation
import QuotaViewCore

@MainActor
enum IslandScreenSelection {
    static func identifier(_ screen: NSScreen) -> String {
        guard let number = screen.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber,
              let uuid = CGDisplayCreateUUIDFromDisplayID(number.uint32Value)?.takeRetainedValue() else { return "" }
        return CFUUIDCreateString(nil, uuid) as String
    }

    static func resolvedID(followsFocus: Bool, fixedID: String, focusedID: String?, available: [String]) -> String? {
        if followsFocus, let focusedID, available.contains(focusedID) { return focusedID }
        if !followsFocus, available.contains(fixedID) { return fixedID }
        return available.first
    }

    static func target(followsFocus: Bool, fixedID: String, previous: NSScreen?) -> NSScreen? {
        let screens = NSScreen.screens
        guard screens.count > 1 else { return screens.first }
        var focused: NSScreen?
        if followsFocus {
            if NSWorkspace.shared.frontmostApplication?.processIdentifier == ProcessInfo.processInfo.processIdentifier {
                focused = previous
            } else if let pid = NSWorkspace.shared.frontmostApplication?.processIdentifier,
                      let windows = CGWindowListCopyWindowInfo([.optionOnScreenOnly, .excludeDesktopElements], kCGNullWindowID) as? [[String: Any]],
                      let entry = windows.first(where: {
                          ($0[kCGWindowOwnerPID as String] as? NSNumber)?.int32Value == pid &&
                          ($0[kCGWindowLayer as String] as? NSNumber)?.intValue == 0 &&
                          (($0[kCGWindowAlpha as String] as? NSNumber)?.doubleValue ?? 1) > 0
                      }),
                      let dictionary = entry[kCGWindowBounds as String] as? NSDictionary,
                      let bounds = CGRect(dictionaryRepresentation: dictionary) {
                let geometries = screens.compactMap { screen -> CodexActivityScreenLocator.DisplayGeometry? in
                    guard let id = screen.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber else { return nil }
                    return .init(id: id.uint32Value, bounds: CGDisplayBounds(id.uint32Value))
                }
                let id = CodexActivityScreenLocator.bestDisplayID(windowBounds: [bounds], displays: geometries)
                focused = screens.first { ($0.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber)?.uint32Value == id }
            }
            focused = focused ?? previous ?? NSScreen.main
        }
        let id = resolvedID(followsFocus: followsFocus, fixedID: fixedID,
                            focusedID: focused.map(identifier), available: screens.map(identifier))
        return screens.first { identifier($0) == id } ?? screens.first
    }
}

/// Only commit a new display after a continuous dwell outside any interaction.
struct IslandPointerScreenDwell {
    private var candidate: String?
    private var since: TimeInterval = 0
    var deadline: TimeInterval? { candidate == nil ? nil : since + 0.15 }
    mutating func reset() { candidate = nil }
    mutating func destination(pointer: String?, current: String?, blocked: Bool, now: TimeInterval) -> String? {
        guard !blocked, let pointer, pointer != current else { reset(); return nil }
        guard candidate == pointer else { candidate = pointer; since = now; return nil }
        guard now >= since + 0.15 else { return nil }
        reset()
        return pointer
    }
}

@MainActor
final class IslandSession {
    var onWake: (() -> Void)?
    var onSuspensionChanged: ((Bool) -> Void)?
    let model = IslandLiveStore(archiveDefaults: .standard)
    let board: IslandBoardController
    private var clock: Timer?
    private var minuteTick: DispatchWorkItem?
    private var focusCheck: DispatchWorkItem?
    private var contentRefresh: DispatchWorkItem?
    private var stateRefresh: DispatchWorkItem?
    private var followsFocus = false
    private var followsPointer = false
    private var pointerCheck: DispatchWorkItem?
    private var pointerDeadline: TimeInterval?
    private var pointerScreens: [(screen: NSScreen, id: String)] = []
    private var pointerDwell = IslandPointerScreenDwell()
    private var fixedScreenID = ""
    private var enabled = false
    private var english = false
    private var language: AppPreferences.Language?
    private var remaining: Int?
    private var weeklyRemaining: Int?
    private var quotaResetsAt: Date?
    private var savedCodexStatistics: CodexTokenStatistics?
    private var usageSnapshot: CurrentCodexPresentation?
    private var usageState: IslandUsagePresentation.State = .loading
    private var usageOptions = IslandUsageOptions()
    private var cardOptions = IslandTaskCardOptions()
    private var automaticPopupEnabled = true
    private var automaticPopupDuration = AppPreferences.CodexActivityAutomaticPopupTiming.defaultDuration
    private var expandedWidth = AppPreferences.IslandExpandedWidth.defaultValue
    private var islandFloatingUsageEnabled = true
    private var islandGlassDegree = AppPreferences.IslandGlassDegree.defaultValue
    private var islandGlassTint = AppPreferences.IslandGlassTint.defaultValue
    private var islandMaterial: AppPreferences.IslandMaterial = .liquidGlass
    private var islandGlassAppearance: AppPreferences.IslandGlassAppearance = .dark
    private var progressEffect: AppPreferences.CodexActivityProgressEffect = .dropField
    private enum PauseReason { case screenLock, displaySleep, systemSleep }
    private var pauses: Set<PauseReason> = []
    private var locked: Bool { !pauses.isEmpty }
    private var observations: [NSObjectProtocol] = []
    private var lockObservations: [NSObjectProtocol] = []
    private var privacy = false
    private var backgroundMemorySnapshots: [CodexActivitySnapshot] = []
    var agentTokenDays: [IslandAgentProvider: [DailyTokenActivity]] = [:] {
        didSet { if oldValue != agentTokenDays { refresh() } }
    }
    var agentQuotas: [IslandAgentProvider: AgentQuotaState] = [:] {
        didSet { if oldValue != agentQuotas { refresh() } }
    }
    var antigravityUsage: AntigravityUsage? {
        didSet { if oldValue != antigravityUsage { refresh() } }
    }
    var claudeUsage: IslandClaudeUsage? {
        didSet {
            guard claudeUsage != oldValue, stateRefresh == nil else { return }
            let work = DispatchWorkItem { [weak self] in self?.stateRefresh = nil; self?.refresh() }
            stateRefresh = work
            DispatchQueue.main.async(execute: work)
        }
    }
    init(presentsWindows: Bool = true) {
        board = IslandBoardController(presentsWindows: presentsWindows)
        board.onPointerEvent = { [weak self] type in
            guard let self, enabled, !locked, pointerScreens.count > 1 else { return }
            if followsPointer {
                trackPointerScreen()
            } else if followsFocus && (type == .leftMouseUp || type == .rightMouseUp) {
                followActiveWindow()
            }
        }
        board.onSelect = { [weak self] in self?.model.select($0) }
        board.state.onArchive = { [weak self] in self?.model.archiveFromIsland($0) }
        board.onConfirmation = { [weak self] id, rid, decision in self?.model.submit(id, requestID: rid, decision: decision) }
        board.onClaimConfirmation = { [weak self] id, rid in self?.model.claimConfirmation(taskID: id, requestID: rid) }
        board.onDismissConfirmation = { [weak self] id, rid in self?.model.dismissConfirmation(taskID: id, requestID: rid) }
        board.state.onNextRequest = { [weak self] in self?.model.nextRequest($0) }
        model.onChange = { [weak self] in self?.refresh() }
        model.onPublicChange = { [weak self] in
            guard let self, enabled, !locked, contentRefresh == nil else { return }
            let work = DispatchWorkItem { [weak self] in self?.contentRefresh = nil; self?.refresh() }
            contentRefresh = work; DispatchQueue.main.asyncAfter(deadline: .now() + (board.state.compact ? 0.5 : 0.1), execute: work)
        }
        observations.append(NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.accessibilityDisplayOptionsDidChangeNotification, object: nil, queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated { self?.refresh() }
        })
        let distributed = DistributedNotificationCenter.default()
        for (name, value) in [("com.apple.screenIsLocked", true), ("com.apple.screenIsUnlocked", false)] {
            lockObservations.append(distributed.addObserver(forName: .init(name), object: nil, queue: .main) { [weak self] _ in
                MainActor.assumeIsolated { self?.setPaused(.screenLock, value) }
            })
        }
        let center = NSWorkspace.shared.notificationCenter
        let signals: [(Notification.Name, PauseReason, Bool)] = [
            (NSWorkspace.willSleepNotification, .systemSleep, true),
            (NSWorkspace.didWakeNotification, .systemSleep, false),
            (NSWorkspace.screensDidSleepNotification, .displaySleep, true),
            (NSWorkspace.screensDidWakeNotification, .displaySleep, false)
        ]
        for (name, reason, paused) in signals {
            observations.append(center.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in
                MainActor.assumeIsolated { self?.setPaused(reason, paused) }
            })
        }
    }
    func update(english: Bool, remaining: Int?, enabled: Bool, privacy: Bool, weeklyRemaining: Int? = nil, quotaResetsAt: Date? = nil, usageSnapshot: CurrentCodexPresentation? = nil, savedCodexStatistics: CodexTokenStatistics? = nil, usageState: IslandUsagePresentation.State = .loading, usageOptions: IslandUsageOptions = .init(), cardOptions: IslandTaskCardOptions = .init(), progressEffect: AppPreferences.CodexActivityProgressEffect = .dropField, automaticPopupEnabled: Bool = true, automaticPopupDuration: Int = AppPreferences.CodexActivityAutomaticPopupTiming.defaultDuration, expandedWidth: Double = AppPreferences.IslandExpandedWidth.defaultValue, islandMaterial: AppPreferences.IslandMaterial = .liquidGlass, islandGlassAppearance: AppPreferences.IslandGlassAppearance = .dark, islandGlassDegree: Double = AppPreferences.IslandGlassDegree.defaultValue, islandGlassTint: Double = AppPreferences.IslandGlassTint.defaultValue, islandFloatingUsageEnabled: Bool = true, backgroundMemorySnapshots: [CodexActivitySnapshot] = [], followsFocus: Bool = false, followsPointer: Bool = false, fixedScreenID: String = "", language: AppPreferences.Language? = nil) {
        self.followsFocus = followsFocus
        if self.followsPointer != followsPointer { resetPointerDwell() }
        self.followsPointer = followsPointer
        self.fixedScreenID = fixedScreenID
        self.backgroundMemorySnapshots = backgroundMemorySnapshots
        self.usageOptions = usageOptions
        self.cardOptions = cardOptions
        self.automaticPopupEnabled = automaticPopupEnabled
        self.automaticPopupDuration = AppPreferences.CodexActivityAutomaticPopupTiming.normalizedDuration(automaticPopupDuration)
        self.expandedWidth = AppPreferences.IslandExpandedWidth.normalized(expandedWidth)
        self.islandFloatingUsageEnabled = islandFloatingUsageEnabled
        self.islandGlassDegree = islandGlassDegree
        self.islandGlassTint = AppPreferences.IslandGlassTint.normalized(islandGlassTint)
        self.islandMaterial = islandMaterial
        self.islandGlassAppearance = islandGlassAppearance
        self.progressEffect = progressEffect
        self.savedCodexStatistics = savedCodexStatistics
        self.usageSnapshot = usageSnapshot
        self.usageState = usageState
        self.quotaResetsAt = quotaResetsAt
        self.weeklyRemaining = weeklyRemaining
        if self.privacy != privacy { self.privacy = privacy; board.state.clearDrafts() }
        self.language = language
        self.english = english; self.remaining = remaining; self.enabled = enabled
        // A source batch can update connection, titles, usage and activity in
        // one main-loop turn. Publish its latest display once. Direct selection
        // and approval callbacks still use the synchronous model.onChange path.
        guard stateRefresh == nil else { return }
        let work = DispatchWorkItem { [weak self] in self?.stateRefresh = nil; self?.refresh() }
        stateRefresh = work
        DispatchQueue.main.async(execute: work)
    }
    private func updateClock() {
        let state = board.state
        let active = state.display.map { !$0.state.tasks.isEmpty && !$0.state.allCompleted } ?? false
        // 进度、用时和等待中的审批需要秒级推进。弹窗及完成提示已有独立的到期回调。
        if enabled && !locked && (active || state.attentionCount > 0) {
            if clock == nil {
                clock = Timer.scheduledTimer(withTimeInterval: 1, repeats: true) { [weak self] _ in
                    MainActor.assumeIsolated { self?.refresh() }
                }
                clock?.tolerance = 0.2
            }
        } else {
            clock?.invalidate()
            clock = nil
        }
        scheduleFocusCheck()
        let now = Date()
        let hasActiveReset = state.leadingQuota?.periods.contains(where: { ($0.resetsAt ?? .distantPast) > now }) == true
            || (usageState.isCurrent && usageSnapshot?.quotaWindows.contains(where: { ($0.resetsAt ?? .distantPast) > now }) == true)
        guard clock == nil, enabled, !locked, state.showsFloatingUsage, hasActiveReset else {
            minuteTick?.cancel()
            minuteTick = nil
            return
        }
        // 空闲时只推进浮动额度自己的分钟值，不重算整个任务列表。
        guard minuteTick == nil else { return }
        let work = DispatchWorkItem { [weak self] in
            guard let self else { return }
            minuteTick = nil
            board.state.floatingUsage.advance(to: Date())
            updateClock()
        }
        minuteTick = work
        let delay = 60 - now.timeIntervalSince1970.truncatingRemainder(dividingBy: 60)
        DispatchQueue.main.asyncAfter(deadline: .now() + delay, execute: work)
    }
    private func followActiveWindow() {
        guard enabled, !locked, followsFocus, !followsPointer, pointerScreens.count > 1,
              let target = IslandScreenSelection.target(followsFocus: true, fixedID: fixedScreenID, previous: board.screen)
        else { return }
        board.move(to: target)
    }

    private func scheduleFocusCheck() {
        // 同一应用用键盘跨屏切换窗口不会发激活通知。只在用户单独开启“跟随活动窗口”
        // 且没有任务时钟时兜底，不监听键盘，也不重算任务或重绘静置的窗口。
        guard enabled, !locked, followsFocus, !followsPointer, pointerScreens.count > 1, clock == nil else {
            focusCheck?.cancel()
            focusCheck = nil
            return
        }
        guard focusCheck == nil else { return }
        let work = DispatchWorkItem { [weak self] in
            guard let self else { return }
            focusCheck = nil
            followActiveWindow()
            scheduleFocusCheck()
        }
        focusCheck = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 2, execute: work)
    }

    private func resetPointerDwell() {
        pointerCheck?.cancel()
        pointerCheck = nil
        pointerDeadline = nil
        pointerDwell.reset()
    }

    private func trackPointerScreen() {
        guard followsPointer, enabled, !locked, pointerScreens.count > 1 else {
            resetPointerDwell()
            return
        }
        let point = NSEvent.mouseLocation
        let target = pointerScreens.first { $0.screen.frame.contains(point) }
        let current = pointerScreens.first { $0.screen == board.screen }?.id
        guard target?.id != current else { resetPointerDwell(); return }
        let now = ProcessInfo.processInfo.systemUptime
        if let id = pointerDwell.destination(pointer: target?.id, current: current,
            blocked: NSEvent.pressedMouseButtons != 0 || board.blocksPointerScreenSwitch, now: now),
           let next = pointerScreens.first(where: { $0.id == id })?.screen {
            resetPointerDwell()
            board.move(to: next)
            return
        }
        // 在同一块屏幕上继续移动不会推迟截止时间，静止时也能完成第一次切换。
        guard pointerDeadline != pointerDwell.deadline else { return }
        pointerCheck?.cancel()
        pointerCheck = nil
        pointerDeadline = pointerDwell.deadline
        guard let deadline = pointerDeadline else { return }
        let check = DispatchWorkItem { [weak self] in
            self?.pointerDeadline = nil
            self?.pointerCheck = nil
            self?.trackPointerScreen()
        }
        pointerCheck = check
        DispatchQueue.main.asyncAfter(deadline: .now() + max(0, deadline - now), execute: check)
    }
    private func setPaused(_ reason: PauseReason, _ value: Bool) {
        // 屏幕点亮、系统唤醒和账户解锁可能乱序到达，全部解除后才恢复。
        let wasLocked = locked
        if value { pauses.insert(reason) } else { pauses.remove(reason) }
        guard wasLocked != locked else { return }
        board.state.clearDrafts()
        onSuspensionChanged?(locked)
        if !locked { model.setConnection(.discovering); onWake?() }
        refresh()
    }
    private func refresh() {
        stateRefresh?.cancel(); stateRefresh = nil
        contentRefresh?.cancel(); contentRefresh = nil
        if !enabled || locked {
            resetPointerDwell()
            updateClock()
            if !board.isVisible { return }
        }
        pointerScreens = NSScreen.screens.map { ($0, IslandScreenSelection.identifier($0)) }
        model.preservedID = board.state.detailID
        if followsPointer {
            if !pointerScreens.contains(where: { $0.screen == board.screen }) {
                board.screen = pointerScreens.first { $0.screen.frame.contains(NSEvent.mouseLocation) }?.screen
                    ?? pointerScreens.first?.screen
                resetPointerDwell()
            }
        } else {
            board.screen = IslandScreenSelection.target(followsFocus: followsFocus, fixedID: fixedScreenID, previous: board.screen)
        }
        var display = model.display(english: english, remaining: remaining, enabled: enabled && !locked, privacy: privacy, language: language, cardOptions: cardOptions)
        display.weeklyRemainingPercent = weeklyRemaining
        display.quotaResetsAt = quotaResetsAt
        display.savedCodexStatistics = privacy ? nil : savedCodexStatistics
        display.usageSnapshot = privacy ? nil : usageSnapshot
        display.agentTokenDays = privacy ? [:] : agentTokenDays
        display.agentQuotas = privacy ? [:] : agentQuotas
        display.antigravityUsage = privacy ? nil : antigravityUsage
        display.claudeUsage = privacy ? nil : claudeUsage
        display.usageState = usageState
        display.usageOptions = usageOptions
        display.automaticPopupEnabled = automaticPopupEnabled
        display.automaticPopupDuration = automaticPopupDuration
        display.expandedWidth = expandedWidth
        display.islandFloatingUsageEnabled = islandFloatingUsageEnabled
        display.islandGlassDegree = islandGlassDegree
        display.islandGlassTint = islandGlassTint
        display.islandMaterial = islandMaterial
        display.islandGlassAppearance = islandGlassAppearance
        display.effect = progressEffect
        display.backgroundMemorySnapshots = backgroundMemorySnapshots
        board.update(model: display,
            reduceMotion: NSWorkspace.shared.accessibilityDisplayShouldReduceMotion)
        updateClock()
        if followsPointer { trackPointerScreen() }
    }
    func stop() {
        enabled = false
        resetPointerDwell()
        minuteTick?.cancel(); minuteTick = nil
        focusCheck?.cancel(); focusCheck = nil
        stateRefresh?.cancel(); stateRefresh = nil
        clock?.invalidate(); clock = nil; contentRefresh?.cancel(); contentRefresh = nil
        observations.forEach { NSWorkspace.shared.notificationCenter.removeObserver($0) }; observations.removeAll()
        lockObservations.forEach { DistributedNotificationCenter.default().removeObserver($0) }; lockObservations.removeAll()
        board.state.clearDrafts(); board.stop()
    }
}
