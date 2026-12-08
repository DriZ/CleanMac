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
}

struct StartupItem: Identifiable, Hashable, Sendable {
    let id = UUID()
    let label: String          // launchd label (для LaunchAgent/LaunchDaemon) или имя элемента (Login Item)
    let name: String           // читаемое имя для отображения
    let path: String           // путь к plist или к приложению
    let type: StartupItemType
    var isEnabled: Bool
    let url: URL               // URL plist-файла (LaunchAgent/Daemon) или nil для Login Item

    func hash(into hasher: inout Hasher) {
        hasher.combine(id)
    }

    static func == (lhs: StartupItem, rhs: StartupItem) -> Bool {
        lhs.id == rhs.id
    }
}
