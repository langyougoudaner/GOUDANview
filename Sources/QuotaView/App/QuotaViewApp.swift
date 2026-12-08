import AppKit
import SwiftUI

@main
@MainActor
struct QuotaViewApp: App {
    @NSApplicationDelegateAdaptor(QuotaViewAppDelegate.self)
    private var appDelegate

    var body: some Scene {
        Settings {
            SettingsView(
                store: appDelegate.store,
                preferences: appDelegate.preferences,
                activityRuntime: appDelegate.activityRuntime,
                updateController: appDelegate.updateController,
                launchAtLogin: appDelegate.launchAtLogin,
                workbenchStore: appDelegate.workbenchStore,
                calendarController: appDelegate.calendarController,
                pageRouter: appDelegate.settingsPageRouter
            )
            .environment(\.locale, appDelegate.preferences.locale)
        }
        .windowResizability(.contentSize)
    }
}

@MainActor
final class QuotaViewAppDelegate: NSObject, NSApplicationDelegate {
    let store: CodexStatusStore
    let preferences: AppPreferences
    let activityRuntime: CodexActivityRuntime
    let updateController: AppUpdateController
    let launchAtLogin = LaunchAtLoginManager()
    let workbenchStore: GOUDANWorkbenchStore
    private(set) var calendarController: GOUDANCalendarController!
    let settingsPageRouter = GOUDANSettingsPageRouter()

    private let isGoudanPreview = ProcessInfo.processInfo.arguments.contains("--goudan-preview")
    private var settingsWindowController: QuotaViewSettingsWindowController?
    private var isPreparingTermination = false

    override init() {
        AstaSansFontRegistrar.registerBundledFonts()
        let preferences = AppPreferences()
        let statusStore = CodexStatusStore(preferences: preferences)
        self.preferences = preferences
        self.store = statusStore
        self.activityRuntime = CodexActivityRuntime(
            preferences: preferences,
            quotaStatusStore: statusStore
        )
        self.updateController = AppUpdateController()
        self.workbenchStore = GOUDANWorkbenchStore(isPreviewMode: isGoudanPreview)
        super.init()

        self.calendarController = GOUDANCalendarController(
            store: workbenchStore,
            onOpenSettings: { [weak self] page in
                self?.settingsWindowController?.openSettings(page: page)
            }
        )
    }

    func applicationDidFinishLaunching(
        _ notification: Notification
    ) {
        NSApp.applicationIconImage = SettingsFeedbackResources.appIcon
        updateController.start()
        let settings = QuotaViewSettingsWindowController(
            store: store,
            preferences: preferences,
            activityRuntime: activityRuntime,
            updateController: updateController,
            launchAtLogin: launchAtLogin,
            workbenchStore: workbenchStore,
            calendarController: calendarController
        )
        settingsWindowController = settings
        activityRuntime.onOpenSettings = { [weak settings] in settings?.openSettings() }

        if ProcessInfo.processInfo.arguments.contains("--enable-launch-at-login") {
            _ = launchAtLogin.setEnabled(true)
        }

        store.start()
        activityRuntime.start()
        calendarController.start()

        if isGoudanPreview {
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) { [weak self] in
                guard let self else { return }
                self.settingsWindowController?.openSettings(page: .calendar)
                self.calendarController.openCalendar(pinned: false, awaitFirstEntry: true)
            }
        }
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        settingsWindowController?.openSettings()
        return true
    }

    func applicationShouldTerminateAfterLastWindowClosed(
        _ sender: NSApplication
    ) -> Bool {
        false
    }

    func applicationShouldTerminate(
        _ sender: NSApplication
    ) -> NSApplication.TerminateReply {
        guard !isPreparingTermination else {
            return .terminateLater
        }

        isPreparingTermination = true
        calendarController.stop()
        Task {
            async let stopStatus: Void = store.stop()
            async let stopActivity: Void = activityRuntime.stop()
            _ = await (stopStatus, stopActivity)
            sender.reply(toApplicationShouldTerminate: true)
        }
        return .terminateLater
    }
}
