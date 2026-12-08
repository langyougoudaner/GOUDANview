import AppKit
import ServiceManagement
import XCTest
@testable import QuotaView

final class GOUDANCalendarAndLaunchAtLoginTests: XCTestCase {
    @MainActor
    func testCalendarHoverContainerBlocksClicksInsideGlassCardAndPassesThroughOuterMargin() {
        let inset: CGFloat = 42
        let frame = NSRect(x: 0, y: 0, width: 1060 + inset * 2, height: 713 + inset * 2)
        let container = GOUDANCalendarHoverContainer(
            frame: frame,
            outerGlassInset: inset,
            onPointerEntered: {},
            onPointerExited: {}
        )

        // Subview that returns nil for blank space (simulating transparent hosting areas)
        final class BlankPassthroughSubview: NSView {
            override func hitTest(_ point: NSPoint) -> NSView? { nil }
        }
        let subview = BlankPassthroughSubview(frame: container.bounds)
        container.addSubview(subview)

        // Click inside the visible glass card must be captured by the calendar container
        let insideCenter = NSPoint(x: frame.midX, y: frame.midY)
        XCTAssertTrue(container.hitTest(insideCenter) === container)

        let justInsideEdge = NSPoint(x: inset + 1, y: inset + 1)
        XCTAssertTrue(container.hitTest(justInsideEdge) === container)

        // Clicks inside the 42pt transparent shadow margin must pass through (return nil)
        XCTAssertNil(container.hitTest(NSPoint(x: 10, y: 10)))
        XCTAssertNil(container.hitTest(NSPoint(x: inset - 1, y: frame.midY)))
        XCTAssertNil(container.hitTest(NSPoint(x: frame.maxX - 10, y: frame.midY)))
        XCTAssertNil(container.hitTest(NSPoint(x: frame.midX, y: frame.maxY - 10)))
    }

    @MainActor
    func testLaunchAtLoginManagerHandlesRegisterUnregisterAndRequiresApproval() {
        var currentStatus: SMAppService.Status = .notRegistered
        var registerCount = 0
        var unregisterCount = 0
        var openLoginItemsCount = 0

        let manager = LaunchAtLoginManager(
            isApplicationBundle: true,
            service: LaunchAtLoginServiceBridge(
                status: { currentStatus },
                register: {
                    registerCount += 1
                    currentStatus = .requiresApproval
                },
                unregister: {
                    unregisterCount += 1
                    currentStatus = .notRegistered
                },
                openSystemLoginItems: {
                    openLoginItemsCount += 1
                }
            ),
            observeAppActivation: false
        )

        XCTAssertEqual(manager.state, .disabled)
        XCTAssertFalse(manager.isEnabled)
        XCTAssertFalse(manager.requiresApproval)

        // Register transitions to requiresApproval
        XCTAssertTrue(manager.setEnabled(true))
        XCTAssertEqual(registerCount, 1)
        XCTAssertEqual(manager.state, .requiresApproval)
        XCTAssertTrue(manager.isEnabled)
        XCTAssertTrue(manager.requiresApproval)

        // Opening system settings invokes bridge
        manager.openSystemLoginItems()
        XCTAssertEqual(openLoginItemsCount, 1)

        // User approves in System Settings -> refreshStatus reflects .enabled
        currentStatus = .enabled
        manager.refreshStatus()
        XCTAssertEqual(manager.state, .enabled)
        XCTAssertTrue(manager.isEnabled)
        XCTAssertFalse(manager.requiresApproval)

        // Disabling unregisters
        XCTAssertTrue(manager.setEnabled(false))
        XCTAssertEqual(unregisterCount, 1)
        XCTAssertEqual(manager.state, .disabled)
        XCTAssertFalse(manager.isEnabled)
    }

    @MainActor
    func testLaunchAtLoginManagerReportsUnavailableOutsideAppBundle() {
        let manager = LaunchAtLoginManager(
            isApplicationBundle: false,
            service: LaunchAtLoginServiceBridge(
                status: { .notRegistered },
                register: {},
                unregister: {},
                openSystemLoginItems: {}
            ),
            observeAppActivation: false
        )

        XCTAssertEqual(manager.state, .unavailable)
        XCTAssertFalse(manager.isEnabled)
        XCTAssertFalse(manager.setEnabled(true))
    }

    @MainActor
    func testLaunchAtLoginManagerClearsErrorWhenRegisterTransitionsToRequiresApproval() {
        var currentStatus: SMAppService.Status = .notRegistered
        let manager = LaunchAtLoginManager(
            isApplicationBundle: true,
            service: LaunchAtLoginServiceBridge(
                status: { currentStatus },
                register: {
                    currentStatus = .requiresApproval
                    throw NSError(domain: "SMAppServiceErrorDomain", code: 1, userInfo: [NSLocalizedDescriptionKey: "Operation not permitted"])
                },
                unregister: { currentStatus = .notRegistered },
                openSystemLoginItems: {}
            ),
            observeAppActivation: false
        )

        XCTAssertTrue(manager.setEnabled(true))
        XCTAssertEqual(manager.state, .requiresApproval)
        XCTAssertTrue(manager.requiresApproval)
        XCTAssertNil(manager.lastErrorMessage)
    }
}
