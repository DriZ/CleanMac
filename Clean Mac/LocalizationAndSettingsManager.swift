//
//  LocalizationAndSettingsManager.swift
//  Clean Mac
//
//  Created by driz on 05.12.2026.
//

import Foundation
import AppKit
import Combine

enum AppLanguage: String, CaseIterable, Identifiable {
    case system = "system"
    case en = "en"
    case ru = "ru"
    case uk = "uk"
    
    var id: String { rawValue }
    
    var displayName: String {
        switch self {
        case .system: return L10n.Settings.languageSystem // Можно тоже локализовать или оставить "System (Auto)"
        case .en: return "English"
        case .ru: return "Русский"
        case .uk: return "Українська"
        }
    }
    
    var resolvedCode: String {
        switch self {
        case .en: return "en"
        case .ru: return "ru"
        case .uk: return "uk"
        case .system:
            let preferred = Locale.preferredLanguages.first?.lowercased() ?? "en"
            if preferred.hasPrefix("ru") { return "ru" }
            if preferred.hasPrefix("uk") { return "uk" }
            return "en"
        }
    }
}

struct GitHubReleaseAsset: Decodable {
    let name: String
    let browserDownloadUrl: String
    
    enum CodingKeys: String, CodingKey {
        case name
        case browserDownloadUrl = "browser_download_url"
    }
}

struct GitHubReleaseInfo: Decodable {
    let tagName: String
    let name: String?
    let htmlUrl: String
    let body: String?
    let assets: [GitHubReleaseAsset]?
    
    enum CodingKeys: String, CodingKey {
        case tagName = "tag_name"
        case name
        case htmlUrl = "html_url"
        case body
        case assets
    }
}

@MainActor
final class AppSettingsManager: ObservableObject {
    private let githubOwner = "DriZ"
    private let githubRepo = "CleanMac"
    
    @Published var selectedLanguage: AppLanguage {
        didSet {
            UserDefaults.standard.set(selectedLanguage.rawValue, forKey: "app_selected_language")
        }
    }
    
    @Published var autoCheckUpdates: Bool {
        didSet {
            UserDefaults.standard.set(autoCheckUpdates, forKey: "app_auto_check_updates")
        }
    }
    
    @Published var isCheckingUpdates: Bool = false
    @Published var isInstallingUpdate: Bool = false
    @Published var updateStatusText: String = ""
    @Published var latestReleaseURL: URL?
    @Published var latestZipDownloadURL: URL?
    @Published var hasNewerVersion: Bool = false
    
    var currentVersionString: String {
        let version = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "1.0"
        let build = Bundle.main.infoDictionary?["CFBundleVersion"] as? String ?? "1"
        return "\(version) (\(build))"
    }
    
    init() {
        let savedLangRaw = UserDefaults.standard.string(forKey: "app_selected_language") ?? AppLanguage.system.rawValue
        self.selectedLanguage = AppLanguage(rawValue: savedLangRaw) ?? .system
        
        if UserDefaults.standard.object(forKey: "app_auto_check_updates") == nil {
            self.autoCheckUpdates = true
        } else {
            self.autoCheckUpdates = UserDefaults.standard.bool(forKey: "app_auto_check_updates")
        }
        
        if autoCheckUpdates {
            Task {
                await checkForUpdates(silent: true)
            }
        }
    }
    
    func checkForUpdates(silent: Bool = false) async {
        guard !githubOwner.contains("YOUR_GITHUB_USERNAME") else {
            if !silent {
                updateStatusText = L10n.Settings.updateConfigureRepo
            }
            return
        }
        
        isCheckingUpdates = true
        defer { isCheckingUpdates = false }
        
        let endpoint = "https://api.github.com/repos/\(githubOwner)/\(githubRepo)/releases/latest"
        guard let url = URL(string: endpoint) else { return }
        
        var request = URLRequest(url: url)
        request.setValue("application/vnd.github+json", forHTTPHeaderField: "Accept")
        
        do {
            let (data, response) = try await URLSession.shared.data(for: request)
            guard let http = response as? HTTPURLResponse, http.statusCode == 200 else {
                hasNewerVersion = false
                latestZipDownloadURL = nil
                if !silent {
                    updateStatusText = L10n.Settings.updateNoReleases
                }
                return
            }
            
            let release = try JSONDecoder().decode(GitHubReleaseInfo.self, from: data)
            let remoteVersion = release.tagName.trimmingCharacters(in: CharacterSet(charactersIn: "vV "))
            let localVersion = (Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "1.0")
                .trimmingCharacters(in: CharacterSet(charactersIn: "vV "))
            
            latestReleaseURL = URL(string: release.htmlUrl)
            
            let zipAsset = release.assets?.first(where: { $0.name.lowercased().hasSuffix(".zip") })
            latestZipDownloadURL = zipAsset.flatMap { URL(string: $0.browserDownloadUrl) }
            
            if remoteVersion.compare(localVersion, options: .numeric) == .orderedDescending {
                hasNewerVersion = true
                updateStatusText = "\(L10n.Settings.updateAvailable): v\(remoteVersion)"
            } else {
                hasNewerVersion = false
                if !silent {
                    updateStatusText = L10n.Settings.updateUpToDate
                }
            }
        } catch {
            hasNewerVersion = false
            if !silent {
                updateStatusText = L10n.Settings.updateError
            }
        }
    }
    
    func downloadAndInstallUpdate() async {
        guard let zipURL = latestZipDownloadURL else {
            if let releaseURL = latestReleaseURL {
                NSWorkspace.shared.open(releaseURL)
            }
            return
        }
        
        let currentAppURL = Bundle.main.bundleURL.standardizedFileURL
        guard currentAppURL.pathExtension == "app" else {
            updateStatusText = L10n.Settings.updateInvalidBundle
            return
        }
        
        isInstallingUpdate = true
        updateStatusText = L10n.Settings.updateDownloading
        
        do {
            let (downloadedTempURL, response) = try await URLSession.shared.download(from: zipURL)
            if let http = response as? HTTPURLResponse, !(200...299).contains(http.statusCode) {
                throw NSError(domain: "CleanMac.Updater", code: http.statusCode, userInfo: [NSLocalizedDescriptionKey: "HTTP \(http.statusCode)"])
            }
            
            updateStatusText = L10n.Settings.updateExtracting
            
            let fm = FileManager.default
            let workDir = fm.temporaryDirectory.appendingPathComponent("CleanMacUpdate_\(UUID().uuidString)")
            let archiveFile = workDir.appendingPathComponent("release.zip")
            let extractDir = workDir.appendingPathComponent("extracted")
            
            try fm.createDirectory(at: extractDir, withIntermediateDirectories: true)
            try fm.moveItem(at: downloadedTempURL, to: archiveFile)
            
            let ditto = Process()
            ditto.executableURL = URL(fileURLWithPath: "/usr/bin/ditto")
            ditto.arguments = ["-x", "-k", archiveFile.path, extractDir.path]
            try ditto.run()
            ditto.waitUntilExit()
            guard ditto.terminationStatus == 0 else {
                throw NSError(domain: "CleanMac.Updater", code: -10, userInfo: [NSLocalizedDescriptionKey: "ditto failed"])
            }
            
            guard let extractedAppURL = findFirstAppBundle(in: extractDir) else {
                throw NSError(domain: "CleanMac.Updater", code: -11, userInfo: [NSLocalizedDescriptionKey: "No .app found in archive"])
            }
            
            let xattr = Process()
            xattr.executableURL = URL(fileURLWithPath: "/usr/bin/xattr")
            xattr.arguments = ["-cr", extractedAppURL.path]
            try? xattr.run()
            xattr.waitUntilExit()
            
            let codesign = Process()
            codesign.executableURL = URL(fileURLWithPath: "/usr/bin/codesign")
            codesign.arguments = ["-s", "-", "--deep", "--force", extractedAppURL.path]
            try? codesign.run()
            codesign.waitUntilExit()
            
            updateStatusText = L10n.Settings.updateInstalling
            
            try launchReplacementScript(
                sourceAppPath: extractedAppURL.path,
                targetAppPath: currentAppURL.path,
                workDirPath: workDir.path,
                parentPID: ProcessInfo.processInfo.processIdentifier
            )
            
            NSApplication.shared.terminate(nil)
        } catch {
            isInstallingUpdate = false
            updateStatusText = "\(L10n.Settings.updateInstallFailed): \(error.localizedDescription)"
        }
    }
    
    private func findFirstAppBundle(in directory: URL) -> URL? {
        let fm = FileManager.default
        if let topItems = try? fm.contentsOfDirectory(at: directory, includingPropertiesForKeys: [.isDirectoryKey], options: [.skipsHiddenFiles]) {
            if let directApp = topItems.first(where: { $0.pathExtension == "app" }) {
                return directApp
            }
            for item in topItems {
                var isDir: ObjCBool = false
                if fm.fileExists(atPath: item.path, isDirectory: &isDir), isDir.boolValue {
                    if let nested = try? fm.contentsOfDirectory(at: item, includingPropertiesForKeys: nil, options: [.skipsHiddenFiles]),
                       let nestedApp = nested.first(where: { $0.pathExtension == "app" }) {
                        return nestedApp
                    }
                }
            }
        }
        return nil
    }
    
    private func launchReplacementScript(
        sourceAppPath: String,
        targetAppPath: String,
        workDirPath: String,
        parentPID: Int32
    ) throws {
        let targetParentDir = URL(fileURLWithPath: targetAppPath).deletingLastPathComponent().path
        let needsAdmin = !FileManager.default.isWritableFile(atPath: targetParentDir) || !FileManager.default.isWritableFile(atPath: targetAppPath)
        
        func escapeShell(_ s: String) -> String {
            "'" + s.replacingOccurrences(of: "'", with: "'\\''") + "'"
        }
        
        let srcEsc = escapeShell(sourceAppPath)
        let dstEsc = escapeShell(targetAppPath)
        let tmpEsc = escapeShell(workDirPath)
        
        let replaceCommand: String
        if needsAdmin {
            let innerCmd = "rm -rf \(dstEsc) && ditto \(srcEsc) \(dstEsc) && xattr -cr \(dstEsc)"
            let escapedAppleScript = innerCmd
                .replacingOccurrences(of: "\\", with: "\\\\")
                .replacingOccurrences(of: "\"", with: "\\\"")
            replaceCommand = "osascript -e 'do shell script \"\(escapedAppleScript)\" with administrator privileges'"
        } else {
            replaceCommand = "rm -rf \(dstEsc) && ditto \(srcEsc) \(dstEsc) && xattr -cr \(dstEsc)"
        }
        
        let script = """
        while kill -0 \(parentPID) 2>/dev/null; do
            sleep 0.2
        done
        \(replaceCommand)
        open -n \(dstEsc)
        rm -rf \(tmpEsc)
        """
        
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/bin/sh")
        process.arguments = ["-c", script]
        process.standardOutput = FileHandle.nullDevice
        process.standardError = FileHandle.nullDevice
        try process.run()
    }
}