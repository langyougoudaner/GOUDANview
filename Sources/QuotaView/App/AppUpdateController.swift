import Foundation
import Security

enum AppUpdateAvailability: Equatable {
    case available
    case debugBuild
    case notApplicationBundle
    case unexpectedBundleIdentifier
    case untrustedSignature
    case invalidConfiguration
}

struct AppUpdateEnvironment: Equatable {
    let isDebugBuild: Bool
    let isApplicationBundle: Bool
    let bundleIdentifier: String?
    let expectedBundleIdentifier: String
    let signingTeamIdentifier: String?
    let expectedSigningTeamIdentifier: String?
    let feedURLString: String?
    let publicEDKey: String?

    var availability: AppUpdateAvailability {
        .untrustedSignature
    }

    static func current(bundle: Bundle = .main) -> Self {
        #if DEBUG
        let isDebugBuild = true
        #else
        let isDebugBuild = false
        #endif

        return Self(
            isDebugBuild: isDebugBuild,
            isApplicationBundle: bundle.bundleURL.pathExtension.lowercased() == "app",
            bundleIdentifier: bundle.bundleIdentifier,
            expectedBundleIdentifier: "com.goudanview.app",
            signingTeamIdentifier: nil,
            expectedSigningTeamIdentifier: nil,
            feedURLString: nil,
            publicEDKey: nil
        )
    }
}

/// Local-only stub for GOUDANview (upstream Sparkle auto-updater removed so
/// custom local builds are never overwritten by upstream QuotaView releases).
@MainActor
final class AppUpdateController: ObservableObject {
    @Published private(set) var availability: AppUpdateAvailability
    @Published private(set) var canCheckForUpdates = false
    @Published private(set) var automaticallyChecksForUpdates = false

    init(environment: AppUpdateEnvironment? = nil) {
        let resolvedEnvironment = environment ?? .current()
        availability = resolvedEnvironment.availability
    }

    func start() {}
    func checkForUpdates() {}
    func setAutomaticallyChecksForUpdates(_ isEnabled: Bool) {
        automaticallyChecksForUpdates = false
    }
}
