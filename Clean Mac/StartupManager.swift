//
//  StartupManager.swift
//  Clean Mac
//
//  Created by driz on 08.12.2026.
//

import Foundation
import AppKit
import Combine
import CoreServices

@MainActor
final class StartupManager: ObservableObject {
    @Published var items: [StartupItem] = []
    @Published var isLoading = false
    @Published var lastError: String?

    private let fileManager = FileManager.default

    private var launchDirs: [(type: StartupItemType, url: URL)] {
        [
            (.launchAgent, fileManager.homeDirectoryForCurrentUser.appendingPathComponent("Library/LaunchAgents")),
            (.launchAgent, URL(fileURLWithPath: "/Library/LaunchAgents")),
            (.launchDaemon, URL(fileURLWithPath: "/Library/LaunchDaemons"))
        ]
    }

    func load() async {
        isLoading = true
        defer { isLoading = false }
        lastError = nil

        var collected: [StartupItem] = []

        for (type, dirURL) in launchDirs {
            guard let contents = try? fileManager.contentsOfDirectory(
                at: dirURL,
                includingPropertiesForKeys: [.isRegularFileKey, .nameKey],
                options: [.skipsHiddenFiles]
            ) else { continue }

            for plistURL in contents.filter({ $0.pathExtension == "plist" }) {
                if let item = makeLaunchItem(from: plistURL, type: type) {
                    collected.append(item)
                }
            }
        }

        let loginItems = loadLoginItems()
        collected.append(contentsOf: loginItems)

        collected.sort { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
        self.items = collected
    }

    private func makeLaunchItem(from plistURL: URL, type: StartupItemType) -> StartupItem? {
        guard let plist = NSDictionary(contentsOf: plistURL) else { return nil }

        let label = plist["Label"] as? String ?? plistURL.deletingPathExtension().lastPathComponent

        var displayName = label
        if let program = plist["Program"] as? String {
            displayName = URL(fileURLWithPath: program).lastPathComponent
        } else if let args = plist["ProgramArguments"] as? [String], let first = args.first {
            displayName = URL(fileURLWithPath: first).lastPathComponent
        }

        let disabled = plist["Disabled"] as? Bool ?? false

        return StartupItem(
            label: label,
            name: displayName,
            path: plistURL.path,
            type: type,
            isEnabled: !disabled,
            url: plistURL
        )
    }

    private func loadLoginItems() -> [StartupItem] {
        var result: [StartupItem] = []

        guard let listRef = LSSharedFileListCreate(nil, kLSSharedFileListSessionLoginItems.takeRetainedValue(), nil)?.takeRetainedValue() else {
            return result
        }

        let snapshot = (LSSharedFileListCopySnapshot(listRef, nil)?.takeRetainedValue() as NSArray?) as? [LSSharedFileListItem] ?? []

        for item in snapshot {
            guard let urlRef = LSSharedFileListItemCopyResolvedURL(item, 0, nil)?.takeRetainedValue() else { continue }
            let url = urlRef as URL

            let name = url.deletingPathExtension().lastPathComponent
            let label = "loginitem:\(name)"

            result.append(
                StartupItem(
                    label: label,
                    name: name,
                    path: url.path,
                    type: .loginItem,
                    isEnabled: true,
                    url: url
                )
            )
        }

        return result
    }

    func toggle(item: StartupItem) async -> Bool {
        switch item.type {
        case .launchAgent, .launchDaemon:
            return await toggleLaunchItem(item: item)
        case .loginItem:
            return removeLoginItem(item: item)
        }
    }

    private func toggleLaunchItem(item: StartupItem) async -> Bool {
        let plistURL = item.url
        guard let plist = NSMutableDictionary(contentsOf: plistURL) else {
            lastError = "Не удалось прочитать \(plistURL.lastPathComponent)"
            return false
        }

        let newEnabled = !item.isEnabled

        if newEnabled {
            plist.removeObject(forKey: "Disabled")
        } else {
            plist["Disabled"] = true
        }

        do {
            try writePlist(plist, to: plistURL)
        } catch {
            lastError = "Нет прав для записи в \(plistURL.path): \(error.localizedDescription)"
            return false
        }

        applyLaunchctl(label: item.label, enable: newEnabled)
        return true
    }

    private func writePlist(_ plist: NSMutableDictionary, to url: URL) throws {
        let data = try PropertyListSerialization.data(
            fromPropertyList: plist,
            format: .xml,
            options: 0
        )
        try data.write(to: url, options: .atomic)
    }

    private func applyLaunchctl(label: String, enable: Bool) {
        let operation = enable ? "enable" : "disable"
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/bin/launchctl")
        process.arguments = [operation, "user/\(getuid())/\(label)"]
        process.standardOutput = FileHandle.nullDevice
        process.standardError = FileHandle.nullDevice
        try? process.run()
    }

    private func removeLoginItem(item: StartupItem) -> Bool {
        guard let listRef = LSSharedFileListCreate(nil, kLSSharedFileListSessionLoginItems.takeRetainedValue(), nil)?.takeRetainedValue() else {
            lastError = "Не удалось открыть список элементов входа"
            return false
        }

        let snapshot = (LSSharedFileListCopySnapshot(listRef, nil)?.takeRetainedValue() as NSArray?) as? [LSSharedFileListItem] ?? []

        for listItem in snapshot {
            guard let urlRef = LSSharedFileListItemCopyResolvedURL(listItem, 0, nil)?.takeRetainedValue() else { continue }
            let url = urlRef as URL

            if url.path == item.path {
                let result = LSSharedFileListItemRemove(listRef, listItem)
                return result == noErr
            }
        }

        return false
    }

    func removeLaunchItem(item: StartupItem) async -> Bool {
        guard item.type == .launchAgent || item.type == .launchDaemon else { return false }
        let plistURL = item.url

        do {
            try fileManager.trashItem(at: plistURL, resultingItemURL: nil)
            return true
        } catch {
            lastError = "Не удалось удалить \(plistURL.lastPathComponent): \(error.localizedDescription)"
            return false
        }
    }
}