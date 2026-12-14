import AppKit
import Combine
import SwiftUI
import TackpadCore

final class TackpadAppDelegate: NSObject, NSApplicationDelegate {
    private let settings = AppSettings()
    private let settingsRouter = SettingsRouter()
    private lazy var coordinator = TackpadCoordinator(settings: settings)

    private var statusItem: NSStatusItem!
    private var popover: NSPopover!
    private var settingsWindow: NSWindow?
    private var previewPanel: NSPanel?
    private var hudPanel: NSPanel?
    private let hudModel = HUDViewModel()
    private var scrubPanel: NSPanel?
    private let scrubModel = AppScrubViewModel()
    private var clipboardPanel: NSPanel?
    private let clipboardModel = ClipboardScrubViewModel()
    private var shareAnchorWindow: NSWindow?
    private var switcherPanel: NSPanel?

    private var cancellables: Set<AnyCancellable> = []
    private var eventMonitor: Any?

    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.setActivationPolicy(.accessory)
        setupMainMenuShortcuts()
        setupStatusItemAndPopover()
        bindCoordinatorOverlays()

        coordinator.onUpdateAvailablePrompt = { [weak self] release in
            self?.presentUpdatePrompt(release)
        }
        coordinator.onShareClipboardItem = { [weak self] item in
            self?.presentSharePicker(for: item)
        }
        coordinator.start()

        // Ensure cursor association is always restored if process exits unexpectedly.
        atexit {
            CGAssociateMouseAndMouseCursorPosition(1)
        }
    }

    func applicationWillTerminate(_ notification: Notification) {
        coordinator.stop()
        if let eventMonitor {
            NSEvent.removeMonitor(eventMonitor)
        }
    }

    private func presentUpdatePrompt(_ release: ReleaseInfo) {
        NSApp.activate(ignoringOtherApps: true)
        let alert = NSAlert()
        alert.alertStyle = .informational
        alert.messageText = "Tackpad v\(release.version) is available"
        alert.informativeText = "You are currently running v\(coordinator.updateChecker.currentVersion). Download and install the update automatically?"
        alert.addButton(withTitle: "Update & Relaunch")
        alert.addButton(withTitle: "Later")
        if alert.runModal() == .alertFirstButtonReturn {
            coordinator.updateChecker.installAvailableUpdate()
        }
    }

    private func setupMainMenuShortcuts() {
        let mainMenu = NSMenu()
        let appMenuItem = NSMenuItem()
        mainMenu.addItem(appMenuItem)

        let appMenu = NSMenu()
        appMenu.addItem(withTitle: "Settings…", action: #selector(openSettingsAction), keyEquivalent: ",")
        appMenu.addItem(NSMenuItem.separator())
        appMenu.addItem(withTitle: "Quit Tackpad", action: #selector(quitAction), keyEquivalent: "q")
        appMenuItem.submenu = appMenu

        NSApp.mainMenu = mainMenu

        eventMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
            if event.modifierFlags.contains(.command) {
                if event.charactersIgnoringModifiers == "," {
                    self?.openSettings()
                    return nil
                } else if event.charactersIgnoringModifiers == "\\" {
                    withAnimation(.easeInOut(duration: 0.18)) {
                        self?.settingsRouter.isSidebarVisible.toggle()
                    }
                    return nil
                } else if event.charactersIgnoringModifiers?.lowercased() == "q" {
                    NSApp.terminate(nil)
                    return nil
                }
            }
            if event.keyCode == 53 { // Escape
                self?.coordinator.isZonePreviewVisible = false
                self?.coordinator.isAppSwitcherVisible = false
            }
            return event
        }
    }

    private func setupStatusItemAndPopover() {
        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        updateStatusIcon(enabled: settings.config.isEnabled)

        if let button = statusItem.button {
            button.target = self
            button.action = #selector(togglePopover(_:))
        }

        let contentView = MenuBarPopoverView(
            coordinator: coordinator,
            settings: settings,
            updateChecker: coordinator.updateChecker,
            onOpenSettings: { [weak self] in
                self?.popover.performClose(nil)
                self?.openSettings()
            },
            onTogglePreview: { [weak self] in
                self?.popover.performClose(nil)
                self?.coordinator.isZonePreviewVisible.toggle()
            },
            onCheckUpdates: { [weak self] in
                self?.coordinator.updateChecker.checkNow(manual: true) { release in
                    self?.presentUpdatePrompt(release)
                }
            },
            onDonate: { [weak self] in
                self?.popover.performClose(nil)
                NSWorkspace.shared.open(TackpadLinks.supportURL)
            },
            onQuit: {
                NSApp.terminate(nil)
            }
        )

        let hosting = NSHostingController(rootView: contentView)
        popover = NSPopover()
        popover.behavior = .transient
        popover.animates = true
        popover.appearance = NSAppearance(named: .darkAqua)
        popover.contentViewController = hosting

        settings.$config
            .map(\.isEnabled)
            .removeDuplicates()
            .receive(on: DispatchQueue.main)
            .sink { [weak self] enabled in
                self?.updateStatusIcon(enabled: enabled)
            }
            .store(in: &cancellables)
    }

    private func updateStatusIcon(enabled: Bool) {
        guard let button = statusItem.button else { return }
        button.image = makeStatusBarIcon(enabled: enabled)
        button.alphaValue = enabled ? 1.0 : 0.45
    }

    private func makeStatusBarIcon(enabled: Bool) -> NSImage {
        let size = NSSize(width: 20, height: 16)
        let image = NSImage(size: size, flipped: false) { _ in
            let outer = NSBezierPath(roundedRect: NSRect(x: 1.5, y: 2.0, width: 17, height: 12), xRadius: 3.0, yRadius: 3.0)
            outer.lineWidth = 1.5
            NSColor.labelColor.setStroke()
            outer.stroke()

            let leftRect = NSRect(x: 4.2, y: 4.5, width: 2.0, height: 7.0)
            let leftBar = NSBezierPath(roundedRect: leftRect, xRadius: 1.0, yRadius: 1.0)
            (enabled ? NSColor.labelColor.withAlphaComponent(0.65) : NSColor.secondaryLabelColor).setFill()
            leftBar.fill()

            let rightRect = NSRect(x: 13.8, y: 4.5, width: 2.0, height: 7.0)
            let rightBar = NSBezierPath(roundedRect: rightRect, xRadius: 1.0, yRadius: 1.0)
            (enabled ? NSColor.labelColor : NSColor.secondaryLabelColor).setFill()
            rightBar.fill()
            return true
        }
        image.isTemplate = true
        return image
    }

    @objc private func togglePopover(_ sender: AnyObject?) {
        guard let button = statusItem.button else { return }
        if popover.isShown {
            popover.performClose(sender)
        } else {
            coordinator.refreshSystemState()
            popover.show(relativeTo: button.bounds, of: button, preferredEdge: .minY)
            NSApp.activate(ignoringOtherApps: true)
        }
    }

    @objc private func openSettingsAction() {
        openSettings()
    }

    @objc private func quitAction() {
        NSApp.terminate(nil)
    }

    func openSettings() {
        if let window = settingsWindow {
            window.makeKeyAndOrderFront(nil)
            NSApp.activate(ignoringOtherApps: true)
            return
        }

        let root = SettingsView(coordinator: coordinator, settings: settings, router: settingsRouter)
        let hosting = NSHostingController(rootView: root)

        let window = NSWindow(contentViewController: hosting)
        window.title = "Tackpad Settings"
        window.styleMask = [.titled, .closable, .miniaturizable]
        window.titlebarAppearsTransparent = true
        window.backgroundColor = TackpadTheme.palette(for: settings.appTheme).nsWindowBackground
        window.appearance = NSAppearance(named: .darkAqua)
        window.setContentSize(NSSize(width: 690, height: 495))
        window.center()
        window.isReleasedWhenClosed = false
        window.makeKeyAndOrderFront(nil)

        settingsWindow = window
        NSApp.activate(ignoringOtherApps: true)
    }

    private func bindCoordinatorOverlays() {
        settings.$appTheme
            .removeDuplicates()
            .receive(on: DispatchQueue.main)
            .sink { [weak self] theme in
                let palette = TackpadTheme.palette(for: theme)
                self?.settingsWindow?.backgroundColor = palette.nsWindowBackground
                self?.scrubModel.palette = palette
                self?.clipboardModel.palette = palette
            }
            .store(in: &cancellables)

        coordinator.$appScrubState
            .receive(on: DispatchQueue.main)
            .sink { [weak self] state in
                self?.updateAppScrubStrip(state: state)
            }
            .store(in: &cancellables)

        coordinator.$clipboardScrubState
            .receive(on: DispatchQueue.main)
            .sink { [weak self] state in
                self?.updateClipboardScrubStrip(state: state)
            }
            .store(in: &cancellables)

        coordinator.$isZonePreviewVisible
            .removeDuplicates()
            .receive(on: DispatchQueue.main)
            .sink { [weak self] visible in
                self?.updateZonePreview(visible: visible)
            }
            .store(in: &cancellables)

        coordinator.$activeHUD
            .receive(on: DispatchQueue.main)
            .sink { [weak self] info in
                self?.updateFloatingHUD(info: info)
            }
            .store(in: &cancellables)

        coordinator.$isAppSwitcherVisible
            .removeDuplicates()
            .receive(on: DispatchQueue.main)
            .sink { [weak self] visible in
                self?.updateAppSwitcherHUD(visible: visible)
            }
            .store(in: &cancellables)
    }

    private func updateZonePreview(visible: Bool) {
        if !visible {
            previewPanel?.orderOut(nil)
            return
        }

        let view = EdgeZonesOverlayView(settings: settings) { [weak self] in
            self?.coordinator.isZonePreviewVisible = false
        }

        if previewPanel == nil {
            let panel = NSPanel(
                contentRect: NSRect(x: 0, y: 0, width: 380, height: 300),
                styleMask: [.borderless, .nonactivatingPanel],
                backing: .buffered,
                defer: false
            )
            panel.isFloatingPanel = true
            panel.level = .floating
            panel.backgroundColor = .clear
            panel.isOpaque = false
            panel.hasShadow = false
            panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
            previewPanel = panel
        }

        guard let panel = previewPanel else { return }
        panel.contentViewController = NSHostingController(rootView: view)
        if let screen = NSScreen.main {
            let size = panel.frame.size
            let origin = NSPoint(
                x: screen.frame.midX - size.width / 2,
                y: screen.frame.midY - size.height / 2
            )
            panel.setFrameOrigin(origin)
        }
        panel.orderFrontRegardless()
    }

    private func updateFloatingHUD(info: FloatingHUDInfo?) {
        guard let info else {
            hudModel.info = nil
            hudPanel?.orderOut(nil)
            return
        }

        hudModel.info = info
        if hudPanel == nil {
            let panel = NSPanel(
                contentRect: NSRect(x: 0, y: 0, width: 260, height: 44),
                styleMask: [.borderless, .nonactivatingPanel],
                backing: .buffered,
                defer: false
            )
            panel.isFloatingPanel = true
            panel.level = .statusBar
            panel.backgroundColor = .clear
            panel.isOpaque = false
            panel.hasShadow = false
            panel.ignoresMouseEvents = true
            panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
            panel.contentViewController = NSHostingController(rootView: ValueHUDHostView(model: hudModel))
            hudPanel = panel
        }

        guard let panel = hudPanel,
              let hosting = panel.contentViewController as? NSHostingController<ValueHUDHostView> else { return }
        hosting.view.layoutSubtreeIfNeeded()
        let measured = hosting.sizeThatFits(in: NSSize(width: 420, height: 60))
        let size = NSSize(width: max(200, measured.width), height: max(44, measured.height))
        panel.setContentSize(size)

        if let screen = NSScreen.main {
            let topAnchor = min(screen.visibleFrame.maxY, screen.frame.maxY - 38)
            let origin = NSPoint(
                x: screen.frame.midX - size.width / 2,
                y: topAnchor - size.height - 10
            )
            panel.setFrameOrigin(origin)
        }
        panel.orderFrontRegardless()
    }

    private func updateAppScrubStrip(state: AppScrubState?) {
        guard let state, !state.apps.isEmpty else {
            scrubModel.state = nil
            scrubPanel?.orderOut(nil)
            return
        }

        let screen = NSScreen.main
        let maxStripWidth = max(380, (screen?.visibleFrame.width ?? 1200) - 96)
        scrubModel.palette = TackpadTheme.palette(for: settings.appTheme)
        scrubModel.maxStripWidth = maxStripWidth
        scrubModel.expandUpward = settings.config.swapTopBottom
        scrubModel.state = state

        if scrubPanel == nil {
            let panel = NSPanel(
                contentRect: NSRect(x: 0, y: 0, width: 380, height: 365),
                styleMask: [.borderless, .nonactivatingPanel],
                backing: .buffered,
                defer: false
            )
            panel.isFloatingPanel = true
            panel.level = .statusBar
            panel.backgroundColor = .clear
            panel.isOpaque = false
            panel.hasShadow = false
            panel.ignoresMouseEvents = true
            panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
            panel.contentViewController = NSHostingController(rootView: AppScrubHostView(model: scrubModel))
            scrubPanel = panel
        }

        guard let panel = scrubPanel else { return }
        let count = CGFloat(state.apps.count)
        let rawWidth = count * 102 + max(0, count - 1) * 12 + 32
        let stripWidth = min(maxStripWidth, max(320, rawWidth))
        let size = NSSize(width: max(stripWidth, 380), height: 365)
        panel.setContentSize(size)

        if let screen {
            // Anchor the large app icon row near screen vertical center, leaving space below for window pills.
            let origin = NSPoint(
                x: screen.frame.midX - size.width / 2,
                y: screen.frame.midY - 265
            )
            panel.setFrameOrigin(origin)
        }
        panel.orderFrontRegardless()
    }

    private func updateClipboardScrubStrip(state: ClipboardScrubState?) {
        guard let state, !state.isEmpty else {
            clipboardModel.state = nil
            clipboardPanel?.orderOut(nil)
            return
        }

        let screen = NSScreen.main
        let stripWidth = max(480, (screen?.visibleFrame.width ?? 1200) - 48)
        clipboardModel.palette = TackpadTheme.palette(for: settings.appTheme)
        clipboardModel.stripWidth = stripWidth
        clipboardModel.expandUpward = settings.config.swapTopBottom
        clipboardModel.state = state

        let panelHeight: CGFloat = state.isHoldMode ? 196 : 410
        clipboardModel.onToggleHoldItem = { [weak self] id in self?.coordinator.toggleHoldItemSelection(id: id) }
        clipboardModel.onCopyHoldSelection = { [weak self] in self?.coordinator.copyHoldSelection() }
        clipboardModel.onPasteHoldSelection = { [weak self] in self?.coordinator.pasteHoldSelection() }
        clipboardModel.onDoneHoldMode = { [weak self] in self?.coordinator.finishHoldMode() }

        if clipboardPanel == nil {
            let panel = NSPanel(
                contentRect: NSRect(x: 0, y: 0, width: stripWidth, height: panelHeight),
                styleMask: [.borderless, .nonactivatingPanel],
                backing: .buffered,
                defer: false
            )
            panel.isFloatingPanel = true
            panel.level = .statusBar
            panel.backgroundColor = .clear
            panel.isOpaque = false
            panel.hasShadow = false
            panel.becomesKeyOnlyIfNeeded = true
            panel.ignoresMouseEvents = !state.isHoldMode
            panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
            panel.contentViewController = NSHostingController(rootView: ClipboardScrubHostView(model: clipboardModel))
            clipboardPanel = panel
        }

        guard let panel = clipboardPanel else { return }
        panel.ignoresMouseEvents = !state.isHoldMode
        let size = NSSize(width: stripWidth, height: panelHeight)
        panel.setContentSize(size)

        if let screen {
            let topAnchor = min(screen.visibleFrame.maxY, screen.frame.maxY - 38)
            let origin = NSPoint(
                x: screen.frame.midX - size.width / 2,
                y: topAnchor - size.height - 6
            )
            panel.setFrameOrigin(origin)
        }
        panel.orderFrontRegardless()
    }

    private func presentSharePicker(for item: ClipboardItem) {
        let shareItems = coordinator.clipboardController.shareItems(for: item)
        guard !shareItems.isEmpty else { return }

        if shareAnchorWindow == nil {
            let win = NSWindow(
                contentRect: NSRect(x: 0, y: 0, width: 2, height: 2),
                styleMask: [.borderless],
                backing: .buffered,
                defer: false
            )
            win.isOpaque = false
            win.backgroundColor = .clear
            win.level = .floating
            shareAnchorWindow = win
        }

        guard let win = shareAnchorWindow, let contentView = win.contentView else { return }
        if let screen = NSScreen.main {
            let topAnchor = min(screen.visibleFrame.maxY, screen.frame.maxY - 38)
            win.setFrameOrigin(NSPoint(x: screen.frame.midX, y: topAnchor - 120))
        }
        NSApp.activate(ignoringOtherApps: true)
        win.makeKeyAndOrderFront(nil)

        let picker = NSSharingServicePicker(items: shareItems)
        picker.show(relativeTo: contentView.bounds, of: contentView, preferredEdge: .minY)
    }

    private func updateAppSwitcherHUD(visible: Bool) {
        if !visible {
            switcherPanel?.orderOut(nil)
            return
        }

        let apps = coordinator.appSwitcherController.orderedRunningApps()
        let view = AppSwitcherHUDView(
            settings: settings,
            apps: apps,
            onSelect: { [weak self] app in
                if app.isHidden { app.unhide() }
                app.activate(options: [])
                self?.coordinator.isAppSwitcherVisible = false
            },
            onDismiss: { [weak self] in
                self?.coordinator.isAppSwitcherVisible = false
            }
        )

        if switcherPanel == nil {
            let panel = NSPanel(
                contentRect: NSRect(x: 0, y: 0, width: 420, height: 140),
                styleMask: [.borderless, .nonactivatingPanel],
                backing: .buffered,
                defer: false
            )
            panel.isFloatingPanel = true
            panel.level = .floating
            panel.backgroundColor = .clear
            panel.isOpaque = false
            panel.hasShadow = false
            panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
            switcherPanel = panel
        }

        guard let panel = switcherPanel else { return }
        let hosting = NSHostingController(rootView: view)
        let fitting = hosting.sizeThatFits(in: NSSize(width: 760, height: 180))
        panel.contentViewController = hosting
        panel.setContentSize(fitting)

        if let screen = NSScreen.main {
            let origin = NSPoint(
                x: screen.frame.midX - fitting.width / 2,
                y: screen.frame.midY - fitting.height / 2
            )
            panel.setFrameOrigin(origin)
        }
        panel.orderFrontRegardless()
    }
}
