import Foundation
import Observation

enum AppLanguage: String, CaseIterable {
    case system, chinese = "zh-Hans", english = "en", japanese = "ja"

    @MainActor var title: String {
        switch self {
        case .system: L("language.system")
        case .chinese: "简体中文"
        case .english: "English"
        case .japanese: "日本語"
        }
    }

    static func match(_ preferred: [String]) -> Self {
        for identifier in preferred {
            let code = identifier.prefix { $0 != "-" && $0 != "_" }.lowercased()
            if let language = allCases.first(where: {
                $0 != .system && $0.rawValue.prefix { $0 != "-" } == code
            }) { return language }
        }
        return .english
    }
}

@MainActor @Observable final class Language {
    static let shared = Language()
    static let key = "InterfaceLanguage"
    private(set) var selection: AppLanguage = .system
    private(set) var current: AppLanguage = .english
    @ObservationIgnored private var defaults: UserDefaults
    private static let bundles: [AppLanguage: Bundle] = {
        var result: [AppLanguage: Bundle] = [:]
        for language in AppLanguage.allCases where language != .system {
            if let url = Bundle.main.url(forResource: language.rawValue, withExtension: "lproj") {
                result[language] = Bundle(url: url)
            }
        }
        return result
    }()

    private init() {
        defaults = .standard
        load(defaults)
    }

    func load(_ preferences: UserDefaults) {
        defaults = preferences
        selection = AppLanguage(rawValue: preferences.string(forKey: Self.key) ?? "") ?? .system
        current = selection == .system ? .match(Locale.preferredLanguages) : selection
    }

    @discardableResult func select(_ choice: AppLanguage) -> Bool {
        guard choice != selection else { return false }
        defaults.set(choice.rawValue, forKey: Self.key)
        selection = choice
        resolve()
        return true
    }

    @discardableResult func resolve(_ preferred: @autoclosure () -> [String] = Locale.preferredLanguages) -> Bool {
        let next = selection == .system ? AppLanguage.match(preferred()) : selection
        guard next != current else { return false }
        current = next
        return true
    }

    var locale: Locale { Locale(identifier: current.rawValue) }
    func string(_ key: String) -> String {
        if let value = Self.bundles[current]?.localizedString(forKey: key, value: nil, table: nil),
           value != key { return value }
        return Self.bundles[.english]?.localizedString(forKey: key, value: nil, table: nil) ?? key
    }

    func time(_ date: Date?) -> String {
        date?.formatted(Date.FormatStyle(date: .omitted, time: .standard, locale: locale)) ?? "--"
    }

    func minutes(_ count: Int) -> String {
        L(count == 1 ? "minutes.one" : "minutes.other", count)
    }

    func lowBattery(_ reading: Reading, percent: Int) -> (title: String, body: String) {
        (L("low.title", reading.name), L("low.body", reading.role.label, percent))
    }
}

@MainActor func L(_ key: String, _ arguments: CVarArg...) -> String {
    let language = Language.shared
    let format = language.string(key)
    return arguments.isEmpty ? format : String(format: format, locale: language.locale, arguments: arguments)
}

// 后台仅传递诊断类型和原始计数，切换语言时可复用上一次查询。
enum HardwareDiagnostic: Sendable {
    case permission
    case openFailed(String)
    case bolt(Int, Int, Int, Int, Int, Int, Int, Int)

    @MainActor var label: String {
        switch self {
        case .permission: L("diag.permission")
        case .openFailed(let code): L("diag.open", code)
        case let .bolt(named, precise, root, fallback, accepted, total, timeout, failed):
            L("diag.bolt", named, precise, root, fallback, accepted, total, timeout, failed)
        }
    }
}

extension Reading {
    @MainActor var connection: String {
        if transport.isEmpty { return L("unknown") }
        return transport.localizedCaseInsensitiveContains("bluetooth") ? L("bluetooth") : transport
    }
}
