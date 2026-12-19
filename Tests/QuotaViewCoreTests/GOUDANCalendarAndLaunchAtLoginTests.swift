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

    func testIslandCubicBezierCurveMatchesBoundsAndHasZeroOvershoot() {
        let curve = IslandCubicBezier.appleEaseOut
        XCTAssertEqual(curve.evaluate(at: 0), 0, accuracy: 1e-6)
        XCTAssertEqual(curve.evaluate(at: 1), 1, accuracy: 1e-6)

        var previous = 0.0
        for step in 1...100 {
            let x = Double(step) / 100.0
            let y = curve.evaluate(at: x)
            XCTAssertGreaterThanOrEqual(y, previous, "Ease-out curve must stay monotonic")
            XCTAssertLessThanOrEqual(y, 1.0 + 1e-6, "Ease-out curve must never overshoot 1.0")
            previous = y
        }
        // Apple ease-out (0.22, 1.0, 0.36, 1.0) accelerates swiftly and settles gently.
        XCTAssertGreaterThan(curve.evaluate(at: 0.5), 0.80)
        XCTAssertEqual(IslandSurfaceMotion.duration(forCompact: false), 0.42, accuracy: 1e-6)
        XCTAssertEqual(IslandSurfaceMotion.duration(forCompact: true), 0.28, accuracy: 1e-6)
    }

    func testCalendarVisibilityTransitionInterruptsStaleDismissCompletion() {
        var transition = GOUDANCalendarVisibilityTransition()
        let openToken = transition.beginOpen()
        XCTAssertFalse(transition.isDismissing)
        XCTAssertEqual(openToken, 1)

        let dismissToken = transition.beginDismiss()
        XCTAssertTrue(transition.isDismissing)

        // Pointer re-enters mid-dismiss: open interrupts and invalidates stale dismiss token.
        let reopenToken = transition.beginOpen()
        XCTAssertFalse(transition.isDismissing)
        XCTAssertGreaterThan(reopenToken, dismissToken)
        XCTAssertFalse(transition.completeDismiss(token: dismissToken))

        // Subsequent clean dismiss completes normally with its matching token.
        let finalDismissToken = transition.beginDismiss()
        XCTAssertTrue(transition.isDismissing)
        XCTAssertTrue(transition.completeDismiss(token: finalDismissToken))
        XCTAssertFalse(transition.isDismissing)

        // Reduce Motion removes vertical slide offsets and shortens fade durations.
        XCTAssertGreaterThan(GOUDANCalendarPanelMotion.openOffsetY(reduceMotion: false), 0)
        XCTAssertGreaterThan(GOUDANCalendarPanelMotion.dismissOffsetY(reduceMotion: false), 0)
        XCTAssertEqual(GOUDANCalendarPanelMotion.openOffsetY(reduceMotion: true), 0)
        XCTAssertEqual(GOUDANCalendarPanelMotion.dismissOffsetY(reduceMotion: true), 0)
        XCTAssertLessThan(
            GOUDANCalendarPanelMotion.openDuration(reduceMotion: true),
            GOUDANCalendarPanelMotion.openDuration(reduceMotion: false)
        )
    }

    @MainActor
    func testCalendarControllerRespondsToAppKitTrackingSelectors() {
        let controller = GOUDANCalendarController(
            store: GOUDANWorkbenchStore(isPreviewMode: true),
            onOpenSettings: { _ in }
        )
        XCTAssertTrue(controller.responds(to: NSSelectorFromString("mouseEntered:")))
        XCTAssertTrue(controller.responds(to: NSSelectorFromString("mouseExited:")))
    }
}
