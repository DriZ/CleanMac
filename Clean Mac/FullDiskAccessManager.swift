//
//  FullDiskAccessManager.swift
//  Clean Mac
//
//  Created by driz on 05.12.2026.
//

import Foundation
import AppKit
import Combine

@MainActor
final class FullDiskAccessManager: ObservableObject {
    static let shared = FullDiskAccessManager()

    @Published var hasFullDiskAccess: Bool = false
    private var becomeActiveObserver: NSObjectProtocol?

    init() {
        refreshStatus()
        becomeActiveObserver = NotificationCenter.default.addObserver(
            forName: NSApplication.didBecomeActiveNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated {
                self?.refreshStatus()
            }
        }
    }

    deinit {
        if let observer = becomeActiveObserver {
            NotificationCenter.default.removeObserver(observer)
        }
    }

    func refreshStatus() {
        hasFullDiskAccess = Self.checkFullDiskAccess()
    }

    func openSystemSettings() {
        let urlString = "x-apple.systempreferences:com.apple.preference.security?Privacy_AllFiles"
        if let url = URL(string: urlString) {
            NSWorkspace.shared.open(url)
        }
    }

    nonisolated static func checkFullDiskAccess() -> Bool {
        let fm = FileManager.default
        let home = fm.homeDirectoryForCurrentUser

        // Проверяем Mail: если он существует, без FDA чтение содержимого обычно блокируется
        let mailDir = home.appendingPathComponent("Library/Mail")
        var isDir: ObjCBool = false
        if fm.fileExists(atPath: mailDir.path, isDirectory: &isDir), isDir.boolValue {
            do {
                _ = try fm.contentsOfDirectory(atPath: mailDir.path)
                return true
            } catch {
                return false
            }
        }

        // Запасной вариант — Safari Bookmarks.plist
        let bookmarksURL = home.appendingPathComponent("Library/Safari/Bookmarks.plist")
        if fm.fileExists(atPath: bookmarksURL.path) {
            if let handle = try? FileHandle(forReadingFrom: bookmarksURL) {
                try? handle.close()
                return true
            }
            return false
        }

        return false
    }
}
