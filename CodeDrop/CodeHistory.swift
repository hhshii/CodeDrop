import Foundation

struct ActivityDuration: RawRepresentable, Hashable {
    static let preferenceKey = "activityDurationSeconds"
    static let range = 30...3600
    static let presets = [30, 45, 60, 90, 120, 180, 300, 600, 900].compactMap(Self.init(rawValue:))
    static let defaultValue = Self(rawValue: 180)!

    let rawValue: Int

    init?(rawValue: Int) {
        guard Self.range.contains(rawValue) else { return nil }
        self.rawValue = rawValue
    }

    static func selected(in defaults: UserDefaults) -> Self {
        if defaults.object(forKey: preferenceKey) != nil {
            return Self(rawValue: defaults.integer(forKey: preferenceKey)) ?? defaultValue
        }
        let minutes = defaults.integer(forKey: "activityDurationMinutes")
        guard [1, 2, 3, 5].contains(minutes) else { return defaultValue }
        return Self(rawValue: minutes * 60) ?? defaultValue
    }

    var timeInterval: TimeInterval { TimeInterval(rawValue) }

    var label: String {
        let (minutes, seconds) = rawValue.quotientAndRemainder(dividingBy: 60)
        if minutes == 0 { return String(localized: "\(seconds) 秒") }
        if seconds == 0 { return String(localized: "\(minutes) 分钟") }
        return String(localized: "\(minutes) 分 \(seconds) 秒")
    }
}

struct CapturedCode: Codable, Identifiable, Equatable, Hashable {
    enum Source: String, Codable, Hashable {
        case shortcut, manual, legacy
    }

    let id: String
    let value: String
    let receivedAt: Date
    let expiresAt: Date
    let source: Source
    var service: String? = nil
    var domain: String? = nil
    var expiresIn: Int? = nil
    var dismissed: Bool? = nil

    var groupedDisplayValue: String {
        guard value.count >= 6 else { return value }
        let split = value.index(value.startIndex, offsetBy: value.count / 2)
        return "\(value[..<split]) \(value[split...])"
    }

    var isActive: Bool {
        expiresAt > .now
    }

    var displayOrigin: String {
        if let service, !service.isEmpty { return service }
        switch source {
        case .shortcut: return String(localized: "短信验证码")
        case .manual: return String(localized: "手动识别")
        case .legacy: return String(localized: "验证码")
        }
    }
}

enum MessageService: Sendable {
    static func name(in text: String, code: String? = nil) -> String? {
        if let code {
            return OTPParser.metadata(in: text, forCode: code)?.service
        }
        guard case .found(let match) = OTPParser.recognize(in: text, acceptsBareCode: false) else {
            return nil
        }
        return match.service
    }
}

struct CodeHistory {
    private let directory: URL
    private let legacyFile: URL

    init(
        directory: URL = .applicationSupportDirectory.appending(path: "CodeHistory", directoryHint: .isDirectory),
        legacyFile: URL = .cachesDirectory.appending(path: "current-code.json")
    ) {
        self.directory = directory
        self.legacyFile = legacyFile
    }

    func load() throws -> [CapturedCode] {
        do {
            return try JSONDecoder().decode([CapturedCode].self, from: Data(contentsOf: file))
        } catch let error as CocoaError where error.code == .fileReadNoSuchFile {
            return try migrateLegacyCode()
        }
    }

    func save(_ history: [CapturedCode]) throws {
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        var localDirectory = directory
        var resourceValues = URLResourceValues()
        resourceValues.isExcludedFromBackup = true
        try localDirectory.setResourceValues(resourceValues)
        try JSONEncoder().encode(history).write(
            to: file,
            options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication]
        )
    }

    private var file: URL { directory.appending(path: "codes.json") }

    private func migrateLegacyCode() throws -> [CapturedCode] {
        struct LegacyCode: Decodable {
            let id: String
            let value: String
            let expiresAt: Date
        }

        let data: Data
        do {
            data = try Data(contentsOf: legacyFile)
        } catch let error as CocoaError where error.code == .fileReadNoSuchFile {
            return []
        }
        let legacy = try JSONDecoder().decode(LegacyCode.self, from: data)
        let history = [CapturedCode(
            id: legacy.id,
            value: legacy.value,
            receivedAt: legacy.expiresAt.addingTimeInterval(-180),
            expiresAt: legacy.expiresAt,
            source: .legacy
        )]
        try save(history)
        try? FileManager.default.removeItem(at: legacyFile)
        return history
    }
}
