import AppKit
import Foundation

public struct ReleaseInfo: Equatable, Sendable {
    public let version: String
    public let releaseURL: URL
    public let notes: String

    public init(version: String, releaseURL: URL, notes: String = "") {
        self.version = version
        self.releaseURL = releaseURL
        self.notes = notes
    }
}

public enum UpdateCheckStatus: Equatable, Sendable {
    case idle
    case checking
    case upToDate(version: String)
    case updateAvailable(ReleaseInfo)
    case failed(String)
}

public enum UpdateScheduleLogic {
    public static let sevenDaysSeconds: TimeInterval = 7 * 24 * 60 * 60

    public static func shouldRunScheduledCheck(
        autoEnabled: Bool,
        lastCheck: Date?,
        now: Date = Date()
    ) -> Bool {
        guard autoEnabled else { return false }
        guard let lastCheck else { return true }
        return now.timeIntervalSince(lastCheck) >= sevenDaysSeconds
    }

    public static func isNewerVersion(_ candidate: String, than current: String) -> Bool {
        let a = parseVersionComponents(candidate)
        let b = parseVersionComponents(current)
        let count = max(a.count, b.count)
        for i in 0..<count {
            let va = i < a.count ? a[i] : 0
            let vb = i < b.count ? b[i] : 0
            if va != vb {
                return va > vb
            }
        }
        return false
    }

    public static func normalizeVersionTag(_ raw: String) -> String {
        raw.trimmingCharacters(in: .whitespacesAndNewlines)
            .replacingOccurrences(of: "^[vV]", with: "", options: .regularExpression)
    }

    private static func parseVersionComponents(_ raw: String) -> [Int] {
        let cleaned = normalizeVersionTag(raw)
            .split(separator: "-", maxSplits: 1)
            .first
            .map(String.init) ?? ""
        return cleaned.split(separator: ".").map { Int($0) ?? 0 }
    }
}

public final class UpdateChecker: ObservableObject {
    public static let releasesPageURL = URL(string: "https://github.com/Hanserq/Tackpad/releases/latest")!
    private static let latestAPIURL = URL(string: "https://api.github.com/repos/Hanserq/Tackpad/releases/latest")!
    private static let lastCheckKey = "com.local.tackpad.lastUpdateCheckDate"
    private static let lastPromptedVersionKey = "com.local.tackpad.lastPromptedUpdateVersion"

    @Published public var status: UpdateCheckStatus = .idle
    @Published public var availableRelease: ReleaseInfo?

    public let currentVersion: String
    private let defaults: UserDefaults
    private var scheduledTimer: Timer?

    private struct GitHubReleaseResponse: Decodable {
        let tag_name: String
        let html_url: String
        let body: String?
    }

    public init(
        currentVersion: String = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "1.0.0",
        defaults: UserDefaults = .standard
    ) {
        self.currentVersion = currentVersion
        self.defaults = defaults
    }

    deinit {
        scheduledTimer?.invalidate()
    }

    public var lastCheckDate: Date? {
        get { defaults.object(forKey: Self.lastCheckKey) as? Date }
        set { defaults.set(newValue, forKey: Self.lastCheckKey) }
    }

    public func startPeriodicChecks(isAutoEnabled: @escaping () -> Bool, onNewReleaseFound: @escaping (ReleaseInfo) -> Void) {
        scheduledTimer?.invalidate()

        // Check on launch if 7+ days have elapsed since the previous check.
        DispatchQueue.main.asyncAfter(deadline: .now() + 4.0) { [weak self] in
            self?.runScheduledCheckIfDue(isAutoEnabled: isAutoEnabled, onNewReleaseFound: onNewReleaseFound)
        }

        // Re-evaluate once every 12 hours while the menu bar app stays running.
        scheduledTimer = Timer.scheduledTimer(withTimeInterval: 12 * 60 * 60, repeats: true) { [weak self] _ in
            self?.runScheduledCheckIfDue(isAutoEnabled: isAutoEnabled, onNewReleaseFound: onNewReleaseFound)
        }
    }

    public func stop() {
        scheduledTimer?.invalidate()
        scheduledTimer = nil
    }

    public func runScheduledCheckIfDue(isAutoEnabled: () -> Bool, onNewReleaseFound: @escaping (ReleaseInfo) -> Void) {
        guard UpdateScheduleLogic.shouldRunScheduledCheck(autoEnabled: isAutoEnabled(), lastCheck: lastCheckDate) else {
            return
        }
        checkNow(manual: false, onNewReleaseFound: onNewReleaseFound)
    }

    public func checkNow(manual: Bool, onNewReleaseFound: ((ReleaseInfo) -> Void)? = nil) {
        if case .checking = status { return }
        if manual {
            DispatchQueue.main.async {
                self.status = .checking
            }
        }

        var request = URLRequest(url: Self.latestAPIURL, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 10)
        request.setValue("application/vnd.github+json", forHTTPHeaderField: "Accept")
        request.setValue("Tackpad/\(currentVersion)", forHTTPHeaderField: "User-Agent")

        let config = URLSessionConfiguration.ephemeral
        config.httpCookieAcceptPolicy = .never
        config.httpShouldSetCookies = false
        let session = URLSession(configuration: config)

        session.dataTask(with: request) { [weak self] data, response, error in
            defer { session.finishTasksAndInvalidate() }
            guard let self else { return }

            if let error {
                if manual {
                    DispatchQueue.main.async {
                        self.status = .failed(error.localizedDescription)
                    }
                }
                return
            }

            guard let http = response as? HTTPURLResponse else { return }
            if http.statusCode == 404 {
                // Repo has no published Releases yet; treat quietly as up to date.
                self.lastCheckDate = Date()
                DispatchQueue.main.async {
                    self.availableRelease = nil
                    if manual {
                        self.status = .upToDate(version: self.currentVersion)
                    }
                }
                return
            }

            guard (200...299).contains(http.statusCode), let data else {
                if manual {
                    DispatchQueue.main.async {
                        self.status = .failed("HTTP \(http.statusCode)")
                    }
                }
                return
            }

            do {
                let decoded = try JSONDecoder().decode(GitHubReleaseResponse.self, from: data)
                self.lastCheckDate = Date()
                let latest = UpdateScheduleLogic.normalizeVersionTag(decoded.tag_name)

                if UpdateScheduleLogic.isNewerVersion(latest, than: self.currentVersion) {
                    let parsedURL = URL(string: decoded.html_url)
                    let safeURL = (parsedURL?.host == "github.com") ? parsedURL! : Self.releasesPageURL
                    let release = ReleaseInfo(version: latest, releaseURL: safeURL, notes: decoded.body ?? "")
                    let lastPrompted = self.defaults.string(forKey: Self.lastPromptedVersionKey)

                    DispatchQueue.main.async {
                        self.availableRelease = release
                        self.status = .updateAvailable(release)
                        if manual || lastPrompted != latest {
                            self.defaults.set(latest, forKey: Self.lastPromptedVersionKey)
                            onNewReleaseFound?(release)
                        }
                    }
                } else {
                    DispatchQueue.main.async {
                        self.availableRelease = nil
                        if manual {
                            self.status = .upToDate(version: self.currentVersion)
                        }
                    }
                }
            } catch {
                if manual {
                    DispatchQueue.main.async {
                        self.status = .failed("Invalid release data")
                    }
                }
            }
        }.resume()
    }

    public func openReleaseDownload() {
        let target = availableRelease?.releaseURL ?? Self.releasesPageURL
        NSWorkspace.shared.open(target)
    }
}
