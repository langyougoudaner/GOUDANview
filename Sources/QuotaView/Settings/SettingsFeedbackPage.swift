import AppKit

enum SettingsFeedbackResources {
    @MainActor
    static let appIcon: NSImage = {
        #if SWIFT_PACKAGE
        if let url = Bundle.module.url(forResource: "GOUDANviewAppIcon", withExtension: "png"),
           let image = NSImage(contentsOf: url) {
            return image
        }
        #endif
        if let url = Bundle.main.url(forResource: "AppIcon", withExtension: "icns"),
           let image = NSImage(contentsOf: url) {
            return image
        }
        return NSApplication.shared.applicationIconImage
    }()
}
