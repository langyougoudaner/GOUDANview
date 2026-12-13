import AppKit
import Testing
@testable import QuotaView
@testable import QuotaViewCore

private actor RolloutProbe {
    var polls = 0
    var events: [CodexActivityHookEvent] = []
    func count() { polls += 1 }
    func record(_ update: CodexLocalRolloutDecodedUpdate) {
        if case .activity(let event) = update { events.append(event.event) }
    }
}

@Suite(.serialized)
struct QuietRuntimeTests {
    @MainActor @Test func clockStopsBeforeAndAfterWork() async throws {
        _ = NSApplication.shared
        let session = IslandSession(presentsWindows: false)
        defer { session.stop() }
        let original = session.board.state.onChange
        var changes = 0
        session.board.state.onChange = { changes += 1; original?() }
        session.update(english: false, remaining: nil, enabled: true, privacy: false, automaticPopupEnabled: false)
        try await Task.sleep(for: .milliseconds(150))
        let initial = changes
        #expect(initial > 0)
        try await Task.sleep(for: .milliseconds(1350))
        #expect(changes == initial)
        session.model.receive(Data(#"{"method":"turn/started","params":{"threadId":"quiet","turn":{"id":"one"}}}"#.utf8))
        let started = changes
        #expect(session.board.state.runningCount == 1)
        try await Task.sleep(for: .milliseconds(1350))
        #expect(changes > started)
        session.model.receive(Data(#"{"method":"turn/completed","params":{"threadId":"quiet","turn":{"id":"one","status":"completed"}}}"#.utf8))
        #expect(session.board.state.display?.state.allCompleted == true)
        let ended = changes
        try await Task.sleep(for: .milliseconds(1350))
        #expect(changes == ended)
    }

    @Test func idleRolloutSlowsAndNewLocalFileWakesIt() async throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        let sessions = root.appendingPathComponent("sessions")
        try FileManager.default.createDirectory(at: sessions, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: root) }
        let client = CodexLocalRolloutActivityClient(configuration: .init(isEnabled: true, codexHomeURL: root))
        let probe = RolloutProbe()
        await client.setActiveExecutionProvider { await probe.count(); return [] }
        await client.start(handler: { record, _ in await probe.record(record.update) }, connectionStateHandler: { _ in })
        try await Task.sleep(for: .milliseconds(400))
        try Data("scratch".utf8).write(to: sessions.appendingPathComponent("ignored.tmp"))
        try await Task.sleep(for: .milliseconds(1000))
        let idle = await probe.polls
        #expect(idle == 1)
        let file = sessions.appendingPathComponent("sample.jsonl")
        let lines = """
        {"type":"session_meta","payload":{"id":"quiet-session","source":"cli"}}
        {"type":"event_msg","ordinal":1,"payload":{"type":"task_started","turn_id":"one"}}

        """
        try Data(lines.utf8).write(to: file)
        try await Task.sleep(for: .milliseconds(1300))
        let active = await probe.polls
        #expect(active >= idle + 3)
        let handle = try FileHandle(forWritingTo: file)
        try handle.seekToEnd()
        try handle.write(contentsOf: Data("{\"type\":\"event_msg\",\"ordinal\":2,\"payload\":{\"type\":\"task_complete\",\"turn_id\":\"one\"}}\n".utf8))
        try handle.close()
        try await Task.sleep(for: .milliseconds(650))
        let events = await probe.events
        #expect(events == [.userPromptSubmit, .stop])
        await client.stop()
        let stopped = await probe.polls
        try Data(lines.utf8).write(to: sessions.appendingPathComponent("new.jsonl"))
        try await Task.sleep(for: .milliseconds(450))
        #expect(await probe.polls == stopped)
    }

    @Test func suspendedClientPausesAndResumesWithoutReplaying() async throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        let sessions = root.appendingPathComponent("sessions")
        try FileManager.default.createDirectory(at: sessions, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: root) }
        let client = CodexLocalRolloutActivityClient(configuration: .init(isEnabled: true, codexHomeURL: root))
        let probe = RolloutProbe()
        await client.setActiveExecutionProvider { await probe.count(); return [] }
        await client.start(handler: { record, _ in await probe.record(record.update) }, connectionStateHandler: { _ in })
        try await Task.sleep(for: .milliseconds(450))
        let initial = await probe.polls
        await client.noteLiveActivity()
        try await Task.sleep(for: .milliseconds(400))
        #expect(await probe.polls > initial)
        await client.setSuspended(true)
        let paused = await probe.polls
        let lines = """
        {"type":"session_meta","payload":{"id":"sleeping","source":"cli"}}
        {"type":"event_msg","ordinal":1,"payload":{"type":"task_started","turn_id":"one"}}

        """
        try Data(lines.utf8).write(to: sessions.appendingPathComponent("sleep.jsonl"))
        await client.noteLiveActivity()
        try await Task.sleep(for: .milliseconds(700))
        #expect(await probe.polls == paused)
        await client.setSuspended(false)
        try await Task.sleep(for: .milliseconds(600))
        #expect(await probe.events == [.userPromptSubmit])
        await client.recheck()
        #expect(await probe.events == [.userPromptSubmit])
        await client.stop()
    }

    @MainActor @Test func wakingScreenWhileSystemSleepsDoesNotResume() async throws {
        _ = NSApplication.shared
        let session = IslandSession(presentsWindows: false)
        defer { session.stop() }
        var wakes = 0
        session.onWake = { wakes += 1 }
        let center = NSWorkspace.shared.notificationCenter
        center.post(name: NSWorkspace.willSleepNotification, object: nil)
        center.post(name: NSWorkspace.screensDidSleepNotification, object: nil)
        center.post(name: NSWorkspace.screensDidWakeNotification, object: nil)
        #expect(wakes == 0)
        center.post(name: NSWorkspace.didWakeNotification, object: nil)
        #expect(wakes == 1)
    }

    @Test func suspensionDuringReadStopsBeforeNextFile() async throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        let sessions = root.appendingPathComponent("sessions")
        try FileManager.default.createDirectory(at: sessions, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: root) }
        let lines = """
        {"type":"session_meta","payload":{"id":"pause-test","source":"cli"}}
        {"type":"event_msg","payload":{"type":"task_started","turn_id":"one"}}

        """
        try Data(lines.utf8).write(to: sessions.appendingPathComponent("task.jsonl"))
        let client = CodexLocalRolloutActivityClient(configuration: .init(isEnabled: true, codexHomeURL: root))
        let probe = RolloutProbe()
        await client.setActiveExecutionProvider { [weak client] in
            await client?.setSuspended(true)
            await probe.count()
            return []
        }
        await client.start(handler: { record, _ in await probe.record(record.update) }, connectionStateHandler: { _ in })
        try await Task.sleep(for: .milliseconds(500))
        #expect(await probe.polls == 1)
        #expect(await probe.events.isEmpty)
        await client.setActiveExecutionProvider(nil)
        await client.setSuspended(false)
        try await Task.sleep(for: .milliseconds(500))
        #expect(await probe.events == [.userPromptSubmit])
        await client.stop()
    }

    @MainActor @Test func freshLocalTurnReachesActivityStore() async throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        let sessions = root.appendingPathComponent("sessions")
        try FileManager.default.createDirectory(at: sessions, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: root) }
        let client = CodexLocalRolloutActivityClient(configuration: .init(isEnabled: true, codexHomeURL: root))
        let store = CodexActivityStore(titleClient: CodexAppServerClient(executablePath: nil),
            sharedActivityClient: CodexSharedAppServerActivityClient(configuration: .init(isEnabled: false,
                socketURL: root.appendingPathComponent("unused.sock"), executablePath: nil)),
            localRolloutActivityClient: client, sessionDirectory: root)
        store.startNativeActivityNotifications()
        try await Task.sleep(for: .milliseconds(550))
        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        let lines = """
        {"type":"session_meta","payload":{"id":"fresh","source":"cli"}}
        {"timestamp":"\(formatter.string(from: Date()))","type":"event_msg","payload":{"type":"task_started","turn_id":"active"}}

        """
        try Data(lines.utf8).write(to: sessions.appendingPathComponent("fresh.jsonl"))
        try await Task.sleep(for: .milliseconds(1400))
        #expect(store.lifecycle == .active)
        #expect(store.presentation != .hidden)
        await store.stop()
    }

    @Test func movementOnSameDisplayDoesNotPostponeSwitch() {
        var dwell = IslandPointerScreenDwell()
        let initial = dwell.destination(pointer: "B", current: "A", blocked: false, now: 0)
        #expect(initial == nil)
        #expect(dwell.deadline == 0.15)
        for tick in 1...14 {
            let result = dwell.destination(pointer: "B", current: "A", blocked: false, now: Double(tick) / 100)
            #expect(result == nil)
            #expect(dwell.deadline == 0.15)
        }
        let destination = dwell.destination(pointer: "B", current: "A", blocked: false, now: 0.15)
        #expect(destination == "B")
        #expect(dwell.deadline == nil)
        _ = dwell.destination(pointer: "A", current: "B", blocked: false, now: 1)
        _ = dwell.destination(pointer: nil, current: "B", blocked: false, now: 1.1)
        #expect(dwell.deadline == nil)
    }

    @Test func pointerMustDwellWithoutDragging() {
        var dwell = IslandPointerScreenDwell()
        let results = [(0.0,"B",false), (0.08,"A",false), (0.16,"B",false), (0.4,"B",true),
                       (0.5,"B",false), (0.6,"B",false), (0.66,"B",false)].map {
            dwell.destination(pointer: $0.1, current: "A", blocked: $0.2, now: $0.0)
        }
        #expect(results == [nil, nil, nil, nil, nil, nil, "B"])
    }
}
