//
//  AppUninstallerModels.swift
//  Clean Mac
//
//  Created by driz on 05.12.2026.
//

import Foundation
import AppKit
import Combine
import Darwin

enum DiskAccessStatus {
    case granted
    case limitedOrDenied
}

enum UninstallError: LocalizedError {
    case partialFailure(failedPaths: [String], underlyingError: Error)

    var errorDescription: String? {
        switch self {
        case .partialFailure(let failedPaths, let underlyingError):
            let names = failedPaths.map { URL(fileURLWithPath: $0).lastPathComponent }.joined(separator: ", ")
            return LanguageManager.tr("uninstaller.partial_uninstall_failed_format", names, underlyingError.localizedDescription)
        }
    }
}

// Модель найденного остаточного файла, папки или записи Dock
struct ResidualItem: Identifiable, Hashable {
    let id = UUID()
    let url: URL
    let category: String
    let size: Int64
    var isSelected: Bool = true
    var isDockTile: Bool = false
    var isAccessRestricted: Bool = false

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
    @Published var diskAccessStatus: DiskAccessStatus = .limitedOrDenied

    private let fileManager = FileManager.default

    init() {
        refreshDiskAccessStatus()
    }

    func refreshDiskAccessStatus() {
        diskAccessStatus = Self.checkFullDiskAccess() ? .granted : .limitedOrDenied
    }

    func openFullDiskAccessSettings() {
        if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_AllFiles") {
            NSWorkspace.shared.open(url)
        }
    }

    nonisolated static func checkFullDiskAccess() -> Bool {
        let fm = FileManager.default
        let home = fm.homeDirectoryForCurrentUser
        let probeDirs: [URL] = [
            home.appendingPathComponent("Library/Mail"),
            home.appendingPathComponent("Library/Messages"),
            home.appendingPathComponent("Library/Safari")
        ]

        for dir in probeDirs {
            guard fm.fileExists(atPath: dir.path) else { continue }
            if let _ = try? fm.contentsOfDirectory(at: dir, includingPropertiesForKeys: nil, options: []) {
                return true
            }
            if let d = opendir(dir.path) {
                closedir(d)
                return true
            }
        }
        return false
    }

    func loadApplications() async {
        isLoadingApps = true
        refreshDiskAccessStatus()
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

        let urlsWithIndices = self.apps.enumerated().map { ($0.offset, $0.element.appURL) }

        await withTaskGroup(of: (Int, Int64).self) { group in
            let maxConcurrent = 4
            var nextIndex = 0

            func enqueueNext() {
                guard nextIndex < urlsWithIndices.count else { return }
                let (idx, url) = urlsWithIndices[nextIndex]
                nextIndex += 1
                group.addTask(priority: .utility) {
                    let size = Self.computeDirectorySize(at: url, followSymlinks: false)
                    return (idx, size)
                }
            }

            for _ in 0..<min(maxConcurrent, urlsWithIndices.count) {
                enqueueNext()
            }

            for await (idx, calculatedSize) in group {
                if self.apps.indices.contains(idx) {
                    self.apps[idx].appSize = calculatedSize
                }
                enqueueNext()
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
        refreshDiskAccessStatus()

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

        var vendorTokens = Set<String>()
        if let bid = bundleID {
            let segments = bid.split(separator: ".").map { String($0).lowercased() }
            if segments.count >= 2 {
                let vendor = segments[1]
                if vendor.count >= 4 && !blockedTokens.contains(vendor) {
                    vendorTokens.insert(vendor)
                }
            }
            for seg in segments.dropFirst(2) {
                if seg.count >= 3 && !blockedTokens.contains(seg) {
                    exactTokens.insert(seg)
                }
            }
            if bid.contains("vscode") {
                exactTokens.insert("vscode")
            }
        }

        let hasFDA = Self.checkFullDiskAccess()

        let foundResiduals = await Task.detached(priority: .userInitiated) { [bundleID, appNameLower, appPathLower, canMatchByName, exactTokens, vendorTokens, hasFDA] () -> [ResidualItem] in
            let fm = FileManager.default
            let home = fm.homeDirectoryForCurrentUser
            let library = home.appendingPathComponent("Library")

            var results: [ResidualItem] = []
            var seenPaths = Set<String>()

            func matchesTarget(name: String, allowVendorTokens: Bool = false) -> Bool {
                let lower = name.lowercased()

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

                let filteredParts = parts.filter { !blockedTokens.contains($0) }
                if exactTokens.contains(where: { filteredParts.contains($0) }) {
                    return true
                }

                if allowVendorTokens && vendorTokens.contains(where: { filteredParts.contains($0) }) {
                    return true
                }

                return false
            }

            func inspectDirectoryAccess(at path: String) -> (hasEntries: Bool, permissionDenied: Bool) {
                if let entries = try? fm.contentsOfDirectory(atPath: path) {
                    return (!entries.isEmpty, false)
                }

                errno = 0
                guard let dir = opendir(path) else {
                    let denied = (errno == EACCES || errno == EPERM)
                    return (false, denied)
                }
                defer { closedir(dir) }

                while let entry = readdir(dir) {
                    let name = withUnsafePointer(to: &entry.pointee.d_name) { ptr in
                        ptr.withMemoryRebound(to: CChar.self, capacity: Int(entry.pointee.d_namlen) + 1) { cStr in
                            String(cString: cStr)
                        }
                    }
                    if name != "." && name != ".." {
                        return (true, false)
                    }
                }
                return (false, false)
            }

            func addResidual(url: URL, category: String, confident: Bool, followSymlinks: Bool = false, isDockTile: Bool = false) {
                let path = url.standardizedFileURL.path
                let key = isDockTile ? "dock:\(path)" : path
                guard !seenPaths.contains(key) else { return }
                seenPaths.insert(key)

                if isDockTile {
                    results.append(
                        ResidualItem(
                            url: url,
                            category: category,
                            size: 0,
                            isSelected: confident,
                            isDockTile: true,
                            isAccessRestricted: false
                        )
                    )
                    return
                }

                let size = AppUninstallerService.computeDirectorySize(at: url, followSymlinks: followSymlinks)
                let access = inspectDirectoryAccess(at: path)
                let restricted = access.permissionDenied || ((size == 0) && (access.hasEntries || !hasFDA))

                results.append(
                    ResidualItem(
                        url: url,
                        category: category,
                        size: size,
                        isSelected: confident,
                        isDockTile: false,
                        isAccessRestricted: restricted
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

            // 1. Папки внутри ~/Library (включая LaunchAgents и Application Scripts)
            let libraryTargets: [(category: String, folder: URL)] = [
                ("Caches", library.appendingPathComponent("Caches")),
                ("Preferences", library.appendingPathComponent("Preferences")),
                ("Application Support", library.appendingPathComponent("Application Support")),
                ("Application Scripts", library.appendingPathComponent("Application Scripts")),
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

            // 1b. Preferences/ByHost, системные каталоги и кэш пользователя в /var/folders/.../C
            let byHostDir = library.appendingPathComponent("Preferences/ByHost")
            let userVarCDir = URL(fileURLWithPath: NSTemporaryDirectory())
                .deletingLastPathComponent()
                .appendingPathComponent("C")

            let extraSystemDirs: [(category: String, folder: URL, allowVendor: Bool)] = [
                ("Preferences (ByHost)", byHostDir, false),
                ("System Launch Agents", URL(fileURLWithPath: "/Library/LaunchAgents"), false),
                ("System Launch Daemons", URL(fileURLWithPath: "/Library/LaunchDaemons"), false),
                ("System Application Support", URL(fileURLWithPath: "/Library/Application Support"), true),
                ("System Cache", userVarCDir, false)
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

                    if matchesTarget(name: itemURL.lastPathComponent, allowVendorTokens: target.allowVendor) {
                        addResidual(url: itemURL, category: target.category, confident: !target.allowVendor)
                    }
                }
            }

            // 1c. CrashReporter и receipts (.pkg)
            let crashReporterDir = library.appendingPathComponent("Application Support/CrashReporter")
            if let crashItems = try? fm.contentsOfDirectory(
                at: crashReporterDir,
                includingPropertiesForKeys: [.isSymbolicLinkKey],
                options: []
            ) {
                for itemURL in crashItems {
                    let isSymlink = (try? itemURL.resourceValues(forKeys: [.isSymbolicLinkKey]))?.isSymbolicLink == true
                    if isSymlink { continue }

                    if matchesTarget(name: itemURL.lastPathComponent) {
                        addResidual(url: itemURL, category: "Crash Reports", confident: false)
                    }
                }
            }

            let receiptsDir = URL(fileURLWithPath: "/private/var/db/receipts")
            if let receiptItems = try? fm.contentsOfDirectory(
                at: receiptsDir,
                includingPropertiesForKeys: [.isSymbolicLinkKey],
                options: []
            ) {
                for itemURL in receiptItems {
                    let isSymlink = (try? itemURL.resourceValues(forKeys: [.isSymbolicLinkKey]))?.isSymbolicLink == true
                    if isSymlink { continue }

                    let lower = itemURL.lastPathComponent.lowercased()
                    if let bid = bundleID, !bid.isEmpty, lower.hasPrefix(bid) {
                        addResidual(url: itemURL, category: "Receipts", confident: false)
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

        var failedPaths: [String] = []
        var lastError: Error?

        for url in urlsToTrash {
            guard fileManager.fileExists(atPath: url.path) else { continue }
            do {
                try PrivilegedFileRemover.removeItemSafely(at: url)
            } catch {
                failedPaths.append(url.path)
                lastError = error
            }
        }

        if shouldRemoveFromDock {
            removeAppFromDock(app: app)
        }

        // Если сам .app удалён (или не попал в список ошибок), убираем приложение из списка
        let appPath = app.appURL.standardizedFileURL.path
        if !failedPaths.contains(where: { URL(fileURLWithPath: $0).standardizedFileURL.path == appPath }) {
            apps.removeAll { $0.id == app.id }
        }

        if let error = lastError, !failedPaths.isEmpty {
            throw UninstallError.partialFailure(failedPaths: failedPaths, underlyingError: error)
        }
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

            let process = Process()
            process.executableURL = URL(fileURLWithPath: "/usr/bin/killall")
            process.arguments = ["Dock"]
            try? process.run()
        }
    }

    nonisolated static func computeDirectorySize(at url: URL, followSymlinks: Bool) -> Int64 {
        let fm = FileManager.default
        let rootPath = url.standardizedFileURL.path

        guard let rootValues = try? url.resourceValues(forKeys: [.isDirectoryKey, .isSymbolicLinkKey, .fileSizeKey]) else {
            return posixDirectorySize(at: url, followSymlinks: followSymlinks)
        }

        if rootValues.isSymbolicLink == true {
            if !followSymlinks {
                return Int64(rootValues.fileSize ?? 0)
            }
            return computeDirectorySize(at: url.resolvingSymlinksInPath(), followSymlinks: followSymlinks)
        }

        if rootValues.isDirectory != true {
            return Int64(max(0, rootValues.fileSize ?? 0))
        }

        var visitedDirs = Set<String>([rootPath])
        var total: Int64 = 0
        var hadReadError = false

        let keys: Set<URLResourceKey> = [
            .isDirectoryKey,
            .isSymbolicLinkKey,
            .fileSizeKey,
            .totalFileAllocatedSizeKey,
            .fileAllocatedSizeKey
        ]

        let options: FileManager.DirectoryEnumerationOptions = followSymlinks ? [] : []

        guard let enumerator = fm.enumerator(
            at: url,
            includingPropertiesForKeys: Array(keys),
            options: options,
            errorHandler: { _, error in
                if (error as NSError).code == NSFileReadNoPermissionError {
                    hadReadError = true
                }
                return true
            }
        ) else {
            return posixDirectorySize(at: url, followSymlinks: followSymlinks)
        }

        for case let fileURL as URL in enumerator {
            guard let values = try? fileURL.resourceValues(forKeys: keys) else {
                continue
            }

            if values.isSymbolicLink == true {
                if !followSymlinks {
                    total += Int64(max(0, values.fileSize ?? 0))
                } else {
                    total += computeDirectorySize(at: fileURL.resolvingSymlinksInPath(), followSymlinks: true)
                }
                continue
            }

            if values.isDirectory == true {
                let dirPath = fileURL.standardizedFileURL.path
                if !visitedDirs.insert(dirPath).inserted {
                    enumerator.skipDescendants()
                }
                continue
            }

            let allocated = values.totalFileAllocatedSize ?? values.fileAllocatedSize ?? values.fileSize ?? 0
            total += Int64(max(0, allocated))
        }

        if total == 0 && hadReadError {
            return posixDirectorySize(at: url, followSymlinks: followSymlinks)
        }

        return total
    }

    nonisolated private static func posixDirectorySize(at url: URL, followSymlinks: Bool) -> Int64 {
        var visitedInodes = Set<String>()

        func scanDir(path: String) -> Int64 {
            guard let dir = opendir(path) else { return 0 }
            defer { closedir(dir) }

            var total: Int64 = 0
            while let entry = readdir(dir) {
                let name = withUnsafePointer(to: &entry.pointee.d_name) { ptr in
                    ptr.withMemoryRebound(to: CChar.self, capacity: Int(entry.pointee.d_namlen) + 1) { cStr in
                        String(cString: cStr)
                    }
                }
                if name == "." || name == ".." { continue }

                let childPath = (path as NSString).appendingPathComponent(name)
                var st = stat()
                let statResult = followSymlinks ? stat(childPath, &st) : lstat(childPath, &st)
                guard statResult == 0 else { continue }

                let mode = st.st_mode & S_IFMT
                if mode == S_IFLNK && !followSymlinks {
                    total += Int64(st.st_size)
                } else if mode == S_IFDIR {
                    let key = "\(st.st_dev)-\(st.st_ino)"
                    if visitedInodes.insert(key).inserted {
                        total += scanDir(path: childPath)
                    }
                } else if mode == S_IFREG {
                    let blocksBytes = Int64(st.st_blocks) * 512
                    total += blocksBytes > 0 ? blocksBytes : Int64(st.st_size)
                }
            }
            return total
        }

        return scanDir(path: url.standardizedFileURL.path)
    }
}

extension Int64 {
    var formattedFileSize: String {
        let formatter = ByteCountFormatter()
        formatter.countStyle = .file
        return formatter.string(fromByteCount: self)
    }
}
