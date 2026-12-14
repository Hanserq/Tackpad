import AppKit
import ApplicationServices
import Foundation

public struct BrowserTabTarget: Equatable, Sendable {
    public let bundleIdentifier: String
    public let windowID: Int
    public let tabIndex: Int

    public init(bundleIdentifier: String, windowID: Int, tabIndex: Int) {
        self.bundleIdentifier = bundleIdentifier
        self.windowID = windowID
        self.tabIndex = tabIndex
    }
}

public struct AppWindowItem: Identifiable, Equatable, @unchecked Sendable {
    public let id: String
    public let title: String
    public let isFullScreen: Bool
    public let isMinimized: Bool
    public let axWindow: AXUIElement?
    public let browserTab: BrowserTabTarget?

    public init(
        id: String,
        title: String,
        isFullScreen: Bool,
        isMinimized: Bool,
        axWindow: AXUIElement? = nil,
        browserTab: BrowserTabTarget? = nil
    ) {
        self.id = id
        self.title = title
        self.isFullScreen = isFullScreen
        self.isMinimized = isMinimized
        self.axWindow = axWindow
        self.browserTab = browserTab
    }

    public static func == (lhs: AppWindowItem, rhs: AppWindowItem) -> Bool {
        lhs.id == rhs.id
            && lhs.title == rhs.title
            && lhs.isFullScreen == rhs.isFullScreen
            && lhs.isMinimized == rhs.isMinimized
            && lhs.browserTab == rhs.browserTab
    }
}

public final class AppSwitcherController {
    private var mruPIDs: [pid_t] = []
    private var observers: [NSObjectProtocol] = []
    private let ownPID = ProcessInfo.processInfo.processIdentifier

    public init() {
        seedInitialApps()
        let nc = NSWorkspace.shared.notificationCenter

        observers.append(nc.addObserver(
            forName: NSWorkspace.didActivateApplicationNotification,
            object: nil,
            queue: .main
        ) { [weak self] note in
            guard let app = note.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication else { return }
            self?.recordActivation(app)
        })

        observers.append(nc.addObserver(
            forName: NSWorkspace.didTerminateApplicationNotification,
            object: nil,
            queue: .main
        ) { [weak self] note in
            guard let app = note.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication else { return }
            self?.mruPIDs.removeAll { $0 == app.processIdentifier }
        })
    }

    deinit {
        let nc = NSWorkspace.shared.notificationCenter
        for obs in observers {
            nc.removeObserver(obs)
        }
    }

    private func seedInitialApps() {
        let regular = NSWorkspace.shared.runningApplications.filter {
            $0.activationPolicy == .regular && $0.processIdentifier != ownPID && !$0.isTerminated
        }
        if let front = NSWorkspace.shared.frontmostApplication,
           front.activationPolicy == .regular,
           front.processIdentifier != ownPID {
            mruPIDs = [front.processIdentifier] + regular
                .filter { $0.processIdentifier != front.processIdentifier }
                .map(\.processIdentifier)
        } else {
            mruPIDs = regular.map(\.processIdentifier)
        }
    }

    private func recordActivation(_ app: NSRunningApplication) {
        guard app.activationPolicy == .regular, app.processIdentifier != ownPID else { return }
        mruPIDs.removeAll { $0 == app.processIdentifier }
        mruPIDs.insert(app.processIdentifier, at: 0)
    }

    public func orderedRunningApps() -> [NSRunningApplication] {
        let byPID = Dictionary(
            uniqueKeysWithValues: NSWorkspace.shared.runningApplications
                .filter { $0.activationPolicy == .regular && $0.processIdentifier != ownPID && !$0.isTerminated }
                .map { ($0.processIdentifier, $0) }
        )

        var result: [NSRunningApplication] = []
        var seen: Set<pid_t> = []

        for pid in mruPIDs {
            if let app = byPID[pid] {
                result.append(app)
                seen.insert(pid)
            }
        }
        for (pid, app) in byPID where !seen.contains(pid) {
            result.append(app)
            mruPIDs.append(pid)
        }
        return result
    }

    private enum BrowserKind {
        case safari
        case chromium
    }

    private static let supportedBrowsers: [String: BrowserKind] = [
        "com.apple.Safari": .safari,
        "com.google.Chrome": .chromium,
        "com.brave.Browser": .chromium,
        "com.microsoft.edgemac": .chromium,
    ]

    public func isSupportedBrowser(_ app: NSRunningApplication) -> Bool {
        guard let bid = app.bundleIdentifier else { return false }
        return Self.supportedBrowsers[bid] != nil
    }

    public func windows(for app: NSRunningApplication, includeBrowserTabs: Bool = false) -> [AppWindowItem] {
        let axItems = realAXWindows(for: app)
        if includeBrowserTabs, isSupportedBrowser(app) {
            let tabItems = browserTabItems(for: app, axWindows: axItems)
            if !tabItems.isEmpty {
                return tabItems
            }
        }
        return axItems
    }

    private func realAXWindows(for app: NSRunningApplication) -> [AppWindowItem] {
        guard AXIsProcessTrusted() else { return [] }
        let pid = app.processIdentifier
        let appName = app.localizedName ?? "App"
        let appElement = AXUIElementCreateApplication(pid)
        var value: CFTypeRef?
        guard AXUIElementCopyAttributeValue(appElement, kAXWindowsAttribute as CFString, &value) == .success,
              let rawWindows = value as? [AXUIElement] else {
            return []
        }

        var items: [AppWindowItem] = []
        for (idx, win) in rawWindows.enumerated() {
            var roleRef: CFTypeRef?
            if AXUIElementCopyAttributeValue(win, kAXRoleAttribute as CFString, &roleRef) == .success,
               let role = roleRef as? String, role != (kAXWindowRole as String) {
                continue
            }

            var subroleRef: CFTypeRef?
            let subrole = (AXUIElementCopyAttributeValue(win, kAXSubroleAttribute as CFString, &subroleRef) == .success)
                ? (subroleRef as? String)
                : nil

            var fsRef: CFTypeRef?
            let isFullScreenAttr = (AXUIElementCopyAttributeValue(win, "AXFullScreen" as CFString, &fsRef) == .success)
                ? ((fsRef as? Bool) ?? false)
                : false

            let frame = axWindowFrame(win)
            let isFullScreen = isFullScreenAttr || (frame.map(isScreenSized) ?? false)

            // Only keep real standard windows or full-screen windows; ignore floating/helper/backing surfaces.
            if !isFullScreen && subrole != (kAXStandardWindowSubrole as String) {
                continue
            }
            if let frame, frame.width < 150 || frame.height < 150 {
                continue
            }

            var titleRef: CFTypeRef?
            let rawTitle = (AXUIElementCopyAttributeValue(win, kAXTitleAttribute as CFString, &titleRef) == .success)
                ? (titleRef as? String)?.trimmingCharacters(in: .whitespacesAndNewlines)
                : nil

            // Skip untitled helper windows unless genuinely full-screen.
            if (rawTitle == nil || rawTitle?.isEmpty == true) && !isFullScreen {
                continue
            }

            var minRef: CFTypeRef?
            let isMinimized = (AXUIElementCopyAttributeValue(win, kAXMinimizedAttribute as CFString, &minRef) == .success)
                ? ((minRef as? Bool) ?? false)
                : false

            let displayTitle: String
            if let rawTitle, !rawTitle.isEmpty {
                displayTitle = rawTitle
            } else {
                displayTitle = "\(appName) (Full Screen)"
            }

            items.append(AppWindowItem(
                id: "\(pid)-ax-\(idx)-\(displayTitle)",
                title: displayTitle,
                isFullScreen: isFullScreen,
                isMinimized: isMinimized,
                axWindow: win
            ))
        }
        return items
    }

    private func browserTabItems(for app: NSRunningApplication, axWindows: [AppWindowItem]) -> [AppWindowItem] {
        guard let bid = app.bundleIdentifier, let kind = Self.supportedBrowsers[bid] else { return [] }
        let titleProp = (kind == .safari) ? "name" : "title"
        let script = """
        tell application id "\(bid)"
            set outText to ""
            repeat with w in windows
                try
                    set wid to id of w
                    set tc to count of tabs of w
                    repeat with i from 1 to tc
                        set ttitle to \(titleProp) of tab i of w
                        set outText to outText & (wid as text) & "\\t" & (i as text) & "\\t" & ttitle & linefeed
                    end repeat
                end try
            end repeat
            return outText
        end tell
        """
        guard let output = runAppleScript(script) else { return [] }

        let fullScreenTitles = Set(axWindows.filter(\.isFullScreen).map(\.title))
        var result: [AppWindowItem] = []
        for line in output.split(whereSeparator: \.isNewline) {
            let parts = line.split(separator: "\t", maxSplits: 2, omittingEmptySubsequences: false)
            guard parts.count == 3,
                  let wid = Int(parts[0].trimmingCharacters(in: .whitespaces)),
                  let tabIdx = Int(parts[1].trimmingCharacters(in: .whitespaces)) else {
                continue
            }
            let title = String(parts[2]).trimmingCharacters(in: .whitespacesAndNewlines)
            let displayTitle = title.isEmpty ? "\(app.localizedName ?? "Tab") \(tabIdx)" : title
            let isFS = fullScreenTitles.contains(displayTitle)
            result.append(AppWindowItem(
                id: "\(bid)-\(wid)-\(tabIdx)",
                title: displayTitle,
                isFullScreen: isFS,
                isMinimized: false,
                axWindow: nil,
                browserTab: BrowserTabTarget(bundleIdentifier: bid, windowID: wid, tabIndex: tabIdx)
            ))
        }
        return result
    }

    private func runAppleScript(_ source: String) -> String? {
        let proc = Process()
        proc.executableURL = URL(fileURLWithPath: "/usr/bin/osascript")
        proc.arguments = ["-e", source]
        let outPipe = Pipe()
        proc.standardOutput = outPipe
        proc.standardError = FileHandle.nullDevice
        do {
            try proc.run()
            proc.waitUntilExit()
            guard proc.terminationStatus == 0 else { return nil }
            let data = outPipe.fileHandleForReading.readDataToEndOfFile()
            return String(data: data, encoding: .utf8)
        } catch {
            return nil
        }
    }

    private func axWindowFrame(_ win: AXUIElement) -> CGRect? {
        var posRef: CFTypeRef?
        var sizeRef: CFTypeRef?
        guard AXUIElementCopyAttributeValue(win, kAXPositionAttribute as CFString, &posRef) == .success,
              AXUIElementCopyAttributeValue(win, kAXSizeAttribute as CFString, &sizeRef) == .success,
              let posVal = posRef,
              let sizeVal = sizeRef else {
            return nil
        }
        var point = CGPoint.zero
        var size = CGSize.zero
        guard AXValueGetValue(posVal as! AXValue, .cgPoint, &point),
              AXValueGetValue(sizeVal as! AXValue, .cgSize, &size) else {
            return nil
        }
        return CGRect(origin: point, size: size)
    }

    private func isScreenSized(_ rect: CGRect) -> Bool {
        NSScreen.screens.contains { screen in
            abs(rect.width - screen.frame.width) <= 4 && abs(rect.height - screen.frame.height) <= 4
        }
    }

    public func activate(_ target: NSRunningApplication, windowItem: AppWindowItem? = nil) {
        if target.isHidden {
            target.unhide()
        }

        if let tab = windowItem?.browserTab, let kind = Self.supportedBrowsers[tab.bundleIdentifier] {
            let tabSwitchLine = (kind == .safari)
                ? "set current tab of w to tab \(tab.tabIndex) of w"
                : "set active tab index of w to \(tab.tabIndex)"
            let script = """
            tell application id "\(tab.bundleIdentifier)"
                set w to window id \(tab.windowID)
                \(tabSwitchLine)
                set index of w to 1
                activate
            end tell
            """
            DispatchQueue.global(qos: .userInteractive).async {
                _ = self.runAppleScript(script)
            }
            target.activate(options: [])
            return
        }

        let window = windowItem?.axWindow
        if let window {
            var minRef: CFTypeRef?
            if AXUIElementCopyAttributeValue(window, kAXMinimizedAttribute as CFString, &minRef) == .success,
               (minRef as? Bool) == true {
                AXUIElementSetAttributeValue(window, kAXMinimizedAttribute as CFString, kCFBooleanFalse)
            }
            AXUIElementSetAttributeValue(window, kAXMainAttribute as CFString, kCFBooleanTrue)
            AXUIElementPerformAction(window, kAXRaiseAction as CFString)
        }
        target.activate(options: [])
        if let window {
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.04) {
                AXUIElementSetAttributeValue(window, kAXMainAttribute as CFString, kCFBooleanTrue)
                AXUIElementPerformAction(window, kAXRaiseAction as CFString)
            }
        }
    }

    @discardableResult
    public func switchApp(toIndex index: Int) -> NSRunningApplication? {
        let apps = orderedRunningApps()
        guard !apps.isEmpty else { return nil }
        let safeIdx = ((index % apps.count) + apps.count) % apps.count
        let target = apps[safeIdx]
        activate(target)
        return target
    }
}
