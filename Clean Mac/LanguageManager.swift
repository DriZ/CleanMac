//
//  LanguageManager.swift
//  Clean Mac
//

import Foundation
import SwiftUI
import Combine

enum AppLanguage: String, CaseIterable, Identifiable {
    case system = "system"
    case en = "en"
    case ru = "ru"
    case uk = "uk"

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .system:
            return LanguageManager.shared.localized("language_system")
        case .en:
            return Locale(identifier: "en").localizedString(forLanguageCode: "en")?.capitalized ?? "English"
        case .ru:
            return Locale(identifier: "ru").localizedString(forLanguageCode: "ru")?.capitalized ?? "Русский"
        case .uk:
            return Locale(identifier: "uk").localizedString(forLanguageCode: "uk")?.capitalized ?? "Українська"
        }
    }
}

final class LanguageManager: ObservableObject {
    static let shared = LanguageManager()
    nonisolated static let storageKey = "app_selected_language"

    @AppStorage(storageKey) var selectedLanguage: String = AppLanguage.system.rawValue {
        didSet {
            objectWillChange.send()
            NotificationCenter.default.post(name: .appLanguageDidChange, object: nil)
        }
    }

    var activeLocale: Locale {
        if selectedLanguage == AppLanguage.system.rawValue {
            return .autoupdatingCurrent
        }
        return Locale(identifier: selectedLanguage)
    }

    var activeBundle: Bundle {
        Self.bundle(for: selectedLanguage)
    }

    nonisolated private static func currentLanguageCode() -> String {
        let raw = UserDefaults.standard.string(forKey: storageKey) ?? AppLanguage.system.rawValue
        switch raw {
        case "en", "ru", "uk":
            return raw
        default:
            return AppLanguage.system.rawValue
        }
    }

    nonisolated private static func bundle(for code: String) -> Bundle {
        guard code != AppLanguage.system.rawValue,
              let path = Bundle.main.path(forResource: code, ofType: "lproj"),
              let bundle = Bundle(path: path) else {
            return .main
        }
        return bundle
    }

    nonisolated static func tr(_ key: String, _ args: CVarArg...) -> String {
        let code = currentLanguageCode()
        let bundle = bundle(for: code)
        let format = NSLocalizedString(key, tableName: "Localizable", bundle: bundle, value: key, comment: "")
        guard !args.isEmpty else { return format }
        let locale: Locale = (code == AppLanguage.system.rawValue) ? .autoupdatingCurrent : Locale(identifier: code)
        return String(format: format, locale: locale, arguments: args)
    }

    func localized(_ key: String, _ args: CVarArg...) -> String {
        let format = NSLocalizedString(key, tableName: "Localizable", bundle: activeBundle, value: key, comment: "")
        guard !args.isEmpty else { return format }
        return String(format: format, locale: activeLocale, arguments: args)
    }

    /// Переводит название категории остатков по ключу вида `uninstaller.category.system_cache`
    /// без огромного `switch` (включая `receipts` -> `uninstaller.category.receipts`).
    nonisolated static func localizedCategory(_ rawCategory: String) -> String {
        let slug = rawCategory
            .lowercased()
            .replacingOccurrences(of: "(", with: "")
            .replacingOccurrences(of: ")", with: "")
            .components(separatedBy: CharacterSet.alphanumerics.inverted)
            .filter { !$0.isEmpty }
            .joined(separator: "_")

        let key = "uninstaller.category.\(slug)"
        let translated = tr(key)
        return translated == key ? rawCategory : translated
    }
}

extension Notification.Name {
    static let appLanguageDidChange = Notification.Name("appLanguageDidChange")
}
