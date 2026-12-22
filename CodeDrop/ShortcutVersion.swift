import Foundation

enum ShortcutTemplateFlavor: String, Codable, Sendable, Equatable, CaseIterable {
    case notification
    case message
    case legacy

    init(rawParameter: String?) {
        switch rawParameter?.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() {
        case "notification":
            self = .notification
        case "message":
            self = .message
        default:
            self = .legacy
        }
    }

    var displayName: String {
        switch self {
        case .notification: "全能通知模板"
        case .message: "短信关键词模板"
        case .legacy: "旧版模板"
        }
    }
}

enum ShortcutVersionCatalog {
    /// Current bundled template version for each active shortcut flavor.
    /// When updating templates in `Shortcuts/build_shortcuts.py`, bump the matching
    /// constant here (and `NOTIFICATION_TEMPLATE_VERSION` / `MESSAGE_TEMPLATE_VERSION`
    /// in `build_shortcuts.py`) and update `updateHighlights(for:from:)`.
    static let currentNotificationVersion = 2
    static let currentMessageVersion = 2

    /// Effective version assigned to pre-versioning / unversioned shortcuts.
    static let legacyVersion = 1

    static func latestVersion(for flavor: ShortcutTemplateFlavor) -> Int {
        switch flavor {
        case .notification, .legacy:
            currentNotificationVersion
        case .message:
            currentMessageVersion
        }
    }

    static func updateHighlights(for flavor: ShortcutTemplateFlavor, from installedVersion: Int) -> String {
        switch flavor {
        case .message:
            if installedVersion < 2 {
                return "支持收码后自动复制（45 秒自动清除），并加入模板版本检测以便后续及时提醒升级。"
            }
            return "包含最新的短信识别与自动复制流程优化。"
        case .notification, .legacy:
            if installedVersion < 2 {
                return "合并为 1 条全能自动化（收码、45 秒自动复制、灵动岛免跳转复制与到期收起），并支持后续版本检测。"
            }
            return "包含最新的自动收码与灵动岛免跳转复制流程优化。"
        }
    }
}

enum ShortcutVersionStatus: Equatable, Sendable {
    /// No shortcut invocation has ever been recorded on this device.
    case notConfigured
    /// Observed shortcut matches or exceeds the latest bundled template version.
    case upToDate(flavor: ShortcutTemplateFlavor, version: Int)
    /// Observed shortcut is older than the bundled template version.
    /// Legacy shortcuts continue to run for backward compatibility.
    case updateAvailable(flavor: ShortcutTemplateFlavor, installedVersion: Int, latestVersion: Int)
    /// User already upgraded to the latest template, but an older automation also triggered afterward.
    case legacyDuplicateActive(flavor: ShortcutTemplateFlavor, latestVersion: Int, legacyVersion: Int)

    var needsUpdate: Bool {
        if case .updateAvailable = self { return true }
        return false
    }

    var hasAttention: Bool {
        switch self {
        case .updateAvailable, .legacyDuplicateActive: true
        case .notConfigured, .upToDate: false
        }
    }

    var targetVersion: Int {
        switch self {
        case .notConfigured:
            ShortcutVersionCatalog.currentNotificationVersion
        case .upToDate(_, let version):
            version
        case .updateAvailable(_, _, let latest),
             .legacyDuplicateActive(_, let latest, _):
            latest
        }
    }

    var flavor: ShortcutTemplateFlavor {
        switch self {
        case .notConfigured: .notification
        case .upToDate(let flavor, _),
             .updateAvailable(let flavor, _, _),
             .legacyDuplicateActive(let flavor, _, _):
            flavor
        }
    }
}

struct ShortcutVersionTracker {
    enum Keys {
        static let observedVersion = "shortcutObservedVersion"
        static let observedFlavor = "shortcutObservedFlavor"
        static let observedAt = "shortcutObservedAt"
        static let upgradedAt = "shortcutUpgradedAt"
        static let legacyDuplicateVersion = "shortcutLegacyDuplicateVersion"
        static let snoozedUpdateVersion = "shortcutSnoozedUpdateVersion"
    }

    private let defaults: UserDefaults

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
    }

    var observedVersion: Int {
        defaults.integer(forKey: Keys.observedVersion)
    }

    var observedFlavor: ShortcutTemplateFlavor {
        guard let raw = defaults.string(forKey: Keys.observedFlavor),
              let flavor = ShortcutTemplateFlavor(rawValue: raw) else {
            return .legacy
        }
        return flavor
    }

    var observedAt: Date? {
        let interval = defaults.double(forKey: Keys.observedAt)
        return interval > 0 ? Date(timeIntervalSinceReferenceDate: interval) : nil
    }

    var legacyDuplicateVersion: Int {
        defaults.integer(forKey: Keys.legacyDuplicateVersion)
    }

    var snoozedUpdateVersion: Int {
        defaults.integer(forKey: Keys.snoozedUpdateVersion)
    }

    func status(
        hasLegacyEvidence: Bool,
        latestVersionProvider: (ShortcutTemplateFlavor) -> Int = ShortcutVersionCatalog.latestVersion(for:)
    ) -> ShortcutVersionStatus {
        let recorded = observedVersion
        if recorded > 0 {
            let flavor = observedFlavor
            let latest = latestVersionProvider(flavor)
            if recorded >= latest {
                let duplicate = legacyDuplicateVersion
                if duplicate > 0, duplicate < latest {
                    return .legacyDuplicateActive(flavor: flavor, latestVersion: latest, legacyVersion: duplicate)
                }
                return .upToDate(flavor: flavor, version: recorded)
            }
            return .updateAvailable(flavor: flavor, installedVersion: recorded, latestVersion: latest)
        }

        if hasLegacyEvidence {
            return .updateAvailable(
                flavor: .legacy,
                installedVersion: ShortcutVersionCatalog.legacyVersion,
                latestVersion: latestVersionProvider(.legacy)
            )
        }

        return .notConfigured
    }

    @discardableResult
    func recordInvocation(
        reportedVersion: Int?,
        flavor: ShortcutTemplateFlavor,
        now: Date = .now,
        latestVersionProvider: (ShortcutTemplateFlavor) -> Int = ShortcutVersionCatalog.latestVersion(for:)
    ) -> ShortcutVersionStatus {
        let effectiveVersion = max(
            ShortcutVersionCatalog.legacyVersion,
            reportedVersion ?? ShortcutVersionCatalog.legacyVersion
        )
        let currentRecorded = observedVersion
        let currentFlavor = observedFlavor
        let primaryFlavor: ShortcutTemplateFlavor = {
            if flavor != .legacy { return flavor }
            if currentRecorded > 0, currentFlavor != .legacy { return currentFlavor }
            return .legacy
        }()
        let latest = latestVersionProvider(primaryFlavor)

        if effectiveVersion >= latest {
            let resolvedFlavor: ShortcutTemplateFlavor = flavor == .legacy
                ? (currentFlavor == .legacy ? .notification : currentFlavor)
                : flavor
            let wasOutdated = currentRecorded < latest
            defaults.set(effectiveVersion, forKey: Keys.observedVersion)
            defaults.set(resolvedFlavor.rawValue, forKey: Keys.observedFlavor)
            defaults.set(now.timeIntervalSinceReferenceDate, forKey: Keys.observedAt)
            if wasOutdated {
                defaults.set(now.timeIntervalSinceReferenceDate, forKey: Keys.upgradedAt)
                defaults.removeObject(forKey: Keys.legacyDuplicateVersion)
            }
        } else if currentRecorded >= latest {
            // Already confirmed on the latest template, yet an older automation also ran.
            // Keep `observedVersion` at the upgraded version and flag the lingering duplicate.
            defaults.set(effectiveVersion, forKey: Keys.legacyDuplicateVersion)
        } else {
            let nextVersion = currentRecorded > 0 ? max(currentRecorded, effectiveVersion) : effectiveVersion
            defaults.set(nextVersion, forKey: Keys.observedVersion)
            defaults.set(primaryFlavor.rawValue, forKey: Keys.observedFlavor)
            defaults.set(now.timeIntervalSinceReferenceDate, forKey: Keys.observedAt)
        }

        return status(hasLegacyEvidence: true, latestVersionProvider: latestVersionProvider)
    }

    func snoozeUpdateBanner(for targetVersion: Int) {
        defaults.set(targetVersion, forKey: Keys.snoozedUpdateVersion)
    }

    func clearSnooze() {
        defaults.removeObject(forKey: Keys.snoozedUpdateVersion)
    }

    func dismissLegacyDuplicateNotice() {
        defaults.removeObject(forKey: Keys.legacyDuplicateVersion)
    }

    func isUpdateSnoozed(for status: ShortcutVersionStatus) -> Bool {
        guard case .updateAvailable(_, _, let latest) = status else { return false }
        return snoozedUpdateVersion >= latest
    }

    func reset() {
        defaults.removeObject(forKey: Keys.observedVersion)
        defaults.removeObject(forKey: Keys.observedFlavor)
        defaults.removeObject(forKey: Keys.observedAt)
        defaults.removeObject(forKey: Keys.upgradedAt)
        defaults.removeObject(forKey: Keys.legacyDuplicateVersion)
        defaults.removeObject(forKey: Keys.snoozedUpdateVersion)
    }
}
