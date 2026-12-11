//
//  AppUninstallerModels.swift
//  Clean Mac
//
//  Created by driz on 05.12.2026.
//

import Foundation
import AppKit
import Combine

// Модель найденного остаточного файла, папки или записи Dock
struct ResidualItem: Identifiable, Hashable {
    let id = UUID()
    let url: URL
    let category: String
    let size: Int64
    var isSelected: Bool = true
    var isDockTile: Bool = false
    
    func hash(into hasher: inout Hasher) {
        hasher.combine(id)
    }
    
    static func == (lhs: ResidualItem, rhs: ResidualItem) -> Bool {
        lhs.id == rhs.id
    }
}

// Модель установленного приложения
struct InstalledApp: Identifiable, Hashable {
    let id = UUID()
    let name: String
    let bundleIdentifier: String?
    let version: String
    let appURL: URL
    let icon: NSImage
    var appSize: Int64
    var residuals: [ResidualItem] = []
    var isScanningResiduals: Bool = false
    
    var totalRemovalSize: Int64 {
        let selectedResidualsSize = residuals.filter(\.isSelected).reduce(0) { $0 + $1.size }
        return appSize + selectedResidualsSize
    }
    
    static func == (lhs: InstalledApp, rhs: InstalledApp) -> Bool {
        lhs.id == rhs.id
    }
    
    func hash(into hasher: inout Hasher) {
        hasher.combine(id)
    }
}

@MainActor
class AppUninstallerService: ObservableObject {
    @Published var apps: [InstalledApp] = []
    @Published var isLoadingApps: Bool = false
    
    private let fileManager = FileManager.default
    
    func loadApplications() async {
        isLoadingApps = true
        defer { isLoadingApps = false }
        
        let home = fileManager.homeDirectoryForCurrentUser
        let searchDirs: [URL] = [
            URL(fileURLWithPath: "/Applications"),
            home.appendingPathComponent("Applications")
        ]
        
        var appURLs: [URL] = []
        var seenAppPaths = Set<String>()

        func collectApps(in directory: URL, depth: Int, maxDepth: Int) {
            guard depth <= maxDepth,
                  let contents = try? fileManager.contentsOfDirectory(
                      at: directory,
                      includingPropertiesForKeys: [.isDirectoryKey, .isPackageKey],
                      options: [.skipsHiddenFiles]
                  ) else { return }

            for itemURL in contents {
                let values = try? itemURL.resourceValues(forKeys: [.isDirectoryKey, .isPackageKey])
                let isPackage = values?.isPackage == true
                let isDirectory = values?.isDirectory == true

                if itemURL.pathExtension == "app" || isPackage {
                    let standardized = itemURL.standardizedFileURL.path
                    if seenAppPaths.insert(standardized).inserted {
                        appURLs.append(itemURL)
                    }
                    // Внутрь .app не углубляемся
                    continue
                }

                if isDirectory && depth < maxDepth {
                    collectApps(in: itemURL, depth: depth + 1, maxDepth: maxDepth)
                }
            }
        }

        for dir in searchDirs {
            collectApps(in: dir, depth: 0, maxDepth: 2)
        }
        
        var foundApps: [InstalledApp] = appURLs.compactMap { url in
            makeInstalledAppMetadata(from: url)
        }
        
        foundApps.sort { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
        self.apps = foundApps
        
        for idx in self.apps.indices {
            let url = self.apps[idx].appURL
            let calculatedSize = await Task.detached(priority: .utility) {
                Self.computeDirectorySize(at: url, followSymlinks: false)
            }.value
            
            if self.apps.indices.contains(idx) {
                self.apps[idx].appSize = calculatedSize
            }
        }
    }
    
    private func makeInstalledAppMetadata(from url: URL) -> InstalledApp? {
        let plistURL = url.appendingPathComponent("Contents/Info.plist")
        let plistDict = NSDictionary(contentsOf: plistURL)
        
        let bundleID = plistDict?["CFBundleIdentifier"] as? String
        let displayName = (plistDict?["CFBundleDisplayName"] as? String)
            ?? (plistDict?["CFBundleName"] as? String)
            ?? url.deletingPathExtension().lastPathComponent
        let version = (plistDict?["CFBundleShortVersionString"] as? String) ?? "1.0"
        
        let icon = NSWorkspace.shared.icon(forFile: url.path)
        icon.size = NSSize(width: 64, height: 64)
        
        return InstalledApp(
            name: displayName,
            bundleIdentifier: bundleID,
            version: version,
            appURL: url,
            icon: icon,
            appSize: 0
        )
    }
    
    func scanResiduals(for appIndex: Int) async {
        guard apps.indices.contains(appIndex) else { return }
        apps[appIndex].isScanningResiduals = true
        
        let app = apps[appIndex]
        let bundleID = app.bundleIdentifier?.lowercased()
        let appNameLower = app.name.lowercased().trimmingCharacters(in: .whitespacesAndNewlines)
        let appPathLower = app.appURL.standardizedFileURL.path.lowercased()
        let canMatchByName = appNameLower.count >= 3
        
        let isAppleApp = bundleID?.hasPrefix("com.apple.") == true

        let blockedTokens: Set<String> = [
            "com", "org", "net", "io", "co", "dev",
            "app", "apps", "mac", "macos", "osx", "apple",
            "helper", "agent", "daemon", "service", "updater", "launcher",
            "client", "desktop", "viewer", "electron", "gpu", "framework",
            "microsoft", "google", "adobe", "jetbrains"
        ]

        var exactTokens = Set<String>()
        if canMatchByName {
            exactTokens.insert(appNameLower)
            for word in appNameLower.split(whereSeparator: { !$0.isLetter && !$0.isNumber }).map(String.init) {
                if word.count >= 4 && !blockedTokens.contains(word) {
                    exactTokens.insert(word)
                }
            }
        }

        if let bid = bundleID {
            let segments = bid.split(separator: ".").map { String($0).lowercased() }
            for seg in segments.dropFirst(2) {
                if seg.count >= 3 && !blockedTokens.contains(seg) {
                    exactTokens.insert(seg)
                }
            }
            if bid.contains("vscode") {
                exactTokens.insert("vscode")
            }
        }
        
        let foundResiduals = await Task.detached(priority: .userInitiated) { [bundleID, appNameLower, appPathLower, canMatchByName, exactTokens] () -> [ResidualItem] in
            let fm = FileManager.default
            let home = fm.homeDirectoryForCurrentUser
            let library = home.appendingPathComponent("Library")
            
            var results: [ResidualItem] = []
            var seenPaths = Set<String>()
            
            func matchesTarget(name: String) -> Bool {
                let lower = name.lowercased()

                // Защита системных бандлов Apple при удалении стороннего софта
                if !isAppleApp && (lower == "com.apple" || lower.hasPrefix("com.apple.")) {
                    return false
                }

                if let bid = bundleID, !bid.isEmpty {
                    if lower == bid
                        || lower.hasPrefix(bid + ".")
                        || lower.hasPrefix(bid + "-")
                        || lower.hasPrefix(bid + "_") {
                        return true
                    }
                }

                if canMatchByName && lower == appNameLower {
                    return true
                }

                let parts = lower.split { ch in
                    !ch.isLetter && !ch.isNumber
                }.map(String.init)

                // Точное совпадение одного из токенов приложения (исключая общие слова вроде macos)
                let filteredParts = parts.filter { !blockedTokens.contains($0) }
                if exactTokens.contains(where: { filteredParts.contains($0) }) {
                    return true
                }

                return false
            }
            
            func addResidual(url: URL, category: String, confident: Bool, followSymlinks: Bool = false, isDockTile: Bool = false) {
                let path = url.standardizedFileURL.path
                let key = isDockTile ? "dock:\(path)" : path
                guard !seenPaths.contains(key) else { return }
                seenPaths.insert(key)
                
                let size = isDockTile ? 0 : AppUninstallerService.computeDirectorySize(at: url, followSymlinks: followSymlinks)
                results.append(
                    ResidualItem(
                        url: url,
                        category: category,
                        size: size,
                        isSelected: confident,
                        isDockTile: isDockTile
                    )
                )
            }
            
            // 0. Проверяем иконку приложения в Dock
            let dockPlistURL = library.appendingPathComponent("Preferences/com.apple.dock.plist")
            if let dockData = try? Data(contentsOf: dockPlistURL),
               let plist = try? PropertyListSerialization.propertyList(from: dockData, options: [], format: nil) as? [String: Any],
               let persistentApps = plist["persistent-apps"] as? [[String: Any]] {
                for tile in persistentApps {
                    guard let tileData = tile["tile-data"] as? [String: Any] else { continue }
                    let tileBundleID = (tileData["bundle-identifier"] as? String)?.lowercased()
                    let tileLabel = (tileData["file-label"] as? String)?.lowercased()
                    let urlString = ((tileData["file-data"] as? [String: Any])?["_CFURLString"] as? String) ?? ""
                    let decodedPath = (URL(string: urlString)?.path ?? urlString).lowercased()
                    
                    let pathMatches = !decodedPath.isEmpty && decodedPath == appPathLower
                    let bundleMatches = bundleID != nil && tileBundleID == bundleID
                    let labelMatches = canMatchByName && tileLabel == appNameLower
                    
                    if pathMatches || bundleMatches || labelMatches {
                        addResidual(url: app.appURL, category: "Dock Icon", confident: true, isDockTile: true)
                        break
                    }
                }
            }
            
            // 1. Папки внутри ~/Library (включая LaunchAgents)
            let libraryTargets: [(category: String, folder: URL)] = [
                ("Caches", library.appendingPathComponent("Caches")),
                ("Preferences", library.appendingPathComponent("Preferences")),
                ("Application Support", library.appendingPathComponent("Application Support")),
                ("Saved State", library.appendingPathComponent("Saved Application State")),
                ("Containers", library.appendingPathComponent("Containers")),
                ("Group Containers", library.appendingPathComponent("Group Containers")),
                ("WebKit", library.appendingPathComponent("WebKit")),
                ("HTTP Storages", library.appendingPathComponent("HTTPStorages")),
                ("Logs", library.appendingPathComponent("Logs")),
                ("Launch Agents", library.appendingPathComponent("LaunchAgents"))
            ]
            
            for target in libraryTargets {
                guard let items = try? fm.contentsOfDirectory(
                    at: target.folder,
                    includingPropertiesForKeys: [.isSymbolicLinkKey],
                    options: []
                ) else { continue }
                
                for itemURL in items {
                    let isSymlink = (try? itemURL.resourceValues(forKeys: [.isSymbolicLinkKey]))?.isSymbolicLink == true
                    if isSymlink { continue }
                    
                    if matchesTarget(name: itemURL.lastPathComponent) {
                        addResidual(url: itemURL, category: target.category, confident: true)
                    }
                }
            }
            
            // 1b. Preferences/ByHost, системные LaunchAgents/LaunchDaemons и кэш пользователя в /var/folders/.../C
            let byHostDir = library.appendingPathComponent("Preferences/ByHost")
            let userVarCDir = URL(fileURLWithPath: NSTemporaryDirectory())
                .deletingLastPathComponent()
                .appendingPathComponent("C")
            
            let extraSystemDirs: [(category: String, folder: URL)] = [
                ("Preferences (ByHost)", byHostDir),
                ("System Launch Agents", URL(fileURLWithPath: "/Library/LaunchAgents")),
                ("System Launch Daemons", URL(fileURLWithPath: "/Library/LaunchDaemons")),
                ("System Cache", userVarCDir)
            ]
            
            for target in extraSystemDirs {
                guard let items = try? fm.contentsOfDirectory(
                    at: target.folder,
                    includingPropertiesForKeys: [.isSymbolicLinkKey],
                    options: []
                ) else { continue }
                
                for itemURL in items {
                    let isSymlink = (try? itemURL.resourceValues(forKeys: [.isSymbolicLinkKey]))?.isSymbolicLink == true
                    if isSymlink { continue }
                    
                    if matchesTarget(name: itemURL.lastPathComponent) {
                        addResidual(url: itemURL, category: target.category, confident: true)
                    }
                }
            }
            
            // 2. Скрытые папки/файлы в домашней директории (~/.vscode, ~/.ollama) и внутри ~/.config / ~/.cache
            let extraDotRoots: [(category: String, folder: URL)] = [
                ("Home Dotfolder", home),
                ("Config", home.appendingPathComponent(".config")),
                ("Cache", home.appendingPathComponent(".cache"))
            ]
            
            for root in extraDotRoots {
                guard let items = try? fm.contentsOfDirectory(
                    at: root.folder,
                    includingPropertiesForKeys: [.isSymbolicLinkKey],
                    options: []
                ) else { continue }
                
                for itemURL in items {
                    let isSymlink = (try? itemURL.resourceValues(forKeys: [.isSymbolicLinkKey]))?.isSymbolicLink == true
                    if isSymlink { continue }
                    
                    let rawName = itemURL.lastPathComponent
                    let cleanedName = rawName.hasPrefix(".") ? String(rawName.dropFirst()) : rawName
                    if matchesTarget(name: cleanedName) {
                        addResidual(url: itemURL, category: root.category, confident: true)
                    }
                }
            }
            
            // 3. CLI-бинарники в /usr/local/bin и /opt/homebrew/bin
            let binDirs: [(category: String, url: URL)] = [
                ("CLI Binary", URL(fileURLWithPath: "/usr/local/bin")),
                ("Homebrew Binary", URL(fileURLWithPath: "/opt/homebrew/bin"))
            ]
            
            for binDir in binDirs {
                guard let items = try? fm.contentsOfDirectory(
                    at: binDir.url,
                    includingPropertiesForKeys: nil,
                    options: []
                ) else { continue }
                
                for itemURL in items {
                    let lower = itemURL.lastPathComponent.lowercased()
                    if exactTokens.contains(lower) {
                        addResidual(url: itemURL, category: binDir.category, confident: true, followSymlinks: false)
                    }
                }
            }
            
            return results.sorted {
                if $0.isDockTile != $1.isDockTile { return !$0.isDockTile }
                return $0.size > $1.size
            }
        }.value
        
        if apps.indices.contains(appIndex) && apps[appIndex].id == app.id {
            apps[appIndex].residuals = foundResiduals
            apps[appIndex].isScanningResiduals = false
        }
    }
    
    func uninstall(app: InstalledApp) async throws {
        var shouldRemoveFromDock = false
        var urlsToTrash: [URL] = [app.appURL]
        
        for residual in app.residuals where residual.isSelected {
            if residual.isDockTile {
                shouldRemoveFromDock = true
            } else {
                urlsToTrash.append(residual.url)
            }
        }
        
        for url in urlsToTrash {
            guard fileManager.fileExists(atPath: url.path) else { continue }
            try PrivilegedFileRemover.removeItemSafely(at: url)
        }
        
        if shouldRemoveFromDock {
            removeAppFromDock(app: app)
        }
        
        apps.removeAll { $0.id == app.id }
    }
    
    private func removeAppFromDock(app: InstalledApp) {
        let dockPlistURL = fileManager.homeDirectoryForCurrentUser
            .appendingPathComponent("Library/Preferences/com.apple.dock.plist")
        
        guard let dockData = try? Data(contentsOf: dockPlistURL),
              var plist = try? PropertyListSerialization.propertyList(from: dockData, options: .mutableContainersAndLeaves, format: nil) as? [String: Any],
              var persistentApps = plist["persistent-apps"] as? [[String: Any]] else {
            return
        }
        
        let appPathLower = app.appURL.standardizedFileURL.path.lowercased()
        let bundleIDLower = app.bundleIdentifier?.lowercased()
        let appNameLower = app.name.lowercased()
        
        persistentApps.removeAll { tile in
            guard let tileData = tile["tile-data"] as? [String: Any] else { return false }
            let tileBundleID = (tileData["bundle-identifier"] as? String)?.lowercased()
            let tileLabel = (tileData["file-label"] as? String)?.lowercased()
            let urlString = ((tileData["file-data"] as? [String: Any])?["_CFURLString"] as? String) ?? ""
            let decodedPath = (URL(string: urlString)?.path ?? urlString).lowercased()
            
            let pathMatches = !decodedPath.isEmpty && decodedPath == appPathLower
            let bundleMatches = bundleIDLower != nil && tileBundleID == bundleIDLower
            let labelMatches = appNameLower.count >= 3 && tileLabel == appNameLower
            
            return pathMatches || bundleMatches || labelMatches
        }
        
        plist["persistent-apps"] = persistentApps
        
        if let updatedData = try? PropertyListSerialization.data(fromPropertyList: plist, format: .binary, options: 0) {
            try? updatedData.write(to: dockPlistURL, options: .atomic)
            
            // Перезапускаем Dock, чтобы иконка пропала сразу
            let process = Process()
            process.executableURL = URL(fileURLWithPath: "/usr/bin/killall")
            process.arguments = ["Dock"]
            try? process.run()
        }
    }
    
    nonisolated static func computeDirectorySize(at url: URL, followSymlinks: Bool) -> Int64 {
        let fm = FileManager.default
        let keys: [URLResourceKey] = [
            .isRegularFileKey,
            .isDirectoryKey,
            .isSymbolicLinkKey,
            .totalFileAllocatedSizeKey,
            .fileAllocatedSizeKey
        ]
        
        guard let values = try? url.resourceValues(forKeys: Set(keys)) else {
            return 0
        }
        
        if values.isSymbolicLink == true && !followSymlinks {
            return Int64(values.totalFileAllocatedSize ?? values.fileAllocatedSize ?? 0)
        }
        
        if values.isRegularFile == true {
            return Int64(values.totalFileAllocatedSize ?? values.fileAllocatedSize ?? 0)
        }
        
        guard values.isDirectory == true,
              let enumerator = fm.enumerator(
                at: url,
                includingPropertiesForKeys: keys,
                options: []
              ) else {
            return 0
        }
        
        var total: Int64 = 0
        for case let fileURL as URL in enumerator {
            guard let fileValues = try? fileURL.resourceValues(forKeys: Set(keys)) else { continue }
            if fileValues.isSymbolicLink == true {
                enumerator.skipDescendants()
                continue
            }
            if fileValues.isRegularFile == true {
                total += Int64(fileValues.totalFileAllocatedSize ?? fileValues.fileAllocatedSize ?? 0)
            }
        }
        return total
    }
}

extension Int64 {
    var formattedFileSize: String {
        let formatter = ByteCountFormatter()
        formatter.countStyle = .file
        return formatter.string(fromByteCount: self)
    }
}
