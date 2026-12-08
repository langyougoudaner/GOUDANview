import AppKit
import Foundation
import ServiceManagement

struct LaunchAtLoginServiceBridge {
    let status: () -> SMAppService.Status
    let register: () throws -> Void
    let unregister: () throws -> Void
    let openSystemLoginItems: () -> Void

    static let mainApp = LaunchAtLoginServiceBridge(
        status: { SMAppService.mainApp.status },
        register: { try SMAppService.mainApp.register() },
        unregister: { try SMAppService.mainApp.unregister() },
        openSystemLoginItems: { SMAppService.openSystemSettingsLoginItems() }
    )
}

/// Manages native macOS Launch at Login via `SMAppService.mainApp`
/// (no legacy LaunchAgent plist files).
@MainActor
final class LaunchAtLoginManager: ObservableObject {
    enum State: Equatable {
        case enabled
        case disabled
        case requiresApproval
        case unavailable

        var isToggleOn: Bool {
            self == .enabled || self == .requiresApproval
        }
    }

    @Published private(set) var state: State = .disabled
    @Published private(set) var lastErrorMessage: String?

    let isApplicationBundle: Bool
    private let service: LaunchAtLoginServiceBridge
    private var activeObserver: NSObjectProtocol?

    init(
        isApplicationBundle: Bool = Bundle.main.bundleURL.pathExtension.lowercased() == "app",
        service: LaunchAtLoginServiceBridge = .mainApp,
        observeAppActivation: Bool = true
    ) {
        self.isApplicationBundle = isApplicationBundle
        self.service = service
        refreshStatus()

        if observeAppActivation {
            activeObserver = NotificationCenter.default.addObserver(
                forName: NSApplication.didBecomeActiveNotification,
                object: nil,
                queue: .main
            ) { [weak self] _ in
                Task { @MainActor [weak self] in
                    self?.refreshStatus()
                }
            }
        }
    }

    deinit {
        if let activeObserver {
            NotificationCenter.default.removeObserver(activeObserver)
        }
    }

    var isEnabled: Bool {
        state.isToggleOn
    }

    var requiresApproval: Bool {
        state == .requiresApproval
    }

    func refreshStatus() {
        guard isApplicationBundle else {
            state = .unavailable
            return
        }
        switch service.status() {
        case .enabled:
            state = .enabled
            lastErrorMessage = nil
        case .requiresApproval:
            state = .requiresApproval
        case .notRegistered, .notFound:
            state = .disabled
        @unknown default:
            state = .disabled
        }
    }

    @discardableResult
    func setEnabled(_ enabled: Bool) -> Bool {
        lastErrorMessage = nil
        guard isApplicationBundle else {
            state = .unavailable
            return false
        }
        do {
            if enabled {
                if service.status() != .enabled {
                    try service.register()
                }
            } else {
                if service.status() != .notRegistered {
                    try service.unregister()
                }
            }
            refreshStatus()
            return enabled ? state.isToggleOn : (state == .disabled)
        } catch {
            refreshStatus()
            if enabled && state == .requiresApproval {
                lastErrorMessage = nil
                return true
            }
            lastErrorMessage = error.localizedDescription
            return false
        }
    }

    func openSystemLoginItems() {
        service.openSystemLoginItems()
    }
}
