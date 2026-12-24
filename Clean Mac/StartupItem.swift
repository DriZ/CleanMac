//
//  StartupItem.swift
//  Clean Mac
//
//  Created by driz on 08.12.2026.
//

import Foundation

enum StartupItemType: String, CaseIterable, Identifiable, Sendable {
    case launchAgent = "Launch Agent"
    case launchDaemon = "Launch Daemon"
    case loginItem = "Login Item"

    var id: String { rawValue }

    var localizedTitle: String {
        switch self {
        case .launchAgent:
            return LanguageManager.tr("startup.type.launch_agent")
        case .launchDaemon:
            return LanguageManager.tr("startup.type.launch_daemon")
        case .loginItem:
            return LanguageManager.tr("startup.type.login_item")
        }
    }
}

struct StartupItem: Identifiable, Hashable, Sendable {
    let label: String          // launchd label (для LaunchAgent/LaunchDaemon) или имя элемента (Login Item)
    let name: String           // читаемое имя для отображения
    let path: String           // путь к plist или к приложению
    let type: StartupItemType
    var isEnabled: Bool
    let url: URL               // URL plist-файла (LaunchAgent/Daemon) или URL приложения (Login Item)

    var id: String {
        "\(type.rawValue)|\(path)|\(label)"
    }
}
