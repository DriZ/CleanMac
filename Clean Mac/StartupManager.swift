//
//  StartupManager.swift
//  Clean Mac
//
//  Created by driz on 08.12.2026.
//

import Foundation
import AppKit
import Combine
import UniformTypeIdentifiers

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

    private enum AppleScriptError: LocalizedError {
        case message(String)

        var errorDescription: String? {
            switch self {
            case .message(let text): return text
            }
        }
    }
    
    func groupKey(for item: StartupItem) -> String {
        if item.type == .loginItem {
            return "login:\(item.name.lowercased())"
        }

        if let parent = parentAppInfo(for: item) {
            return "app:\(parent.bundleURL.path.lowercased())"
        }

        let lowerLabel = item.label.lowercased()
        let lowerName = item.name.lowercased()

        if lowerLabel.contains("cloudflare") || lowerName.contains("warp") {
            return "vendor:cloudflare"
        }
        if lowerLabel.contains("oclp") || lowerName.contains("oclp") {
            return "vendor:oclp"
        }
        if lowerLabel.contains("microsoft") || lowerName.contains("edgeupdater") {
            return "vendor:microsoft"
        }
        if lowerLabel.contains("oracle") || lowerName.contains("java") {
            return "vendor:oracle"
        }
        if lowerLabel.contains("rogueamoeba") || lowerName.contains("arkaudiod") {
            return "vendor:rogueamoeba"
        }

        return "item:\(item.name.lowercased())"
    }

    func groupTitle(for item: StartupItem) -> String {
        if item.type == .loginItem {
            return item.name
        }

        if let parent = parentAppInfo(for: item) {
            return parent.name
        }

        let lowerLabel = item.label.lowercased()
        let lowerName = item.name.lowercased()

        if lowerLabel.contains("cloudflare") || lowerName.contains("warp") {
            return "Cloudflare"
        }
        if lowerLabel.contains("oclp") || lowerName.contains("oclp") {
            return "OCLP-Mod"
        }
        if lowerLabel.contains("microsoft") || lowerName.contains("edgeupdater") {
            return "Microsoft"
        }
        if lowerLabel.contains("oracle") || lowerName.contains("java") {
            return "Oracle"
        }
        if lowerLabel.contains("rogueamoeba") || lowerName.contains("arkaudiod") {
            return "Rogue Amoeba"
        }

        return item.name
    }
    
    private struct ParentAppInfo {
        let bundleURL: URL
        let name: String
    }

    private func parentAppInfo(for item: StartupItem) -> ParentAppInfo? {
        guard !item.path.isEmpty,
              let appURL = enclosingAppBundle(forExecutablePath: item.path) else {
            return nil
        }

        let name = bundleDisplayName(for: appURL) ?? appURL.deletingPathExtension().lastPathComponent
        return ParentAppInfo(bundleURL: appURL, name: name)
    }

    private func parentAppName(for item: StartupItem) -> String? {
        let lowerLabel = item.label.lowercased()
        let lowerName = item.name.lowercased()

        if lowerLabel.contains("cloudflare") || lowerName.contains("warp") {
            return "Cloudflare"
        }
        if lowerLabel.contains("oclp") || lowerName.contains("oclp") {
            return "OCLP-Mod"
        }
        if lowerLabel.contains("microsoft") || lowerName.contains("edgeupdater") {
            return "Microsoft"
        }
        if lowerLabel.contains("oracle") || lowerName.contains("java") {
            return "Oracle"
        }
        if lowerLabel.contains("rogueamoeba") || lowerName.contains("arkaudiod") {
            return "Rogue Amoeba"
        }
        if lowerLabel.contains("appcleaner") || lowerName.contains("app cleaner") || lowerName.contains("appcleaner") {
            return "AppCleaner"
        }
        if lowerLabel.contains("viber") || lowerName.contains("viber") {
            return "Viber"
        }
        if lowerLabel.contains("monitorcontrol") || lowerName.contains("monitorcontrol") {
            return "MonitorControl"
        }
        if lowerLabel.contains("linearmouse") || lowerName.contains("linearmouse") {
            return "LinearMouse"
        }
        if lowerLabel.contains("onedrive") || lowerName.contains("onedrive") {
            return "OneDrive"
        }
        if lowerLabel.contains("speedtest") || lowerName.contains("speedtest") {
            return "Speedtest"
        }

        if !item.path.isEmpty, let appURL = enclosingAppBundle(forExecutablePath: item.path) {
            let bundleName = bundleDisplayName(for: appURL) ?? appURL.deletingPathExtension().lastPathComponent
            if !bundleName.isEmpty {
                return bundleName
            }
        }

        let parts = item.label.split(separator: ".")
        if parts.count >= 2 {
            let second = String(parts[1])
            let lowerSecond = second.lowercased()
            if !["apple", "macos", "osx"].contains(lowerSecond), lowerSecond.count >= 2 {
                return second.capitalized
            }
        }

        return nil
    }

    func icon(for item: StartupItem) -> NSImage {
        if item.type == .loginItem {
            if !item.path.isEmpty, fileManager.fileExists(atPath: item.path) {
                return NSWorkspace.shared.icon(forFile: item.path)
            }
            return NSWorkspace.shared.icon(for: .applicationBundle)
        }

        if let parent = parentAppInfo(for: item) {
            return NSWorkspace.shared.icon(forFile: parent.bundleURL.path)
        }

        if let appURL = findRelatedAppURL(for: item) {
            return NSWorkspace.shared.icon(forFile: appURL.path)
        }

        if fileManager.fileExists(atPath: item.path) {
            return NSWorkspace.shared.icon(forFile: item.path)
        }

        return NSWorkspace.shared.icon(for: .unixExecutable)
    }
    
    private func enclosingAppBundle(forExecutablePath execPath: String) -> URL? {
        var current = URL(fileURLWithPath: execPath).standardizedFileURL.resolvingSymlinksInPath()
        var matchedApp: URL?

        while current.path != "/" {
            if current.pathExtension == "app" && fileManager.fileExists(atPath: current.path) {
                // Берём самый внешний .app (например, /Applications/OneDrive.app, а не сам Helper.app)
                matchedApp = current
            }
            current.deleteLastPathComponent()
        }

        return matchedApp
    }

    private func findRelatedAppURL(for item: StartupItem) -> URL? {
        if let plist = NSDictionary(contentsOf: item.url) {
            if let program = plist["Program"] as? String,
               let appURL = enclosingAppBundle(forExecutablePath: program) {
                return appURL
            }
            if let args = plist["ProgramArguments"] as? [String], let first = args.first,
               let appURL = enclosingAppBundle(forExecutablePath: first) {
                return appURL
            }
        }

        let candidateNames: [String]
        let lowerLabel = item.label.lowercased()
        if lowerLabel.contains("cloudflare") || item.name.lowercased().contains("warp") {
            candidateNames = ["Cloudflare WARP.app", "Cloudflare.app"]
        } else if lowerLabel.contains("oclp") {
            candidateNames = ["OpenCore Legacy Patcher.app", "OCLP-Mod.app"]
        } else if lowerLabel.contains("rogueamoeba") {
            candidateNames = ["SoundSource.app", "Audio Hijack.app", "Farrago.app", "Loopback.app"]
        } else {
            candidateNames = ["\(item.name).app"]
        }

        let roots = [
            URL(fileURLWithPath: "/Applications"),
            fileManager.homeDirectoryForCurrentUser.appendingPathComponent("Applications")
        ]

        for root in roots {
            for appName in candidateNames {
                let direct = root.appendingPathComponent(appName)
                if fileManager.fileExists(atPath: direct.path) {
                    return direct
                }
            }
        }

        return nil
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
        
        let embeddedItems = loadEmbeddedBackgroundItems(existingItems: collected)
        collected.append(contentsOf: embeddedItems)

        collected.sort { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
        self.items = collected
    }
    
    private func loadEmbeddedBackgroundItems(existingItems: [StartupItem]) -> [StartupItem] {
        var existingPaths = Set(existingItems.map { $0.path.lowercased() })
        var existingLabels = Set(existingItems.map { $0.label.lowercased() })
        var results: [StartupItem] = []

        let appBundles = discoverApplications()

        for appURL in appBundles {
            let appName = appURL.deletingPathExtension().lastPathComponent
            let loginItemsDir = appURL.appendingPathComponent("Contents/Library/LoginItems", isDirectory: true)
            let launchAgentsDir = appURL.appendingPathComponent("Contents/Library/LaunchAgents", isDirectory: true)

            if let helperApps = try? fileManager.contentsOfDirectory(
                at: loginItemsDir,
                includingPropertiesForKeys: [.isDirectoryKey],
                options: [.skipsHiddenFiles]
            ) {
                for helperURL in helperApps where helperURL.pathExtension == "app" {
                    let normPath = helperURL.path.lowercased()
                    let label = "embedded.login:\(helperURL.deletingPathExtension().lastPathComponent)"
                    if existingPaths.contains(normPath) || existingLabels.contains(label.lowercased()) {
                        continue
                    }

                    let helperName = bundleDisplayName(for: helperURL) ?? "\(appName) Helper"
                    existingPaths.insert(normPath)
                    existingLabels.insert(label.lowercased())

                    results.append(
                        StartupItem(
                            label: label,
                            name: helperName,
                            path: helperURL.path,
                            type: .launchAgent,
                            isEnabled: true,
                            url: helperURL
                        )
                    )
                }
            }

            if let plists = try? fileManager.contentsOfDirectory(
                at: launchAgentsDir,
                includingPropertiesForKeys: [.isRegularFileKey],
                options: [.skipsHiddenFiles]
            ) {
                for plistURL in plists where plistURL.pathExtension == "plist" {
                    let normPath = plistURL.path.lowercased()
                    if existingPaths.contains(normPath) { continue }

                    if var item = makeLaunchItem(from: plistURL, type: .launchAgent) {
                        if existingLabels.contains(item.label.lowercased()) { continue }
                        if item.name == item.label {
                            item = StartupItem(
                                label: item.label,
                                name: "\(appName) (\(item.name))",
                                path: item.path,
                                type: item.type,
                                isEnabled: item.isEnabled,
                                url: item.url
                            )
                        }
                        existingPaths.insert(normPath)
                        existingLabels.insert(item.label.lowercased())
                        results.append(item)
                    }
                }
            }
        }

        return results
    }

    private func discoverApplications() -> [URL] {
        var found: [URL] = []
        let roots = [
            URL(fileURLWithPath: "/Applications"),
            fileManager.homeDirectoryForCurrentUser.appendingPathComponent("Applications")
        ]

        for root in roots {
            guard fileManager.fileExists(atPath: root.path),
                  let enumerator = fileManager.enumerator(
                    at: root,
                    includingPropertiesForKeys: [.isDirectoryKey],
                    options: [.skipsHiddenFiles, .skipsPackageDescendants]
                  ) else { continue }

            for case let url as URL in enumerator {
                if enumerator.level > 2 {
                    enumerator.skipDescendants()
                    continue
                }
                if url.pathExtension == "app" {
                    found.append(url)
                    enumerator.skipDescendants()
                }
            }
        }

        return found
    }

    private func bundleDisplayName(for bundleURL: URL) -> String? {
        let infoURL = bundleURL.appendingPathComponent("Contents/Info.plist")
        guard let dict = NSDictionary(contentsOf: infoURL) else { return nil }
        if let displayName = dict["CFBundleDisplayName"] as? String, !displayName.isEmpty {
            return displayName
        }
        if let name = dict["CFBundleName"] as? String, !name.isEmpty {
            return name
        }
        return nil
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
        let script = """
        tell application "System Events"
            set output to ""
            repeat with li in login items
                set liName to name of li
                set liPath to ""
                try
                    set liPath to POSIX path of (path of li as alias)
                on error
                    try
                        set liPath to POSIX path of (path of li)
                    end try
                end try
                set output to output & liName & "\\t" & liPath & "\\n"
            end repeat
            return output
        end tell
        """

        switch runAppleScriptWithError(script) {
        case .success(let raw):
            return raw
                .split(separator: "\n", omittingEmptySubsequences: true)
                .compactMap { line -> StartupItem? in
                    let parts = line.split(separator: "\t", omittingEmptySubsequences: false).map(String.init)
                    guard !parts.isEmpty else { return nil }
                    let name = parts[0].trimmingCharacters(in: .whitespacesAndNewlines)
                    guard !name.isEmpty else { return nil }

                    var path = parts.count > 1 ? parts[1].trimmingCharacters(in: .whitespacesAndNewlines) : ""
                    if path.isEmpty || !fileManager.fileExists(atPath: path) {
                        if let resolved = resolveApplicationPath(named: name) {
                            path = resolved
                        } else {
                            path = ""
                        }
                    }

                    let url = URL(fileURLWithPath: path)
                    return StartupItem(
                        label: "loginitem:\(name)",
                        name: name,
                        path: path,
                        type: .loginItem,
                        isEnabled: true,
                        url: url
                    )
                }
        case .failure(let errorText):
            lastError = errorText.localizedDescription
            return []
        }
    }

    private func resolveApplicationPath(named appName: String) -> String? {
        let cleanName = appName.hasSuffix(".app") ? appName : "\(appName).app"
        let searchRoots = [
            URL(fileURLWithPath: "/Applications"),
            fileManager.homeDirectoryForCurrentUser.appendingPathComponent("Applications")
        ]

        for root in searchRoots {
            let direct = root.appendingPathComponent(cleanName)
            if fileManager.fileExists(atPath: direct.path) {
                return direct.path
            }

            if let enumerator = fileManager.enumerator(
                at: root,
                includingPropertiesForKeys: [.isDirectoryKey],
                options: [.skipsHiddenFiles]
            ) {
                for case let url as URL in enumerator {
                    if url.lastPathComponent.caseInsensitiveCompare(cleanName) == .orderedSame {
                        return url.path
                    }
                    if enumerator.level > 2 {
                        enumerator.skipDescendants()
                    }
                }
            }
        }

        return nil
    }

    func addLoginItem(appURL: URL) async -> Bool {
        lastError = nil
        let escapedPath = appURL.path.replacingOccurrences(of: "\"", with: "\\\"")
        let script = """
        tell application "System Events"
            make login item at end with properties {path:"\(escapedPath)", hidden:false}
        end tell
        """

        switch runAppleScriptWithError(script) {
        case .success:
            try? await Task.sleep(nanoseconds: 250_000_000)
            await load()
            return true
        case .failure(let error):
            lastError = error.localizedDescription
            return false
        }
    }

    private func runAppleScriptWithError(_ source: String) -> Result<String, AppleScriptError> {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/osascript")
        process.arguments = ["-e", source]

        let outPipe = Pipe()
        let errPipe = Pipe()
        process.standardOutput = outPipe
        process.standardError = errPipe

        do {
            try process.run()
            process.waitUntilExit()
        } catch {
            return .failure(.message(error.localizedDescription))
        }

        let errData = errPipe.fileHandleForReading.readDataToEndOfFile()
        let errString = String(data: errData, encoding: .utf8)?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""

        if process.terminationStatus != 0 {
            return .failure(.message(errString.isEmpty ? "osascript exit code \(process.terminationStatus)" : errString))
        }

        let outData = outPipe.fileHandleForReading.readDataToEndOfFile()
        let outString = String(data: outData, encoding: .utf8)?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        return .success(outString)
    }

    func removeLoginItem(item: StartupItem) -> Bool {
        let escapedName = item.name.replacingOccurrences(of: "\"", with: "\\\"")
        let script = """
        tell application "System Events"
            delete login item "\(escapedName)"
        end tell
        """

        if runAppleScript(script) != nil {
            items.removeAll { $0.id == item.id }
            return true
        } else {
            lastError = LanguageManager.tr("startup.error.remove_item_format", item.name, "AppleScript error")
            return false
        }
    }

    private func runAppleScript(_ source: String) -> String? {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/osascript")
        process.arguments = ["-e", source]

        let outPipe = Pipe()
        let errPipe = Pipe()
        process.standardOutput = outPipe
        process.standardError = errPipe

        do {
            try process.run()
            process.waitUntilExit()
        } catch {
            return nil
        }

        guard process.terminationStatus == 0 else { return nil }
        let data = outPipe.fileHandleForReading.readDataToEndOfFile()
        return String(data: data, encoding: .utf8)?.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    func toggle(item: StartupItem) async -> Bool {
        lastError = nil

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
            lastError = LanguageManager.tr("startup.error.read_plist_format", plistURL.lastPathComponent)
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
            let privilegedOk = writePlistWithPrivileges(plist, to: plistURL)
            if !privilegedOk {
                if lastError == nil {
                    lastError = LanguageManager.tr("startup.error.write_plist_format", plistURL.path, error.localizedDescription)
                }
                return false
            }
        }

        applyLaunchctl(label: item.label, type: item.type, enable: newEnabled)

        if let index = items.firstIndex(where: { $0.id == item.id }) {
            items[index].isEnabled = newEnabled
        }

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
    
    private func writePlistWithPrivileges(_ plist: NSMutableDictionary, to destinationURL: URL) -> Bool {
        let tempURL = URL(fileURLWithPath: NSTemporaryDirectory())
            .appendingPathComponent("cleanmac_\(UUID().uuidString).plist")

        do {
            let data = try PropertyListSerialization.data(
                fromPropertyList: plist,
                format: .xml,
                options: 0
            )
            try data.write(to: tempURL, options: .atomic)
        } catch {
            lastError = LanguageManager.tr("startup.error.write_plist_format", destinationURL.path, error.localizedDescription)
            return false
        }

        defer {
            try? fileManager.removeItem(at: tempURL)
        }

        let escapedSrc = shellEscape(tempURL.path)
        let escapedDst = shellEscape(destinationURL.path)
        let command = "/bin/cp \(escapedSrc) \(escapedDst) && /bin/chmod 644 \(escapedDst)"

        switch runPrivilegedShellCommand(command) {
        case .success:
            return true
        case .failure(let err):
            lastError = err.localizedDescription
            return false
        }
    }

    private func applyLaunchctl(label: String, type: StartupItemType, enable: Bool) {
        let operation = enable ? "enable" : "disable"
        let domainTarget: String
        switch type {
        case .launchDaemon:
            domainTarget = "system/\(label)"
        case .launchAgent:
            domainTarget = "gui/\(getuid())/\(label)"
        case .loginItem:
            return
        }

        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/bin/launchctl")
        process.arguments = [operation, domainTarget]
        process.standardOutput = FileHandle.nullDevice
        process.standardError = FileHandle.nullDevice
        try? process.run()
    }

    func removeLaunchItem(item: StartupItem) async -> Bool {
        guard item.type == .launchAgent || item.type == .launchDaemon else { return false }
        lastError = nil
        let plistURL = item.url

        do {
            try fileManager.trashItem(at: plistURL, resultingItemURL: nil)
            items.removeAll { $0.id == item.id }
            return true
        } catch {
            let escapedPath = shellEscape(plistURL.path)
            let command = "/bin/rm -f \(escapedPath)"
            switch runPrivilegedShellCommand(command) {
            case .success:
                items.removeAll { $0.id == item.id }
                return true
            case .failure(let privError):
                lastError = LanguageManager.tr("startup.error.remove_item_format", plistURL.lastPathComponent, privError.localizedDescription)
                return false
            }
        }
    }
    
    private func runPrivilegedShellCommand(_ command: String) -> Result<String, AppleScriptError> {
        let escapedCmd = command
            .replacingOccurrences(of: "\\", with: "\\\\")
            .replacingOccurrences(of: "\"", with: "\\\"")

        let script = """
        do shell script "\(escapedCmd)" with administrator privileges
        """
        return runAppleScriptWithError(script)
    }

    private func shellEscape(_ value: String) -> String {
        "'" + value.replacingOccurrences(of: "'", with: "'\\''") + "'"
    }
}
