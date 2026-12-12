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
    nonisolated private static let languageDefaultsKey = "app_selected_language"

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
        nonisolated static var appName: String { L10n.tr("app_name")}
        nonisolated static var zeroBytes: String { L10n.tr("common.zero_bytes") }
        nonisolated static var cancel: String { L10n.tr("common.cancel") }
        nonisolated static var showInFinder: String { L10n.tr("common.show_in_finder") }
        nonisolated static var fullDiskAccessActive: String { L10n.tr("full_disk_access_active") }
        nonisolated static var openFullDiskAccess: String { L10n.tr("open_full_disk_access") }
        nonisolated static var copyPath: String { L10n.tr("common.copy_path") }
    }
    
    enum Sidebar {
        nonisolated static var dashboard: String { L10n.tr("sidebar.dashboard") }
        nonisolated static var toolsHeader: String { L10n.tr("sidebar.tools_header") }
        nonisolated static var cleaner: String { L10n.tr("sidebar.cleaner") }
        nonisolated static var uninstaller: String { L10n.tr("sidebar.uninstaller") }
        nonisolated static var startup: String { L10n.tr("sidebar.startup") }
        nonisolated static var settings: String { L10n.tr("sidebar.settings") }
    }

    enum Dashboard {
        nonisolated static var title: String { L10n.tr("dashboard.title") }
        nonisolated static var subtitle: String { L10n.tr("dashboard.subtitle") }
        nonisolated static var rescanAll: String { L10n.tr("dashboard.rescan_all") }
        nonisolated static var fdaWarningTitle: String { L10n.tr("dashboard.fda_warning.title") }
        nonisolated static var fdaWarningSubtitle: String { L10n.tr("dashboard.fda_warning.subtitle") }
        nonisolated static var installedAppsSubtitle: String { L10n.tr("dashboard.installed_apps_subtitle") }
        nonisolated static var startupActiveSubtitle: String { L10n.tr("dashboard.startup_active_subtitle") }

        nonisolated static func itemsCount(_ count: Int) -> String {
            L10n.tr("dashboard.items_count_format", count)
        }
    }

    enum Cleanup {
        nonisolated static var expandAllGroups: String { L10n.tr("cleanup.expand_all_groups") }
        nonisolated static var collapseAllGroups: String { L10n.tr("cleanup.collapse_all_groups") }
        nonisolated static var cautionBadge: String { L10n.tr("cleanup.caution_badge") }
        nonisolated static var title: String { L10n.tr("cleanup.title") }
        nonisolated static var selectSafe: String { L10n.tr("cleanup.action.select_safe") }
        nonisolated static var deselectAll: String { L10n.tr("cleanup.action.deselect_all") }
        nonisolated static var scan: String { L10n.tr("cleanup.action.scan") }
        nonisolated static var moveToTrash: String { L10n.tr("cleanup.action.move_to_trash") }

        nonisolated static var scanning: String { L10n.tr("cleanup.scanning") }
        nonisolated static var nothingFound: String { L10n.tr("cleanup.nothing_found") }
        nonisolated static var scanHint: String { L10n.tr("cleanup.scan_hint") }
        nonisolated static var confirmMoveTitle: String { L10n.tr("cleanup.confirm_move.title") }
        nonisolated static var confirmMoveAction: String { L10n.tr("cleanup.confirm_move.action") }
        nonisolated static var confirmMoveMessage: String { L10n.tr("cleanup.confirm_move.message") }

        nonisolated static func found(_ value: String) -> String {
            L10n.tr("cleanup.found_format", value)
        }

        nonisolated static func selected(_ value: String) -> String {
            L10n.tr("cleanup.selected_format", value)
        }
    }
    
    enum Uninstaller {
        nonisolated static var fdaBannerTitle: String { L10n.tr("uninstaller.fda_banner_title") }
        nonisolated static var fdaBannerSubtitle: String { L10n.tr("uninstaller.fda_banner_subtitle") }
        nonisolated static var openSettingsButton: String { L10n.tr("uninstaller.open_settings_button") }
        nonisolated static var accessRestricted: String { L10n.tr("uninstaller.access_restricted") }
        nonisolated static var accessRestrictedHelp: String { L10n.tr("uninstaller.access_restricted_help") }
        nonisolated static var appleScriptCreateFailed: String { L10n.tr("uninstaller.applescript_create_failed") }
        nonisolated static var adminAuthFailedOrDenied: String { L10n.tr("uninstaller.admin_auth_failed_or_denied") }

        nonisolated static func partialUninstallFailed(_ names: String, _ reason: String) -> String {
            L10n.tr("uninstaller.partial_uninstall_failed_format", names, reason)
        }
        
        nonisolated static func localizedCategory(_ rawCategory: String) -> String {
            switch rawCategory {
            case "Caches":
                return L10n.tr("uninstaller.category.caches")
            case "Preferences":
                return L10n.tr("uninstaller.category.preferences")
            case "Preferences (ByHost)":
                return L10n.tr("uninstaller.category.preferences_by_host")
            case "Applications":
                return L10n.tr("uninstaller.category.applications")
            case "Application Support":
                return L10n.tr("uninstaller.category.application_support")
            case "Saved State":
                return L10n.tr("uninstaller.category.saved_state")
            case "Containers":
                return L10n.tr("uninstaller.category.containers")
            case "Group Containers":
                return L10n.tr("uninstaller.category.group_containers")
            case "WebKit":
                return L10n.tr("uninstaller.category.webkit")
            case "HTTPStorages":
                return L10n.tr("uninstaller.category.http_storages")
            case "Logs":
                return L10n.tr("uninstaller.category.logs")
            case "Launch Agents":
                return L10n.tr("uninstaller.category.launch_agents")
            case "System Launch Agents":
                return L10n.tr("uninstaller.category.system_launch_agents")
            case "System Launch Daemons":
                return L10n.tr("uninstaller.category.system_launch_daemons")
            case "System Cache":
                return L10n.tr("uninstaller.category.system_cache")
            case "Home Dotfolder":
                return L10n.tr("uninstaller.category.home_dotfolder")
            case "Config":
                return L10n.tr("uninstaller.category.config")
            case "Cache":
                return L10n.tr("uninstaller.category.cache")
            case "CLI Binary":
                return L10n.tr("uninstaller.category.cli_binary")
            case "Homebrew Binary":
                return L10n.tr("uninstaller.category.homebrew_binary")
            case "Dock Icon":
                return L10n.tr("uninstaller.category.dock_icon")
            default:
                return rawCategory
            }
        }
        
        nonisolated static var sortDateNewest: String { L10n.tr("uninstaller.sort.date_newest") }
        nonisolated static var sortDateOldest: String { L10n.tr("uninstaller.sort.date_oldest") }
        nonisolated static var sortName: String { L10n.tr("uninstaller.sort.name") }
        nonisolated static var sortSize: String { L10n.tr("uninstaller.sort.size") }
        nonisolated static var selfDestruct: String { L10n.tr("uninstaller.self_destruct") }
        nonisolated static var selfDestructTitle: String { L10n.tr("uninstaller.self_destruct_title") }
        nonisolated static var selfDestructConfirm: String { L10n.tr("uninstaller.self_destruct_confirm") }
        nonisolated static var cancel: String { L10n.tr("common.cancel") }

        nonisolated static func selfDestructMessage(_ appName: String) -> String {
            L10n.tr("uninstaller.self_destruct_message_format", appName)
        }
        
        nonisolated static var selectAll: String { L10n.tr("uninstaller.select_all") }
        nonisolated static var deselectAll: String { L10n.tr("uninstaller.deselect_all") }
        nonisolated static var groupByFolder: String { L10n.tr("uninstaller.group_by_folder") }
        nonisolated static var groupAsList: String { L10n.tr("uninstaller.group_as_list") }
        nonisolated static var title: String { L10n.tr("uninstaller.title") }
        nonisolated static var searchPlaceholder: String { L10n.tr("uninstaller.search_placeholder") }
        nonisolated static var leftoversTitle: String { L10n.tr("uninstaller.leftovers_title") }
        nonisolated static var totalToTrash: String { L10n.tr("uninstaller.total_to_trash_format") }

        nonisolated static var loadingApps: String { L10n.tr("uninstaller.loading_apps") }
        nonisolated static var hide: String { L10n.tr("uninstaller.hide") }
        nonisolated static var noBundleId: String { L10n.tr("uninstaller.no_bundle_id") }
        nonisolated static var noLeftoversFound: String { L10n.tr("uninstaller.no_leftovers_found") }
        nonisolated static var uninstalling: String { L10n.tr("uninstaller.uninstalling") }
        nonisolated static var moveToTrash: String { L10n.tr("uninstaller.move_to_trash") }
        nonisolated static var selectAppPrompt: String { L10n.tr("uninstaller.select_app_prompt") }
        nonisolated static var dockTile: String { L10n.tr("uninstaller.dock_tile") }

        nonisolated static func leftoversSize(_ size: String) -> String {
            L10n.tr("uninstaller.leftovers_size_format", size)
        }

        nonisolated static func appVersionAndSize(_ version: String, _ size: String) -> String {
            L10n.tr("uninstaller.app_version_and_size_format", version, size)
        }

        nonisolated static func movedToTrash(_ appName: String, _ freedSize: String) -> String {
            L10n.tr("uninstaller.moved_to_trash_format", appName, freedSize)
        }

        nonisolated static func uninstallError(_ message: String) -> String {
            L10n.tr("uninstaller.uninstall_error_format", message)
        }
    }

    enum Startup {
        nonisolated static var loginGroupTitle: String { L10n.tr("startup.login_group.title") }
        nonisolated static var loginGroupSubtitle: String { L10n.tr("startup.login_group.subtitle") }
        nonisolated static var launchGroupTitle: String { L10n.tr("startup.launch_group.title") }
        nonisolated static var launchGroupSubtitle: String { L10n.tr("startup.launch_group.subtitle") }
        nonisolated static var addLoginItem: String { L10n.tr("startup.action.add_login_item") }
        nonisolated static var onlyRemove: String { L10n.tr("startup.only_remove") }
        nonisolated static var pathUnavailable: String { L10n.tr("startup.path_unavailable") }
        nonisolated static var missingApp: String { L10n.tr("startup.missing_app") }
        nonisolated static var title: String { L10n.tr("startup.title") }
        nonisolated static var subtitle: String { L10n.tr("startup.subtitle") }
        nonisolated static var emptyTitle: String { L10n.tr("startup.empty.title") }
        nonisolated static var emptyDescription: String { L10n.tr("startup.empty.description") }
        nonisolated static var scanning: String { L10n.tr("startup.scanning") }
        nonisolated static var scanningDetails: String { L10n.tr("startup.scanning_details") }
        nonisolated static var refresh: String { L10n.tr("startup.action.refresh") }
        nonisolated static var remove: String { L10n.tr("startup.action.remove") }
        nonisolated static var listRefreshed: String { L10n.tr("startup.status.refreshed") }
        nonisolated static var typeLaunchAgent: String { L10n.tr("startup.type.launch_agent") }
        nonisolated static var typeLaunchDaemon: String { L10n.tr("startup.type.launch_daemon") }
        nonisolated static var typeLoginItem: String { L10n.tr("startup.type.login_item") }
        
        nonisolated static func statusAddedLoginItem(_ name: String) -> String {
            L10n.tr("startup.status.added_login_item_format", name)
        }
        
        nonisolated static var embeddedHelperDeleteDisabled: String {
            L10n.tr("startup.embedded_helper_delete_disabled")
        }
        nonisolated static var checkLeftoversHint: String {
            L10n.tr("startup.check_leftovers_hint")
        }
        nonisolated static func confirmDeleteTitle(_ name: String) -> String {
            String(format: L10n.tr("startup.confirm_delete_title"), name)
        }
        nonisolated static func confirmDeleteMessage(_ path: String) -> String {
            String(format: L10n.tr("startup.confirm_delete_message"), path)
        }

        nonisolated static func totalCount(_ count: Int) -> String {
            L10n.tr("startup.total_format", count)
        }

        nonisolated static func statusToggled(_ name: String) -> String {
            L10n.tr("startup.status.toggled_format", name)
        }

        nonisolated static func statusRemovedLoginItem(_ name: String) -> String {
            L10n.tr("startup.status.removed_login_item_format", name)
        }

        nonisolated static func statusRemoved(_ name: String) -> String {
            L10n.tr("startup.status.removed_format", name)
        }
        nonisolated static var scanningDescription: String { L10n.tr("startup.scanning_description") }
        nonisolated static var total: String { L10n.tr("startup.total") }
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

        nonisolated static var errorOpenLoginItems: String { L10n.tr("startup.error.open_login_items") }

        nonisolated static func errorReadPlist(_ fileName: String) -> String {
            L10n.tr("startup.error.read_plist_format", fileName)
        }

        nonisolated static func errorWritePlist(_ path: String, _ reason: String) -> String {
            L10n.tr("startup.error.write_plist_format", path, reason)
        }

        nonisolated static func errorRemoveItem(_ name: String, _ reason: String) -> String {
            L10n.tr("startup.error.remove_item_format", name, reason)
        }
    }

    enum Settings {
        nonisolated static var title: String { L10n.tr("settings_title") }
        nonisolated static var subtitle: String { L10n.tr("settings_subtitle") }
        nonisolated static var languageSectionTitle: String { L10n.tr("language_section_title") }
        nonisolated static var languageLabel: String { L10n.tr("language_label") }
        nonisolated static var languageSubtitle: String { L10n.tr("language_subtitle") }
        nonisolated static var languageSystem: String { L10n.tr("language_system") }
        
        nonisolated static var updatesSectionTitle: String { L10n.tr("updates_section_title") }
        nonisolated static var versionLabel: String { L10n.tr("version_label") }
        nonisolated static var autoUpdateLabel: String { L10n.tr("auto_update_label") }
        nonisolated static var autoUpdateSubtitle: String { L10n.tr("auto_update_subtitle") }
        
        nonisolated static var checkUpdatesBtn: String { L10n.tr("check_updates_btn") }
        nonisolated static var installUpdateBtn: String { L10n.tr("install_update_btn") }
        nonisolated static var openReleaseBtn: String { L10n.tr("open_release_btn") }
        
        nonisolated static var updateUpToDate: String { L10n.tr("update_up_to_date") }
        nonisolated static var updateAvailable: String { L10n.tr("update_available") }
        nonisolated static var updateNoReleases: String { L10n.tr("update_no_releases") }
        nonisolated static var updateError: String { L10n.tr("update_error") }
        nonisolated static var updateConfigureRepo: String { L10n.tr("update_configure_repo") }
        nonisolated static var updateDownloading: String { L10n.tr("update_downloading") }
        nonisolated static var updateExtracting: String { L10n.tr("update_extracting") }
        nonisolated static var updateInstalling: String { L10n.tr("update_installing") }
        nonisolated static var updateInvalidBundle: String { L10n.tr("update_invalid_bundle") }
        nonisolated static var updateInstallFailed: String { L10n.tr("update_install_failed") }
    }
}
