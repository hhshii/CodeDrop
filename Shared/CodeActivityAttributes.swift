import ActivityKit
import Foundation

enum CodeIslandLayout: String, Codable {
    case inline
    case large

    static let preferenceKey = "islandLayout"

    static var selected: Self {
        UserDefaults.standard.string(forKey: preferenceKey).flatMap(Self.init(rawValue:)) ?? .large
    }

    func displayedCode(_ value: String) -> String {
        guard self == .large, value.count >= 6 else { return value }
        let split = value.index(value.startIndex, offsetBy: value.count / 2)
        return value[..<split] + " " + value[split...]
    }
}

struct CodeActivityAttributes: ActivityAttributes {
    struct ContentState: Codable, Hashable {
        let expiresAt: Date
        var backgroundCopyEnabled: Bool? = nil
        var service: String? = nil
        var displayCode: String? = nil
        var layout: CodeIslandLayout? = nil
        var copied: Bool? = nil
    }

    let codeID: String
}
