import AppKit
import QuotaViewWidgetContract
import Testing
@testable import QuotaView

@MainActor
@Suite(.serialized)
struct QuietWorkbenchTests {
    private func isolated(_ body: (URL, URL, URL) throws -> Void) throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: root) }
        try body(root, root.appendingPathComponent("workbench.json"), root.appendingPathComponent("task-calendar-v5.json"))
    }

    @Test func testEmptyExitAndUnchangedSaveDoNotWrite() throws {
        try isolated { root, main, meta in
            let store = GOUDANWorkbenchStore(dataDirectory: root)
            #expect(store.loadState == .firstLaunch)
            store.saveImmediately()
            #expect(!FileManager.default.fileExists(atPath: main.path))
            store.setSoundEnabled(false)
            store.saveImmediately()
            #expect(!FileManager.default.fileExists(atPath: meta.path))
            let old = Date(timeIntervalSince1970: 1000)
            try FileManager.default.setAttributes([.modificationDate: old], ofItemAtPath: main.path)
            store.setSoundEnabled(false)
            store.saveImmediately()
            let reopened = GOUDANWorkbenchStore(dataDirectory: root)
            #expect(reopened.loadState == .loaded)
            #expect(!reopened.soundEnabled)
            reopened.saveImmediately()
            try #expect(main.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate == old)
        }
    }

    @Test func testBrokenFileSurvivesEditAndExit() throws {
        for index in 0...1 {
            try isolated { root, main, meta in
                if index == 1 { try Data(#"{"tasks":[],"prompts":[]}"#.utf8).write(to: main) }
                let file = [main, meta][index]
                let broken = Data("{broken".utf8)
                try broken.write(to: file)
                let store = GOUDANWorkbenchStore(dataDirectory: root)
                store.setSoundEnabled(false)
                store.saveImmediately()
                try #expect(Data(contentsOf: file) == broken)
            }
        }
    }

    @Test func testInvalidSchemaCannotReplaceGoodBackup() throws {
        try isolated { root, main, _ in
            let backup = main.appendingPathExtension("bak")
            let good = Data(#"{"tasks":[],"prompts":[],"soundEnabled":false}"#.utf8)
            try good.write(to: backup)
            for invalid in ["{}", #"{"tasks":null,"prompts":[]}"#, #"{"schemaVersion":2,"tasks":[],"prompts":[]}"#] {
                let raw = Data(invalid.utf8)
                try raw.write(to: main)
                let store = GOUDANWorkbenchStore(dataDirectory: root)
                #expect(store.loadState == .failed)
                store.setSoundEnabled(false)
                #expect(!store.saveImmediately())
                try #expect(Data(contentsOf: main) == raw)
                try #expect(Data(contentsOf: backup) == good)
            }
        }
    }

    @Test func testMetadataOnlyAndPreviousValidBackup() throws {
        try isolated { root, main, meta in
            let store = GOUDANWorkbenchStore(dataDirectory: root)
            let task = TaskItem(title: "A")
            store.applyCalendarMutation(tasks: [task], metadata: [task.id: .init(details: "first")])
            store.saveImmediately()
            let old = Date(timeIntervalSince1970: 1000)
            try FileManager.default.setAttributes([.modificationDate: old], ofItemAtPath: main.path)
            store.applyCalendarMutation(tasks: [task], metadata: [task.id: .init(details: "second")])
            store.saveImmediately()
            try #expect(main.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate == old)
            try #expect(V5TaskMetadataStore(fileURL: meta).load()[task.id]?.details == "second")
            try #expect(V5TaskMetadataStore(fileURL: meta.appendingPathExtension("bak")).load()[task.id]?.details == "first")
            let original = try Data(contentsOf: main)
            store.setSoundEnabled(false)
            store.saveImmediately()
            try #expect(Data(contentsOf: main.appendingPathExtension("bak")) == original)
        }
    }

    @Test func testChangedOnDiskIsNotOverwrittenAndRetryKeepsEdits() throws {
        try isolated { root, main, _ in
            let store = GOUDANWorkbenchStore(dataDirectory: root)
            store.setSoundEffectName("Glass")
            #expect(store.saveImmediately())
            let original = try Data(contentsOf: main)
            let external = Data("another writer".utf8)
            try external.write(to: main)
            store.setSoundEffectName("Hero")
            #expect(!store.saveImmediately())
            try #expect(Data(contentsOf: main) == external)
            try original.write(to: main)
            #expect(store.saveImmediately())
            #expect(GOUDANWorkbenchStore(dataDirectory: root).soundEffectName == "Hero")
        }
    }

    @Test func testBurstAndExitFlushKeepLatestValues() async throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: root) }
        let store = GOUDANWorkbenchStore(dataDirectory: root)
        for index in 1...100 { store.setSoundEffectName("Sound-\(index)") }
        try await Task.sleep(for: .milliseconds(600))
        #expect(GOUDANWorkbenchStore(dataDirectory: root).soundEffectName == "Sound-100")
        store.setSoundEffectName("Glass")
        #expect(store.saveImmediately())
        try await Task.sleep(for: .milliseconds(450))
        #expect(GOUDANWorkbenchStore(dataDirectory: root).soundEffectName == "Glass")
    }

    @Test func testBackupFailureDoesNotPartiallyReplacePair() throws {
        try isolated { root, main, meta in
            let store = GOUDANWorkbenchStore(dataDirectory: root)
            let task = TaskItem(title: "Before")
            store.applyCalendarMutation(tasks: [task], metadata: [task.id: .init(details: "Before")])
            #expect(store.saveImmediately())
            let original = try Data(contentsOf: main)
            let backup = meta.appendingPathExtension("bak")
            try FileManager.default.moveItem(at: backup, to: root.appendingPathComponent("old"))
            try FileManager.default.createDirectory(at: backup, withIntermediateDirectories: true)
            var edited = task
            edited.title = "After"
            store.applyCalendarMutation(tasks: [edited], metadata: [task.id: .init(details: "After")])
            #expect(!store.saveImmediately())
            try #expect(Data(contentsOf: main) == original)
            try #expect(V5TaskMetadataStore(fileURL: meta).load()[task.id]?.details == "Before")
        }
    }

    @Test func testWidgetSkipsIdenticalSnapshotAcrossLaunchAndRenewsBeforeExpiry() throws {
        try isolated { root, _, _ in
            let start = Date(timeIntervalSince1970: 1_785_100_000)
            let file = WidgetSnapshotFileStore(containerURL: root)
            for seconds in [0, 60, 840] {
                let now = start.addingTimeInterval(Double(seconds))
                let writer = QuotaViewWidgetSnapshotWriter(appGroupIdentifier: "test", containerURLProvider: { _ in root }, timelineReloader: { _ in })
                #expect(writer.publish(presentation: nil, isAvailable: false, localeIdentifier: "en", now: now))
                try #expect(file.read(now: now).generatedAt == (seconds == 60 ? start : now))
            }
        }
    }

    @Test func testWidgetIgnoresHeartbeatButWritesProviderAndLocaleChanges() throws {
        try isolated { root, _, _ in
            let start = Date(timeIntervalSince1970: 1_785_100_000)
            let file = WidgetSnapshotFileStore(containerURL: root)
            var reloads = 0
            let writer = QuotaViewWidgetSnapshotWriter(appGroupIdentifier: "test", containerURLProvider: { _ in root },
                                                        timelineReloader: { _ in reloads += 1 })
            for (offset, remaining, locale) in [(0, 72, "en"), (60, 72, "en"), (120, 71, "en"), (180, 71, "zh-Hans")] {
                let now = start.addingTimeInterval(Double(offset))
                let data = CurrentCodexPresentation(availability: .ready, planType: "plus", usedPercent: 100 - remaining,
                    remainingPercent: remaining, windowDurationMinutes: 300, resetsAt: start.addingTimeInterval(3600),
                    quotaWindows: [], sparkQuota: nil, creditBalance: nil, hasCredits: false, unlimitedCredits: false,
                    availableResetCredits: nil, lifetimeTokens: nil, recentDailyTokens: nil, recentDailyDate: nil,
                    tokenActivity: [], lastUpdatedAt: now)
                #expect(writer.publish(presentation: data, isAvailable: true, localeIdentifier: locale, now: now))
                let stored = try file.read(now: now)
                #expect(stored.generatedAt == (offset == 60 ? start : now))
                #expect(stored.localeIdentifier == locale)
                #expect(stored.provider?.primaryWindow?.remainingFraction == Double(remaining) / 100)
            }
            #expect(reloads == 3)
        }
    }

    @Test func testInterruptedDismissCannotHideReopenedCalendar() {
        var transition = GOUDANCalendarVisibilityTransition()
        transition.beginOpen()
        let stale = transition.beginDismiss()
        transition.beginOpen()
        let closed = transition.completeDismiss(token: stale)
        #expect(!closed)
        #expect(!transition.isDismissing)
        let final = transition.beginDismiss()
        let completed = transition.completeDismiss(token: final)
        #expect(completed)
    }

    @Test func testTrackingExcludesTransparentMargin() {
        let container = GOUDANCalendarHoverContainer(frame: NSRect(x: 0, y: 0, width: 500, height: 300),
            outerGlassInset: 42, onPointerEntered: {}, onPointerExited: {})
        container.bridge = NSRect(x: 222, y: 258, width: 56, height: 6)
        container.updateTrackingAreas()
        #expect(container.trackingAreas.contains { $0.rect == container.bridge })
        #expect(container.hitTest(NSPoint(x: 250, y: 260)) == nil)
        #expect(container.hitTest(NSPoint(x: 250, y: 250)) === container)
        #expect(container.trackingAreas.contains { $0.rect == container.bounds.insetBy(dx: 42, dy: 42) && !$0.options.contains(.inVisibleRect) })
    }

    @Test func testCalendarControllerExportsAppKitMouseTrackingSelectors() {
        let controller = GOUDANCalendarController(
            store: GOUDANWorkbenchStore(isPreviewMode: true),
            onOpenSettings: { _ in }
        )
        #expect(controller.responds(to: NSSelectorFromString("mouseEntered:")))
        #expect(controller.responds(to: NSSelectorFromString("mouseExited:")))
    }

    @Test func testShortAndReducedMotionTitlesStayStill() {
        _ = NSApplication.shared
        let rect = NSRect(x: 0, y: 0, width: 65, height: 22)
        let window = NSWindow(contentRect: rect, styleMask: .borderless, backing: .buffered, defer: false)
        let host = IslandScrollingTextHost(frame: rect)
        window.contentView = host
        for (text, reduced) in [("短", false), ("Long title with reduced motion", true)] {
            host.configure(text: text, font: .systemFont(ofSize: 13), color: .white,
                           visible: true, reduceMotion: reduced, shimmer: reduced)
            #expect(host.scrollAnimation == nil)
            #expect(host.shimmerAnimation == nil)
        }
    }

    @Test func testPlainTitleAndSweepFinish() throws {
        _ = NSApplication.shared
        let rect = NSRect(x: 0, y: 0, width: 65, height: 22)
        let window = NSWindow(contentRect: rect, styleMask: .borderless, backing: .buffered, defer: false)
        let host = IslandScrollingTextHost(frame: rect)
        window.contentView = host
        host.configure(text: "A long title that should settle", font: .systemFont(ofSize: 13), color: .white,
                       visible: true, reduceMotion: false, shimmer: true)
        let travel = try #require(host.scrollAnimation)
        let sweep = try #require(host.shimmerAnimation)
        #expect(travel.repeatCount == 0)
        #expect(sweep.repeatCount == 0)
        host.layer?.sublayers?.forEach { $0.removeAllAnimations() }
        let entry = try #require(NSEvent.enterExitEvent(with: .mouseEntered, location: .zero, modifierFlags: [],
            timestamp: 0, windowNumber: window.windowNumber, context: nil, eventNumber: 1, trackingNumber: 1, userData: nil))
        host.mouseEntered(with: entry)
        let replay = try #require(host.scrollAnimation)
        #expect(replay.repeatCount == 0)
        #expect(replay.timeOffset > 0)
        #expect(host.shimmerAnimation == nil)
        host.stop()
        host.mouseEntered(with: entry)
        #expect(host.scrollAnimation == nil)
    }
}
