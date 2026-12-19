import AppKit
import Combine
import QuartzCore
import SwiftUI

private final class GOUDANCalendarPanel: NSPanel {
    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { false }

    // Keep macOS 26 Liquid Glass at full optical vibrancy even when hovered
    // without activating the application (same technique as IslandNotchPanel).
    @objc(_hasKeyAppearance)
    private nonisolated func calendarInternalKeyAppearance() -> Bool { true }

    @objc(_hasActiveAppearance)
    private nonisolated func calendarActiveAppearance() -> Bool { true }

    @objc(_hasActiveAppearanceIgnoringKeyFocus)
    private nonisolated func calendarActiveAppearanceIgnoringKeyFocus() -> Bool { true }
}

private struct GOUDANCalendarHostRootView: View {
    @ObservedObject var model: CalendarWorkbenchV5Model
    @ObservedObject var workbenchStore: GOUDANWorkbenchStore
    let outerInset: CGFloat
    let onAppearanceChange: (V5AppearancePreference) -> Void
    let onClose: () -> Void
    let onManagePrompts: () -> Void

    var body: some View {
        let promptBar = GOUDANQuickPromptBar(
            store: workbenchStore,
            onPromptCopied: {},
            onManagePrompts: onManagePrompts
        )
        CalendarWorkbenchV5View(
            model: model,
            onAppearanceChange: onAppearanceChange,
            onClose: onClose,
            bottomPromptBar: AnyView(promptBar),
            glassStyle: workbenchStore.calendarGlassStyle,
            glassTintOpacity: workbenchStore.calendarGlassOpacity,
            syncAppearanceOnAppear: false
        )
        .padding(outerInset)
        .background(Color.clear)
    }
}

final class GOUDANCalendarHoverContainer: NSView {
    let outerGlassInset: CGFloat
    let onPointerEntered: () -> Void
    let onPointerExited: () -> Void
    var bridge: NSRect = .zero {
        didSet { if oldValue != bridge { updateTrackingAreas() } }
    }

    init(
        frame: NSRect,
        outerGlassInset: CGFloat,
        onPointerEntered: @escaping () -> Void,
        onPointerExited: @escaping () -> Void
    ) {
        self.outerGlassInset = outerGlassInset
        self.onPointerEntered = onPointerEntered
        self.onPointerExited = onPointerExited
        super.init(frame: frame)
    }

    required init?(coder: NSCoder) { nil }

    private var visibleCardRect: NSRect {
        bounds.insetBy(dx: outerGlassInset, dy: outerGlassInset)
    }

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        trackingAreas.filter { $0.owner === self }.forEach(removeTrackingArea)
        // 透明阴影不参与悬停，只保留图标到卡片的窄通道。
        for rect in [visibleCardRect, bridge.intersection(bounds)] where !rect.isEmpty {
            addTrackingArea(NSTrackingArea(rect: rect, options: [.mouseEnteredAndExited, .activeAlways],
                                           owner: self, userInfo: nil))
        }
    }

    override func hitTest(_ point: NSPoint) -> NSView? {
        let local = convert(point, from: superview)
        guard visibleCardRect.contains(local) else { return nil }
        return super.hitTest(point) ?? self
    }

    override func mouseDown(with event: NSEvent) {}
    override func rightMouseDown(with event: NSEvent) {}
    override func mouseEntered(with event: NSEvent) { onPointerEntered() }
    override func mouseExited(with event: NSEvent) { onPointerExited() }
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
}

enum GOUDANCalendarPanelMotion {
    static func openDuration(reduceMotion: Bool) -> CFTimeInterval {
        reduceMotion ? 0.12 : 0.22
    }

    static func dismissDuration(reduceMotion: Bool) -> CFTimeInterval {
        reduceMotion ? 0.10 : 0.15
    }

    static func openOffsetY(reduceMotion: Bool) -> CGFloat {
        reduceMotion ? 0 : 6
    }

    static func dismissOffsetY(reduceMotion: Bool) -> CGFloat {
        reduceMotion ? 0 : 5
    }

    static var timingFunction: CAMediaTimingFunction {
        IslandCubicBezier.appleEaseOut.timingFunction
    }
}

/// Generation-guarded state for calendar panel open/dismiss transitions so
/// rapid pointer re-entry mid-dismiss seamlessly interrupts and never lets a
/// stale completion handler hide a freshly reopened panel.
struct GOUDANCalendarVisibilityTransition: Equatable {
    private(set) var generation: UInt64 = 0
    private(set) var isDismissing = false

    @discardableResult
    mutating func beginOpen() -> UInt64 {
        generation &+= 1
        isDismissing = false
        return generation
    }

    @discardableResult
    mutating func beginDismiss() -> UInt64 {
        generation &+= 1
        isDismissing = true
        return generation
    }

    mutating func completeDismiss(token: UInt64) -> Bool {
        guard token == generation else { return false }
        isDismissing = false
        return true
    }
}

/// Owns GOUDANview's single menu-bar calendar icon and the V5 Liquid Glass
/// Calendar + Quick-Prompt Workbench panel.
///
/// Appearance and glass opacity are owned exclusively by `GOUDANWorkbenchStore`
/// (completely decoupled from the top notch island's appearance/glass controls).
@MainActor
final class GOUDANCalendarController: NSObject, NSMenuDelegate {
    let store: GOUDANWorkbenchStore
    private let onOpenSettings: (IslandSettingsPage?) -> Void

    private var calendarStatusItem: NSStatusItem?
    private var activeContextMenu: NSMenu?
    private var calendarPanel: NSPanel?
    private weak var calendarHostingView: NSView?
    private var calendarModel: CalendarWorkbenchV5Model?
    private var outsideClickMonitor: Any?
    private var statusTracking: NSTrackingArea?
    private var hoverOpenWorkItem: DispatchWorkItem?
    private var hoverCloseWorkItem: DispatchWorkItem?
    private var midnightWorkItem: DispatchWorkItem?
    private var hoverDismissArmed = false
    private var awaitingFirstPointerEntry = false
    private var isExplicitlyPinned = false
    private var visibilityTransition = GOUDANCalendarVisibilityTransition()
    private var cancellables = Set<AnyCancellable>()

    // Shadow radius 12 + y-offset 5 decays to 0 within ~35pt; 42pt inset guarantees
    // zero hard clipping on all four edges of the borderless NSPanel.
    private let outerGlassInset: CGFloat = 42
    private let panelSize = NSSize(width: 1060 + 84, height: 713 + 84)

    init(
        store: GOUDANWorkbenchStore,
        onOpenSettings: @escaping (IslandSettingsPage?) -> Void
    ) {
        self.store = store
        self.onOpenSettings = onOpenSettings
        super.init()
    }

    func start() {
        guard statusTracking == nil else { return }
        setupStatusItem()
        if let button = calendarStatusItem?.button, statusTracking == nil {
            let area = NSTrackingArea(rect: .zero, options: [.mouseEnteredAndExited, .activeAlways, .inVisibleRect],
                                      owner: self, userInfo: nil)
            button.addTrackingArea(area)
            statusTracking = area
        }
        store.onSaveFailure = { [weak self] reason in
            self?.showStorageWarning("本次更改未能完整保存。请检查资料目录。\n" + reason)
        }
        if store.loadState == .failed {
            showStorageWarning("工作台资料读取失败，已暂停保存和提醒同步。请先检查原文件和 .bak 备份，修复后重新启动。")
        }
        observeCalendarAppearance()
        scheduleMidnightRefresh()
    }

    func stop() {
        if let statusTracking { calendarStatusItem?.button?.removeTrackingArea(statusTracking) }
        statusTracking = nil
        if let calendarStatusItem { NSStatusBar.system.removeStatusItem(calendarStatusItem) }
        calendarStatusItem = nil
        cancellables.removeAll()
        hoverOpenWorkItem?.cancel()
        hoverCloseWorkItem?.cancel()
        midnightWorkItem?.cancel()
        if let monitor = outsideClickMonitor {
            NSEvent.removeMonitor(monitor)
            outsideClickMonitor = nil
        }
        store.saveImmediately()
    }

    func reloadModelFromStore() {
        calendarModel?.replaceLegacyTasks(store.tasks, metadata: store.v5Metadata)
    }

    // MARK: - Single Menu Bar Status Item

    private var calendarAnchorRect: NSRect? {
        guard let button = calendarStatusItem?.button, let window = button.window else { return nil }
        let rectInWindow = button.convert(button.bounds, to: nil)
        return window.convertToScreen(rectInWindow)
    }

    private func setupStatusItem() {
        guard calendarStatusItem == nil else { return }
        let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        if let button = item.button {
            button.image = makeCalendarGlyphImage()
            button.imagePosition = .imageOnly
            button.imageScaling = .scaleProportionallyDown
            button.target = self
            button.action = #selector(handleCalendarStatusClick(_:))
            button.sendAction(on: [.leftMouseUp, .rightMouseUp])
            button.toolTip = "GOUDANview 日历与快捷提示词（悬停速览 · 移开收回 · 左键固定 · 右键菜单）"
            button.setAccessibilityLabel("GOUDANview 日历与快捷提示词")
        }
        calendarStatusItem = item
    }

    private func makeCalendarGlyphImage() -> NSImage {
        let size: CGFloat = 18
        let image = NSImage(size: NSSize(width: size, height: size), flipped: false) { _ in
            NSColor.black.setStroke()
            NSColor.black.setFill()

            let outerRect = NSRect(x: 2.0, y: 2.0, width: 14.0, height: 14.0)
            let outline = NSBezierPath(roundedRect: outerRect, xRadius: 3.0, yRadius: 3.0)
            outline.lineWidth = 1.35
            outline.stroke()

            let divider = NSBezierPath()
            divider.move(to: NSPoint(x: outerRect.minX, y: outerRect.maxY - 4.0))
            divider.line(to: NSPoint(x: outerRect.maxX, y: outerRect.maxY - 4.0))
            divider.lineWidth = 1.25
            divider.stroke()

            let cols: [CGFloat] = [4.4, 8.1, 11.8]
            let rows: [CGFloat] = [8.2, 4.7]
            for y in rows {
                for x in cols {
                    let dot = NSRect(x: x, y: y, width: 2.1, height: 2.1)
                    NSBezierPath(roundedRect: dot, xRadius: 0.6, yRadius: 0.6).fill()
                }
            }
            return true
        }
        image.isTemplate = true
        return image
    }

    @objc private func handleCalendarStatusClick(_ sender: NSStatusBarButton) {
        guard let event = NSApp.currentEvent else { return }
        hoverOpenWorkItem?.cancel()
        if event.type == .rightMouseUp {
            dismissCalendar(animated: false)
            showContextMenu(from: sender)
        } else {
            toggleCalendarPinned()
        }
    }

    // MARK: - Right-click Native Context Menu

    private func showContextMenu(from button: NSStatusBarButton) {
        guard activeContextMenu == nil, let statusItem = calendarStatusItem else { return }
        let menu = makeContextMenu()
        menu.delegate = self
        activeContextMenu = menu
        statusItem.menu = menu
        DispatchQueue.main.async { [weak self, weak button, weak menu] in
            guard let self, let button, let menu, self.activeContextMenu === menu else { return }
            button.performClick(nil)
        }
    }

    func menuDidClose(_ menu: NSMenu) {
        guard menu === activeContextMenu else { return }
        DispatchQueue.main.async { [weak self, weak menu] in
            guard let self, self.activeContextMenu === menu else { return }
            self.calendarStatusItem?.menu = nil
            self.activeContextMenu = nil
        }
    }

    private func makeContextMenu() -> NSMenu {
        let menu = NSMenu()
        menu.autoenablesItems = false

        let quickPrompts = store.quickMenuPrompts
        if quickPrompts.isEmpty {
            let empty = NSMenuItem(title: "尚未添加快捷提示词", action: nil, keyEquivalent: "")
            empty.isEnabled = false
            menu.addItem(empty)
        } else {
            for prompt in quickPrompts {
                let item = NSMenuItem(title: prompt.title, action: #selector(copyPromptFromMenu(_:)), keyEquivalent: "")
                item.target = self
                item.representedObject = prompt.id.uuidString
                item.image = NSImage(systemSymbolName: "doc.on.doc", accessibilityDescription: nil)
                menu.addItem(item)
            }
        }

        menu.addItem(.separator())

        let allItem = NSMenuItem(title: "全部提示词", action: nil, keyEquivalent: "")
        allItem.image = NSImage(systemSymbolName: "text.bubble", accessibilityDescription: nil)
        allItem.submenu = makeAllPromptsSubmenu()
        menu.addItem(allItem)

        menu.addItem(.separator())

        let openCalendarItem = NSMenuItem(title: "打开月历与待办", action: #selector(openCalendarPinnedFromMenu), keyEquivalent: "")
        openCalendarItem.target = self
        openCalendarItem.image = NSImage(systemSymbolName: "calendar", accessibilityDescription: nil)
        menu.addItem(openCalendarItem)

        let managePromptsItem = NSMenuItem(title: "管理快捷提示词…", action: #selector(openPromptSettingsFromMenu), keyEquivalent: "")
        managePromptsItem.target = self
        managePromptsItem.image = NSImage(systemSymbolName: "slider.horizontal.3", accessibilityDescription: nil)
        menu.addItem(managePromptsItem)

        let settingsItem = NSMenuItem(title: "GOUDANview 设置…", action: #selector(openSettingsFromMenu), keyEquivalent: ",")
        settingsItem.target = self
        settingsItem.image = NSImage(systemSymbolName: "gearshape", accessibilityDescription: nil)
        menu.addItem(settingsItem)

        menu.addItem(.separator())

        let quitItem = NSMenuItem(title: "退出 GOUDANview", action: #selector(quitAppFromMenu), keyEquivalent: "q")
        quitItem.target = self
        menu.addItem(quitItem)

        return menu
    }

    private func makeAllPromptsSubmenu() -> NSMenu {
        let submenu = NSMenu()
        submenu.autoenablesItems = false
        let valid = store.prompts.filter { !$0.title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
        if valid.isEmpty {
            let empty = NSMenuItem(title: "暂无提示词", action: nil, keyEquivalent: "")
            empty.isEnabled = false
            submenu.addItem(empty)
            return submenu
        }

        let grouped = Dictionary(grouping: valid) {
            let group = $0.group.trimmingCharacters(in: .whitespacesAndNewlines)
            return group.isEmpty ? "未分组" : group
        }
        for groupName in grouped.keys.sorted() {
            let groupItem = NSMenuItem(title: groupName, action: nil, keyEquivalent: "")
            groupItem.image = NSImage(systemSymbolName: "folder", accessibilityDescription: nil)
            let groupSubmenu = NSMenu()
            groupSubmenu.autoenablesItems = false
            for prompt in grouped[groupName, default: []].sorted(by: { $0.sortOrder < $1.sortOrder }) {
                let pItem = NSMenuItem(title: prompt.title, action: #selector(copyPromptFromMenu(_:)), keyEquivalent: "")
                pItem.target = self
                pItem.representedObject = prompt.id.uuidString
                groupSubmenu.addItem(pItem)
            }
            groupItem.submenu = groupSubmenu
            submenu.addItem(groupItem)
        }
        return submenu
    }

    @objc private func copyPromptFromMenu(_ sender: NSMenuItem) {
        guard let raw = sender.representedObject as? String,
              let id = UUID(uuidString: raw),
              let prompt = store.prompts.first(where: { $0.id == id }) else { return }
        store.copyPrompt(prompt)
    }

    @objc private func openCalendarPinnedFromMenu() { openCalendar(pinned: true) }
    @objc private func openPromptSettingsFromMenu() { onOpenSettings(.prompts) }
    @objc private func openSettingsFromMenu() { onOpenSettings(nil) }
    @objc private func quitAppFromMenu() { NSApp.terminate(nil) }

    // MARK: - Bulletproof Hover Open & Auto-Dismiss

    private func showStorageWarning(_ message: String) {
        let alert = NSAlert()
        alert.messageText = "工作台资料需要检查"
        alert.informativeText = message + "\n" + store.dataDirectoryDisplayPath
        alert.runModal()
    }

    @objc(mouseEntered:)
    func mouseEntered(with event: NSEvent) {
        guard event.trackingArea === statusTracking, activeContextMenu == nil else { return }
        if calendarPanel?.isVisible == true {
            enteredCalendarRegion()
            return
        }
        hoverOpenWorkItem?.cancel()
        let work = DispatchWorkItem { [weak self] in
            guard let self, self.activeContextMenu == nil,
                  self.calendarAnchorRect?.insetBy(dx: -2, dy: -2).contains(NSEvent.mouseLocation) == true else { return }
            self.openCalendar(pinned: false)
        }
        hoverOpenWorkItem = work
        // 短暂停留过滤横向划过，离开时立即取消。
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.10, execute: work)
    }

    @objc(mouseExited:)
    func mouseExited(with event: NSEvent) {
        guard event.trackingArea === statusTracking else { return }
        hoverOpenWorkItem?.cancel()
        hoverOpenWorkItem = nil
        exitedCalendarRegion()
    }

    private func enteredCalendarRegion() {
        guard activeContextMenu == nil, calendarPanel?.isVisible == true else { return }
        awaitingFirstPointerEntry = false
        hoverCloseWorkItem?.cancel()
        hoverCloseWorkItem = nil
        if visibilityTransition.isDismissing { openCalendar(pinned: false) }
    }

    private func exitedCalendarRegion() {
        guard hoverDismissArmed, !isExplicitlyPinned, !awaitingFirstPointerEntry,
              !visibilityTransition.isDismissing, calendarPanel?.isVisible == true else { return }
        scheduleHoverClose()
    }

    private func isPointerInsideVisibleCalendar(_ pointer: NSPoint) -> Bool {
        guard let panel = calendarPanel, panel.isVisible,
              let container = panel.contentView as? GOUDANCalendarHoverContainer else { return false }
        let local = container.convert(panel.convertPoint(fromScreen: pointer), from: nil)
        return container.bounds.insetBy(dx: outerGlassInset, dy: outerGlassInset).contains(local)
            || container.bridge.contains(local)
    }

    private func isEditingTextInCalendar() -> Bool {
        guard let panel = calendarPanel, panel.isKeyWindow else { return false }
        return panel.firstResponder is NSTextView
    }

    private func scheduleHoverClose() {
        hoverCloseWorkItem?.cancel()
        let work = DispatchWorkItem { [weak self] in
            guard let self else { return }
            self.hoverCloseWorkItem = nil
            guard !self.visibilityTransition.isDismissing,
                  self.hoverDismissArmed,
                  !self.isExplicitlyPinned,
                  !self.awaitingFirstPointerEntry,
                  !self.isEditingTextInCalendar(),
                  let panel = self.calendarPanel,
                  panel.isVisible else { return }
            let pointer = NSEvent.mouseLocation
            let inStatus = self.calendarAnchorRect?.contains(pointer) ?? false
            if inStatus || self.isPointerInsideVisibleCalendar(pointer) {
                return
            }
            self.dismissCalendar(animated: true)
        }
        hoverCloseWorkItem = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.20, execute: work)
    }

    func toggleCalendarPinned() {
        if calendarPanel?.isVisible == true && isExplicitlyPinned && !visibilityTransition.isDismissing {
            dismissCalendar(animated: true)
            return
        }
        openCalendar(pinned: true)
    }

    private func hostingLayerUpSign() -> CGFloat {
        (calendarHostingView?.superview?.layer?.isGeometryFlipped == true) ? -1 : 1
    }

    private func resetHostingLayerTransform() {
        guard let layer = calendarHostingView?.layer else { return }
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        layer.removeAnimation(forKey: "calendarPanelSlide")
        layer.transform = CATransform3DIdentity
        CATransaction.commit()
    }

    func openCalendar(pinned: Bool, awaitFirstEntry: Bool = false) {
        guard store.loadState != .failed else {
            if pinned { showStorageWarning("日历已暂停编辑。请检查工作台文件和 .bak 备份，修复后重新启动。") }
            return
        }
        hoverOpenWorkItem?.cancel()
        hoverOpenWorkItem = nil
        hoverCloseWorkItem?.cancel()
        hoverCloseWorkItem = nil

        if pinned {
            isExplicitlyPinned = true
            hoverDismissArmed = false
            awaitingFirstPointerEntry = false
        } else {
            isExplicitlyPinned = false
            hoverDismissArmed = true
            awaitingFirstPointerEntry = awaitFirstEntry
        }

        ensureCalendarPanel()
        calendarModel?.refreshToday()
        guard let panel = calendarPanel else { return }

        let wasHidden = !panel.isVisible
        let wasDismissing = visibilityTransition.isDismissing
        let token = visibilityTransition.beginOpen()

        if wasHidden {
            positionPanel(panel)
            if let container = panel.contentView as? GOUDANCalendarHoverContainer, let anchor = calendarAnchorRect {
                let origin = panel.convertPoint(fromScreen: NSPoint(x: anchor.minX, y: anchor.minY))
                let top = container.bounds.maxY - outerGlassInset
                container.bridge = NSRect(x: origin.x - 24, y: top, width: anchor.width + 48,
                                          height: max(0, origin.y - top))
            }
        }

        if wasHidden || wasDismissing {
            let reduceMotion = NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
            let duration = GOUDANCalendarPanelMotion.openDuration(reduceMotion: reduceMotion)
            let startOffset = hostingLayerUpSign() * GOUDANCalendarPanelMotion.openOffsetY(reduceMotion: reduceMotion)
            let defaultStartTransform = CATransform3DMakeTranslation(0, startOffset, 0)

            let fromTransform: CATransform3D
            if let layer = calendarHostingView?.layer, wasDismissing {
                fromTransform = layer.presentation()?.transform ?? layer.transform
            } else {
                fromTransform = defaultStartTransform
            }

            if wasHidden {
                panel.alphaValue = 0
            }

            if let layer = calendarHostingView?.layer {
                CATransaction.begin()
                CATransaction.setDisableActions(true)
                layer.removeAnimation(forKey: "calendarPanelSlide")
                layer.transform = CATransform3DIdentity
                CATransaction.commit()
            }

            if pinned {
                panel.makeKeyAndOrderFront(nil)
                NSApp.activate(ignoringOtherApps: true)
            } else {
                panel.orderFront(nil)
            }

            if let layer = calendarHostingView?.layer,
               !CATransform3DEqualToTransform(fromTransform, CATransform3DIdentity) {
                let slide = CABasicAnimation(keyPath: "transform")
                slide.fromValue = NSValue(caTransform3D: fromTransform)
                slide.toValue = NSValue(caTransform3D: CATransform3DIdentity)
                slide.duration = duration
                slide.timingFunction = GOUDANCalendarPanelMotion.timingFunction
                layer.add(slide, forKey: "calendarPanelSlide")
            }

            NSAnimationContext.runAnimationGroup({ ctx in
                ctx.duration = duration
                ctx.timingFunction = GOUDANCalendarPanelMotion.timingFunction
                ctx.allowsImplicitAnimation = true
                panel.animator().alphaValue = 1
            }, completionHandler: { [weak self, weak panel] in
                Task { @MainActor in
                    guard let self, self.visibilityTransition.generation == token else { return }
                    panel?.alphaValue = 1
                }
            })
        } else {
            if pinned {
                panel.makeKeyAndOrderFront(nil)
                NSApp.activate(ignoringOtherApps: true)
            } else {
                panel.orderFront(nil)
            }
        }
    }

    func dismissCalendar(animated: Bool) {
        hoverOpenWorkItem?.cancel()
        hoverOpenWorkItem = nil
        hoverCloseWorkItem?.cancel()
        hoverCloseWorkItem = nil
        hoverDismissArmed = false
        awaitingFirstPointerEntry = false
        isExplicitlyPinned = false

        guard let panel = calendarPanel, panel.isVisible else { return }
        if animated && visibilityTransition.isDismissing {
            return
        }

        let token = visibilityTransition.beginDismiss()
        if animated {
            let reduceMotion = NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
            let duration = GOUDANCalendarPanelMotion.dismissDuration(reduceMotion: reduceMotion)
            let endOffset = hostingLayerUpSign() * GOUDANCalendarPanelMotion.dismissOffsetY(reduceMotion: reduceMotion)
            let targetTransform = CATransform3DMakeTranslation(0, endOffset, 0)

            if let layer = calendarHostingView?.layer {
                let fromTransform = layer.presentation()?.transform ?? layer.transform
                CATransaction.begin()
                CATransaction.setDisableActions(true)
                layer.removeAnimation(forKey: "calendarPanelSlide")
                layer.transform = targetTransform
                CATransaction.commit()

                if !CATransform3DEqualToTransform(fromTransform, targetTransform) {
                    let slide = CABasicAnimation(keyPath: "transform")
                    slide.fromValue = NSValue(caTransform3D: fromTransform)
                    slide.toValue = NSValue(caTransform3D: targetTransform)
                    slide.duration = duration
                    slide.timingFunction = GOUDANCalendarPanelMotion.timingFunction
                    layer.add(slide, forKey: "calendarPanelSlide")
                }
            }

            NSAnimationContext.runAnimationGroup({ ctx in
                ctx.duration = duration
                ctx.timingFunction = GOUDANCalendarPanelMotion.timingFunction
                ctx.allowsImplicitAnimation = true
                panel.animator().alphaValue = 0
            }, completionHandler: { [weak self, weak panel] in
                Task { @MainActor in
                    guard let self, self.visibilityTransition.completeDismiss(token: token) else { return }
                    self.resetHostingLayerTransform()
                    panel?.orderOut(nil)
                    panel?.alphaValue = 1
                }
            })
        } else {
            _ = visibilityTransition.completeDismiss(token: token)
            resetHostingLayerTransform()
            panel.orderOut(nil)
            panel.alphaValue = 1
        }
    }

    private func positionPanel(_ panel: NSPanel) {
        let gap: CGFloat = -outerGlassInset + 6
        if let anchor = calendarAnchorRect,
           let screen = NSScreen.screens.first(where: { $0.frame.intersects(anchor) }) ?? NSScreen.main {
            let frame = CalendarPanelPositioning.frame(
                panelSize: panel.frame.size,
                anchor: anchor,
                visibleFrame: screen.visibleFrame,
                menuBarGap: gap
            )
            panel.setFrameOrigin(frame.origin)
        } else if let screen = NSScreen.main {
            let visible = screen.visibleFrame
            let fallbackAnchor = NSRect(x: visible.midX, y: visible.maxY, width: 0, height: 0)
            panel.setFrameOrigin(CalendarPanelPositioning.frame(
                panelSize: panel.frame.size,
                anchor: fallbackAnchor,
                visibleFrame: visible,
                menuBarGap: gap
            ).origin)
        }
    }

    // MARK: - Panel Construction

    private func ensureCalendarPanel() {
        guard calendarPanel == nil else { return }

        applyCalendarAppearance(store.calendarAppearance)

        let model: CalendarWorkbenchV5Model
        if store.isPreviewMode {
            model = CalendarWorkbenchV5Model(tasks: nil, metadata: [:], longList: false)
        } else {
            model = CalendarWorkbenchV5Model(
                tasks: store.tasks,
                metadata: store.v5Metadata
            )
            model.onMutation = { [weak self] updatedTasks, updatedMeta in
                self?.store.applyCalendarMutation(tasks: updatedTasks, metadata: updatedMeta)
            }
        }
        calendarModel = model

        let rootView = GOUDANCalendarHostRootView(
            model: model,
            workbenchStore: store,
            outerInset: outerGlassInset,
            onAppearanceChange: { [weak self] pref in
                self?.store.setCalendarAppearance(pref)
            },
            onClose: { [weak self] in
                self?.dismissCalendar(animated: true)
            },
            onManagePrompts: { [weak self] in
                self?.dismissCalendar(animated: false)
                self?.onOpenSettings(.prompts)
            }
        )

        let hosting = NSHostingView(rootView: rootView)
        let contentRect = NSRect(origin: .zero, size: panelSize)
        let panel = GOUDANCalendarPanel(
            contentRect: contentRect,
            styleMask: [.borderless],
            backing: .buffered,
            defer: false
        )
        panel.isOpaque = false
        panel.backgroundColor = .clear
        if #available(macOS 26.0, *) {
            panel.hasShadow = false
        } else {
            panel.hasShadow = true
        }
        panel.isFloatingPanel = true
        panel.level = .statusBar
        panel.hidesOnDeactivate = false
        panel.isReleasedWhenClosed = false
        panel.isMovable = true
        panel.isMovableByWindowBackground = false
        panel.animationBehavior = .none
        panel.collectionBehavior = [.fullScreenAuxiliary, .canJoinAllSpaces]
        calendarHostingView = hosting
        panel.contentView = makeLiquidGlassHoverContainer(frame: contentRect, contentView: hosting)
        calendarPanel = panel
        applyCalendarAppearance(store.calendarAppearance)

        // 编辑时移出不打断输入，结束编辑后再检查一次位置。
        NotificationCenter.default.publisher(for: NSText.didEndEditingNotification)
            .sink { [weak self, weak panel] note in
                guard let editor = note.object as? NSTextView, editor.window === panel else { return }
                self?.exitedCalendarRegion()
            }.store(in: &cancellables)

        outsideClickMonitor = NSEvent.addGlobalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown]) { [weak self, weak panel] _ in
            DispatchQueue.main.async {
                guard let self, self.calendarPanel === panel, let panel, panel.isVisible, !self.visibilityTransition.isDismissing else { return }
                let pointer = NSEvent.mouseLocation
                if let anchor = self.calendarAnchorRect, anchor.insetBy(dx: -4, dy: -4).contains(pointer) {
                    return
                }
                if !self.isPointerInsideVisibleCalendar(pointer) {
                    self.dismissCalendar(animated: true)
                }
            }
        }
    }

    private func makeLiquidGlassHoverContainer(frame: NSRect, contentView: NSView) -> NSView {
        let container = GOUDANCalendarHoverContainer(
            frame: frame,
            outerGlassInset: outerGlassInset,
            onPointerEntered: { [weak self] in self?.enteredCalendarRegion() },
            onPointerExited: { [weak self] in self?.exitedCalendarRegion() }
        )
        container.wantsLayer = true
        container.layer?.masksToBounds = false

        contentView.frame = container.bounds
        contentView.autoresizingMask = [.width, .height]
        contentView.wantsLayer = true
        contentView.layer?.backgroundColor = .clear
        contentView.layer?.masksToBounds = false
        container.addSubview(contentView)
        return container
    }

    // MARK: - Independent Calendar Appearance (Decoupled from Island)

    private func observeCalendarAppearance() {
        store.$calendarAppearance
            .receive(on: DispatchQueue.main)
            .sink { [weak self] appearance in
                self?.applyCalendarAppearance(appearance)
            }
            .store(in: &cancellables)
    }

    private func applyCalendarAppearance(_ appearance: V5AppearancePreference) {
        if UserDefaults.standard.string(forKey: "calendarWorkbenchV5Appearance") != appearance.rawValue {
            UserDefaults.standard.set(appearance.rawValue, forKey: "calendarWorkbenchV5Appearance")
        }
        guard let panel = calendarPanel else { return }
        switch appearance {
        case .light: panel.appearance = NSAppearance(named: .aqua)
        case .dark: panel.appearance = NSAppearance(named: .darkAqua)
        case .system: panel.appearance = nil
        }
        panel.contentView?.needsDisplay = true
    }

    private func scheduleMidnightRefresh() {
        midnightWorkItem?.cancel()
        let calendar = Calendar.autoupdatingCurrent
        let now = Date()
        let tomorrow = calendar.date(byAdding: .day, value: 1, to: calendar.startOfDay(for: now))
            ?? now.addingTimeInterval(24 * 3600)
        let work = DispatchWorkItem { [weak self] in
            self?.calendarModel?.refreshToday()
            self?.scheduleMidnightRefresh()
        }
        midnightWorkItem = work
        DispatchQueue.main.asyncAfter(deadline: .now() + max(1, tomorrow.timeIntervalSince(now) + 1), execute: work)
    }
}
