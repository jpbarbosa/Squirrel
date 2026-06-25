//
//  ViewModel.swift
//  Squirrel
//
//  Created by A. Zheng (github.com/aheze) on 1/31/23.
//  Copyright © 2023 A. Zheng. All rights reserved.
//

import AppKit
import ApplicationServices
import Combine
import SwiftUI

/// Tiny `UserDefaults`-backed store. Replaces `@AppStorage`, which can't be used
/// inside an `@Observable` model. Reads fall back to the supplied default when the
/// key is absent (matching `@AppStorage` semantics).
enum Store {
    static func bool(_ key: String, _ fallback: Bool) -> Bool {
        UserDefaults.standard.object(forKey: key) as? Bool ?? fallback
    }

    static func int(_ key: String, _ fallback: Int) -> Int {
        UserDefaults.standard.object(forKey: key) as? Int ?? fallback
    }

    static func double(_ key: String, _ fallback: Double) -> Double {
        UserDefaults.standard.object(forKey: key) as? Double ?? fallback
    }

    static func string(_ key: String, _ fallback: String) -> String {
        UserDefaults.standard.object(forKey: key) as? String ?? fallback
    }

    static func write(_ value: Any?, _ key: String) {
        UserDefaults.standard.set(value, forKey: key)
    }
}

@MainActor
@Observable
final class ViewModel: NSObject {
    // MARK: - Preferences (persisted to UserDefaults via `didSet`)

    var enabled = Store.bool("enabled", Preferences.enabled) { didSet { Store.write(enabled, "enabled") } }
    var naturalScrolling = Store.bool("naturalScrolling", Preferences.naturalScrolling) { didSet { Store.write(naturalScrolling, "naturalScrolling") } }
    var pointerColor = Store.int("pointerColor", Preferences.pointerColor) { didSet { Store.write(pointerColor, "pointerColor") } }
    var pointerLength = Store.double("pointerLength", Preferences.pointerLength) { didSet { Store.write(pointerLength, "pointerLength") } }
    var pointerOpacity = Store.double("pointerOpacity", Preferences.pointerOpacity) { didSet { Store.write(pointerOpacity, "pointerOpacity") } }
    var pointerScaleRatio = Store.double("pointerScaleRatio", Preferences.pointerScaleRatio) { didSet { Store.write(pointerScaleRatio, "pointerScaleRatio") } }
    var launchSimulatorOnStartup = Store.bool("launchSimulatorOnStartup", Preferences.launchSimulatorOnStartup) { didSet { Store.write(launchSimulatorOnStartup, "launchSimulatorOnStartup") } }
    var quitIfSimulatorClosed = Store.bool("quitIfSimulatorClosed", Preferences.quitIfSimulatorClosed) { didSet { Store.write(quitIfSimulatorClosed, "quitIfSimulatorClosed") } }

    // MARK: - Scroll Properties

    /// Scroll in this many increments to the final value.
    var numberOfScrollSteps = Store.int("numberOfScrollSteps", Preferences.numberOfScrollSteps) { didSet { Store.write(numberOfScrollSteps, "numberOfScrollSteps") } }

    /// Stop scrolling after this timeout.
    var scrollInactivityTimeout = Store.double("scrollInactivityTimeout", Preferences.scrollInactivityTimeout) { didSet { Store.write(scrollInactivityTimeout, "scrollInactivityTimeout") } }

    /// How often to drag an increment.
    var scrollInterval = Store.double("scrollInterval", Preferences.scrollInterval) { didSet { Store.write(scrollInterval, "scrollInterval") } }

    /// Insets to cancel out the device bezels.
    var deviceBezelInsetTop = Store.double("deviceBezelInsetTop", Preferences.deviceBezelInsetTop) { didSet { Store.write(deviceBezelInsetTop, "deviceBezelInsetTop") } }
    var deviceBezelInsetLeft = Store.double("deviceBezelInsetLeft", Preferences.deviceBezelInsetLeft) { didSet { Store.write(deviceBezelInsetLeft, "deviceBezelInsetLeft") } }
    var deviceBezelInsetRight = Store.double("deviceBezelInsetRight", Preferences.deviceBezelInsetRight) { didSet { Store.write(deviceBezelInsetRight, "deviceBezelInsetRight") } }
    var deviceBezelInsetBottom = Store.double("deviceBezelInsetBottom", Preferences.deviceBezelInsetBottom) { didSet { Store.write(deviceBezelInsetBottom, "deviceBezelInsetBottom") } }

    /// The file path of the simulator.
    var simulatorPath = Store.string("simulatorPath", Preferences.simulatorPath) { didSet { Store.write(simulatorPath, "simulatorPath") } }

    /// How often to check if the simulator is open.
    var simulatorCheckFrequency = Store.double("simulatorCheckFrequency", Preferences.simulatorCheckFrequency) { didSet { Store.write(simulatorCheckFrequency, "simulatorCheckFrequency") } }

    /// The menu's maximum height.
    var menuMaximumHeight = Store.double("menuMaximumHeight", Preferences.menuMaximumHeight) { didSet { Store.write(menuMaximumHeight, "menuMaximumHeight") } }

    /// The menu's width.
    var menuWidth = Store.double("menuWidth", Preferences.menuWidth) { didSet { Store.write(menuWidth, "menuWidth") } }

    /// Multiply by the scale ratio to prevent clipping.
    var pointerWindowLength: CGFloat {
        pointerLength * pointerScaleRatio
    }

    // MARK: - General Properties

    /// Keeps track of whether accessibility permissions are granted.
    var permissionsGranted = false {
        didSet {
            /// Once permissions are granted, (re)register the event monitors so scrolling works.
            if permissionsGranted {
                start()
            }
        }
    }

    /// The current scroll interaction.
    var scrollInteraction: ScrollInteraction? {
        didSet {
            /// Show/position the pointer whenever the interaction changes.
            updatePointerWindow()
        }
    }

    // MARK: - Status Bar Properties

    @ObservationIgnored let statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
    @ObservationIgnored var popover: NSPopover?

    // MARK: - Internal (non-observed) state

    /// The timer that scrolls incrementally.
    @ObservationIgnored var timer: Timer?

    /// Stops the current scroll after a period of inactivity.
    @ObservationIgnored var inactivityTask: Task<Void, Never>?

    /// The window that contains the pointer.
    @ObservationIgnored var pointerWindow: NSWindow?

    /// True unless the cursor goes out of the simulator bounds, in which case stop further
    /// scroll action until scroll momentum stops.
    @ObservationIgnored var allowMomentumScroll = true

    /// Active `NSEvent` monitors, retained so they can be removed before re-registering.
    @ObservationIgnored var eventMonitors: [Any] = []

    /// Whether we've already registered the accessibility-permission observer.
    @ObservationIgnored private var observingPermissions = false

    /// When this is fired, redraw the menu.
    @ObservationIgnored let redrawPreferences = PassthroughSubject<Void, Never>()

    override init() {
        super.init()

        /// Configure the menu bar item.
        if let statusBarButton = statusItem.button {
            statusBarButton.image = NSImage(named: "MenuBarIcon")
            statusBarButton.image?.size = NSSize(width: 18, height: 18)
            statusBarButton.image?.isTemplate = true
            statusBarButton.action = #selector(togglePopover)
            statusBarButton.target = self
        }

        /// Sets `permissionsGranted`, whose `didSet` calls `start()` when access is available.
        loadPermissions()
    }

    // MARK: - Permissions

    func loadPermissions() {
        /// Equivalent to `AXIsProcessTrustedWithOptions` with the prompt option set to `false`.
        permissionsGranted = AXIsProcessTrusted()

        if !permissionsGranted, !observingPermissions {
            observingPermissions = true
            DistributedNotificationCenter.default().addObserver(
                forName: NSNotification.Name("com.apple.accessibility.api"),
                object: nil,
                queue: .main
            ) { [weak self] _ in
                Task { @MainActor in
                    try? await Task.sleep(for: .seconds(0.1))
                    self?.loadPermissions()
                }
            }
        }
    }

    // MARK: - Start Listening To Cursor Events

    func start() {
        /// Remove any existing monitors first so repeated calls don't stack duplicate handlers.
        for monitor in eventMonitors {
            NSEvent.removeMonitor(monitor)
        }

        eventMonitors = [
            NSEvent.addLocalMonitorForEvents(matching: [.scrollWheel], handler: { [weak self] event in
                self?.processScroll(event: event)
                return event
            }),
            NSEvent.addGlobalMonitorForEvents(matching: [.scrollWheel], handler: { [weak self] event in
                self?.processScroll(event: event)
            }),
            NSEvent.addLocalMonitorForEvents(matching: [.keyUp], handler: { [weak self] event in
                self?.processKey(event: event)
                return event
            }),
            NSEvent.addGlobalMonitorForEvents(matching: [.keyUp], handler: { [weak self] event in
                self?.processKey(event: event)
            }),
        ].compactMap { $0 }
    }

    /// Restart the inactivity timeout. Called on every scroll event; when it elapses
    /// without further scrolling, the current interaction stops.
    func bumpInactivity() {
        inactivityTask?.cancel()
        inactivityTask = Task { [weak self] in
            guard let timeout = self?.scrollInactivityTimeout else { return }
            try? await Task.sleep(for: .seconds(timeout))
            guard !Task.isCancelled else { return }
            self?.stopScroll()
        }
    }

    /// Show the pointer whenever there is a scroll interaction; hide it otherwise.
    func updatePointerWindow() {
        if let scrollInteraction {
            if pointerWindow == nil {
                let pointerView = PointerView(viewModel: self)
                let hostingController = NSHostingController(rootView: pointerView)
                let window = NSWindow(contentViewController: hostingController)
                window.isOpaque = false
                window.backgroundColor = .clear
                window.styleMask = .borderless
                window.hasShadow = false
                window.orderFront(nil)
                window.level = .init(rawValue: 100)

                pointerWindow = window
            }

            let point = CGPoint(
                x: scrollInteraction.initialPoint.x - (pointerWindowLength / 2),
                y: scrollInteraction.initialPoint.y + (pointerWindowLength / 2)
            )

            let convertedPoint = convertPointToScreen(point: point)
            pointerWindow?.setFrameOrigin(convertedPoint)
        } else {
            /// Delay removing the window to allow a SwiftUI animation.
            Task { [weak self] in
                try? await Task.sleep(for: .seconds(0.5))
                guard let self, self.scrollInteraction == nil else { return }
                self.pointerWindow?.close()
                self.pointerWindow = nil
            }
        }
    }

    // MARK: - Status Bar Methods

    @objc func togglePopover(sender: AnyObject) {
        if popover?.isShown == true {
            hidePopover(sender)
        } else {
            showPopover(sender)
        }
    }

    func showPopover(_ sender: AnyObject) {
        if let statusBarButton = statusItem.button {
            popover?.show(relativeTo: statusBarButton.bounds, of: statusBarButton, preferredEdge: NSRectEdge.maxY)

            /// From https://stackoverflow.com/a/73322639/14351818 - to dismiss the popover after tapping outside
            popover?.contentViewController?.view.window?.makeKey()
        }
    }

    func hidePopover(_ sender: AnyObject) {
        popover?.performClose(sender)
    }
}

extension ViewModel: NSPopoverDelegate {
    func popoverWillShow(_ notification: Notification) {
        NSApp.activate()
    }
}
