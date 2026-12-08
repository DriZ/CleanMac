//
//  L10n.swift
//  Clean Mac
//
//  Created by driz on 06.12.2026.
//

//
//  LocalizationAndSettingsManager.swift
//  Clean Mac
//
//  Created by driz on 05.12.2026.
//

import Foundation

enum L10n {
    private static let languageDefaultsKey = "app_selected_language"

    nonisolated private static func currentLanguageCode() -> String {
        let raw = UserDefaults.standard.string(forKey: languageDefaultsKey) ?? "system"
        switch raw {
        case "en", "ru", "uk":
            return raw
        default:
            let preferred = Locale.preferredLanguages.first?.lowercased() ?? "en"
            if preferred.hasPrefix("ru") { return "ru" }
            if preferred.hasPrefix("uk") { return "uk" }
            return "en"
        }
    }

    nonisolated private static func activeBundle() -> Bundle {
        let code = currentLanguageCode()
        if let path = Bundle.main.path(forResource: code, ofType: "lproj"),
           let bundle = Bundle(path: path) {
            return bundle
        }
        return .main
    }

    nonisolated static func tr(_ key: String, _ args: CVarArg...) -> String {
        let bundle = activeBundle()
        let format = NSLocalizedString(key, bundle: bundle, comment: "")
        guard !args.isEmpty else { return format }
        return String(format: format, locale: .current, arguments: args)
    }

    enum Common {
        nonisolated static var zeroBytes: String { L10n.tr("common.zero_bytes") }
        nonisolated static var cancel: String { L10n.tr("common.cancel") }
        nonisolated static var showInFinder: String { L10n.tr("common.show_in_finder") }
    }

    enum Cleanup {
        nonisolated static var title: String { L10n.tr("cleanup.title") }
        nonisolated static var selectSafe: String { L10n.tr("cleanup.action.select_safe") }
        nonisolated static var deselectAll: String { L10n.tr("cleanup.action.deselect_all") }
        nonisolated static var scan: String { L10n.tr("cleanup.action.scan") }
        nonisolated static var moveToTrash: String { L10n.tr("cleanup.action.move_to_trash") }
        nonisolated static var emptyTitle: String { L10n.tr("cleanup.empty.title") }
        nonisolated static var emptyDescription: String { L10n.tr("cleanup.empty.description") }
        nonisolated static var reviewTitle: String { L10n.tr("cleanup.review_dialog.title") }
        nonisolated static var reviewMessage: String { L10n.tr("cleanup.review_dialog.message") }

        nonisolated static func found(_ sizeText: String) -> String {
            L10n.tr("cleanup.found_format", sizeText)
        }

        nonisolated static func selected(_ sizeText: String) -> String {
            L10n.tr("cleanup.selected_format", sizeText)
        }

        nonisolated static func moved(_ count: Int, freedText: String) -> String {
            L10n.tr("cleanup.status.moved_format", count, freedText)
        }

        nonisolated static func movedWithErrors(_ count: Int, freedText: String, errorsCount: Int) -> String {
            L10n.tr("cleanup.status.moved_with_errors_format", count, freedText, errorsCount)
        }
    }
    
    enum Uninstaller {
            nonisolated static var title: String { L10n.tr("uninstaller.title") }
            nonisolated static var searchPlaceholder: String { L10n.tr("uninstaller.search_placeholder") }
            nonisolated static var leftoversTitle: String { L10n.tr("uninstaller.leftovers_title") }
            nonisolated static var totalToTrash: String { L10n.tr("uninstaller.total_to_trash_format") }

            nonisolated static func leftoversSize(_ sizeText: String) -> String {
                L10n.tr("uninstaller.leftovers_size_format", sizeText)
            }
        }

    enum Startup {
        nonisolated static var title: String { L10n.tr("startup.title") }
        nonisolated static var subtitle: String { L10n.tr("startup.subtitle") }
        nonisolated static var emptyTitle: String { L10n.tr("startup.empty.title") }
        nonisolated static var emptyDescription: String { L10n.tr("startup.empty.description") }
        nonisolated static var scanning: String { L10n.tr("startup.scanning") }
        nonisolated static var scanningDescription: String { L10n.tr("startup.scanning_description") }
        nonisolated static var total: String { L10n.tr("startup.total") }
        nonisolated static var refresh: String { L10n.tr("startup.refresh") }
        nonisolated static var listUpdated: String { L10n.tr("startup.list_updated") }
        nonisolated static var statusChanged: String { L10n.tr("startup.status_changed_format") }
        nonisolated static var removedFromLogin: String { L10n.tr("startup.removed_from_login_format") }
        nonisolated static var removed: String { L10n.tr("startup.removed_format") }
        nonisolated static var failedToRead: String { L10n.tr("startup.failed_to_read") }
        nonisolated static var noWritePermission: String { L10n.tr("startup.no_write_permission_format") }
        nonisolated static var failedToDelete: String { L10n.tr("startup.failed_to_delete_format") }
        nonisolated static var failedToOpenLoginItems: String { L10n.tr("startup.failed_to_open_login_items") }

        nonisolated static func statusChanged(_ name: String) -> String {
            L10n.tr("startup.status_changed_format", name)
        }

        nonisolated static func removedFromLogin(_ name: String) -> String {
            L10n.tr("startup.removed_from_login_format", name)
        }

        nonisolated static func removed(_ name: String) -> String {
            L10n.tr("startup.removed_format", name)
        }

        nonisolated static func noWritePermission(_ path: String) -> String {
            L10n.tr("startup.no_write_permission_format", path)
        }

        nonisolated static func failedToDelete(_ name: String) -> String {
            L10n.tr("startup.failed_to_delete_format", name)
        }
    }
}
