import AppKit
import Foundation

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

    @discardableResult
    public func switchApp(direction: AppSwitchDirection) -> NSRunningApplication? {
        let apps = orderedRunningApps()
        guard apps.count > 1 else { return apps.first }

        let target: NSRunningApplication
        switch direction {
        case .next:
            // Index 0 is frontmost app; switch to the previously active app at index 1.
            target = apps[1]
        case .previous:
            // Cycle backward to the oldest app in MRU and promote it.
            target = apps[apps.count - 1]
        }

        if target.isHidden {
            target.unhide()
        }
        target.activate(options: [])
        return target
    }
}
