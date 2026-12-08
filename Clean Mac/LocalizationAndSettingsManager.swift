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
        case .system: return "System (Auto)"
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
    // ЗАМЕНИ НА СВОИ ДАННЫЕ GITHUB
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
    
    func localized(_ key: String) -> String {
        let lang = selectedLanguage.resolvedCode
        return Self.translations[lang]?[key] ?? Self.translations["en"]?[key] ?? key
    }
    
    func checkForUpdates(silent: Bool = false) async {
        guard !githubOwner.contains("YOUR_GITHUB_USERNAME") else {
            if !silent {
                updateStatusText = localized("update_configure_repo")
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
                    updateStatusText = localized("update_no_releases")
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
                updateStatusText = "\(localized("update_available")): v\(remoteVersion)"
            } else {
                hasNewerVersion = false
                if !silent {
                    updateStatusText = localized("update_up_to_date")
                }
            }
        } catch {
            hasNewerVersion = false
            if !silent {
                updateStatusText = localized("update_error")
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
            updateStatusText = localized("update_invalid_bundle")
            return
        }
        
        isInstallingUpdate = true
        updateStatusText = localized("update_downloading")
        
        do {
            let (downloadedTempURL, response) = try await URLSession.shared.download(from: zipURL)
            if let http = response as? HTTPURLResponse, !(200...299).contains(http.statusCode) {
                throw NSError(domain: "CleanMac.Updater", code: http.statusCode, userInfo: [NSLocalizedDescriptionKey: "HTTP \(http.statusCode)"])
            }
            
            updateStatusText = localized("update_extracting")
            
            let fm = FileManager.default
            let workDir = fm.temporaryDirectory.appendingPathComponent("CleanMacUpdate_\(UUID().uuidString)")
            let archiveFile = workDir.appendingPathComponent("release.zip")
            let extractDir = workDir.appendingPathComponent("extracted")
            
            try fm.createDirectory(at: extractDir, withIntermediateDirectories: true)
            try fm.moveItem(at: downloadedTempURL, to: archiveFile)
            
            // Распаковываем .zip через ditto
            let ditto = Process()
            ditto.executableURL = URL(fileURLWithPath: "/usr/bin/ditto")
            ditto.arguments = ["-x", "-k", archiveFile.path, extractDir.path]
            try ditto.run()
            ditto.waitUntilExit()
            guard ditto.terminationStatus == 0 else {
                throw NSError(domain: "CleanMac.Updater", code: -10, userInfo: [NSLocalizedDescriptionKey: "ditto failed"])
            }
            
            // Ищем распакованный .app внутри extractDir
            guard let extractedAppURL = findFirstAppBundle(in: extractDir) else {
                throw NSError(domain: "CleanMac.Updater", code: -11, userInfo: [NSLocalizedDescriptionKey: "No .app found in archive"])
            }
            
            // Снимаем карантин и ставим ad-hoc подпись, чтобы macOS не блокировал запуск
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
            
            updateStatusText = localized("update_installing")
            
            try launchReplacementScript(
                sourceAppPath: extractedAppURL.path,
                targetAppPath: currentAppURL.path,
                workDirPath: workDir.path,
                parentPID: ProcessInfo.processInfo.processIdentifier
            )
            
            // Завершаем текущее приложение, чтобы скрипт мог заменить бандл и открыть новый
            NSApplication.shared.terminate(nil)
        } catch {
            isInstallingUpdate = false
            updateStatusText = "\(localized("update_install_failed")): \(error.localizedDescription)"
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
            // Запрашиваем права администратора для замены защищенного бандла (например в /Applications)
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
    
    private static let translations: [String: [String: String]] = [
        "en": [
            "settings_title": "Settings",
            "settings_subtitle": "Customize language and update preferences",
            "language_section_title": "Interface",
            "language_label": "Language",
            "language_subtitle": "Defaults to system language (English fallback)",
            "updates_section_title": "Application & Updates",
            "version_label": "Version",
            "auto_update_label": "Check for updates automatically",
            "auto_update_subtitle": "Check GitHub Releases when the app starts",
            "check_updates_btn": "Check for Updates",
            "install_update_btn": "Install Update",
            "open_release_btn": "Open on GitHub",
            "update_up_to_date": "You are on the latest version",
            "update_available": "New version available",
            "update_no_releases": "No published releases found",
            "update_error": "Failed to check updates",
            "update_configure_repo": "Set your GitHub username in AppSettingsManager",
            "update_downloading": "Downloading update archive...",
            "update_extracting": "Extracting application...",
            "update_installing": "Installing update and restarting...",
            "update_invalid_bundle": "Cannot update from non-.app bundle",
            "update_install_failed": "Update failed",
            "startup_title": "Startup",
            "startup_subtitle": "Manage items that launch at login",
            "startup_empty_title": "No startup items found",
            "startup_empty_description": "No LaunchAgent, LaunchDaemon or login items detected.",
            "startup_scanning": "Scanning...",
            "startup_scanning_description": "Reading LaunchAgents, LaunchDaemons and login items...",
            "startup_total": "Total: %d",
            "startup_refresh": "Refresh",
            "startup_list_updated": "List updated",
            "startup_status_changed": "Status changed: %@",
            "startup_removed_from_login": "Removed from login: %@",
            "startup_removed": "Removed: %@",
            "startup_failed_to_read": "Failed to read item",
            "startup_no_write_permission": "No write permission for %@",
            "startup_failed_to_delete": "Failed to delete %@",
            "startup_failed_to_open_login_items": "Failed to open login items list"
        ],
        "ru": [
            "settings_title": "Настройки",
            "settings_subtitle": "Параметры интерфейса и проверки обновлений",
            "language_section_title": "Интерфейс",
            "language_label": "Язык",
            "language_subtitle": "По умолчанию берется язык системы (иначе английский)",
            "updates_section_title": "Приложение и обновления",
            "version_label": "Версия",
            "auto_update_label": "Автоматически проверять обновления",
            "auto_update_subtitle": "Проверять новые релизы на GitHub при запуске",
            "check_updates_btn": "Проверить обновления",
            "install_update_btn": "Установить обновление",
            "open_release_btn": "Открыть на GitHub",
            "update_up_to_date": "Установлена актуальная версия",
            "update_available": "Доступна новая версия",
            "update_no_releases": "Опубликованные релизы не найдены",
            "update_error": "Не удалось проверить обновления",
            "update_configure_repo": "Укажите свой GitHub логин в AppSettingsManager",
            "update_downloading": "Скачиваю архив обновления...",
            "update_extracting": "Распаковываю приложение...",
            "update_installing": "Устанавливаю и перезапускаю...",
            "update_invalid_bundle": "Обновление возможно только из .app бандла",
            "update_install_failed": "Ошибка обновления",
            "startup_title": "Автозагрузка",
            "startup_subtitle": "Управление элементами, которые запускаются при входе в систему",
            "startup_empty_title": "Элементы автозагрузки не найдены",
            "startup_empty_description": "Не обнаружено LaunchAgent, LaunchDaemon или записей входа в систему.",
            "startup_scanning": "Сканирование...",
            "startup_scanning_description": "Чтение LaunchAgents, LaunchDaemons и элементов входа...",
            "startup_total": "Всего: %d",
            "startup_refresh": "Обновить",
            "startup_list_updated": "Список обновлён",
            "startup_status_changed": "Статус изменён: %@",
            "startup_removed_from_login": "Удалено из входа: %@",
            "startup_removed": "Удалён: %@",
            "startup_failed_to_read": "Не удалось прочитать элемент",
            "startup_no_write_permission": "Нет прав для записи в %@",
            "startup_failed_to_delete": "Не удалось удалить %@",
            "startup_failed_to_open_login_items": "Не удалось открыть список элементов входа"
        ],
        "uk": [
            "settings_title": "Налаштування",
            "settings_subtitle": "Параметри інтерфейсу та перевірки оновлень",
            "language_section_title": "Інтерфейс",
            "language_label": "Мова",
            "language_subtitle": "За замовчуванням береться мова системи (інакше англійська)",
            "updates_section_title": "Програма та оновлення",
            "version_label": "Версія",
            "auto_update_label": "Автоматично перевіряти оновлення",
            "auto_update_subtitle": "Перевіряти нові релізи на GitHub під час запуску",
            "check_updates_btn": "Перевірити оновлення",
            "install_update_btn": "Встановити оновлення",
            "open_release_btn": "Відкрити на GitHub",
            "update_up_to_date": "Встановлено актуальну версію",
            "update_available": "Доступна нова версія",
            "update_no_releases": "Опубліковані релізи не знайдено",
            "update_error": "Не вдалося перевірити оновлення",
            "update_configure_repo": "Вкажіть свій GitHub логін у AppSettingsManager",
            "update_downloading": "Завантажую архів оновлення...",
            "update_extracting": "Розпаковую програму...",
            "update_installing": "Встановлюю та перезапускаю...",
            "update_invalid_bundle": "Оновлення можливе лише з .app бандла",
            "update_install_failed": "Помилка оновлення",
            "startup_title": "Автозавантаження",
            "startup_subtitle": "Керування елементами, які запускаються під час входу в систему",
            "startup_empty_title": "Елементи автозавантаження не знайдено",
            "startup_empty_description": "Не виявлено LaunchAgent, LaunchDaemon або записів входу в систему.",
            "startup_scanning": "Сканування...",
            "startup_scanning_description": "Читання LaunchAgents, LaunchDaemons і елементів входу...",
            "startup_total": "Усього: %d",
            "startup_refresh": "Оновити",
            "startup_list_updated": "Список оновлено",
            "startup_status_changed": "Статус змінено: %@",
            "startup_removed_from_login": "Видалено з входу: %@",
            "startup_removed": "Видалено: %@",
            "startup_failed_to_read": "Не вдалося прочитати елемент",
            "startup_no_write_permission": "Немає прав на запис у %@",
            "startup_failed_to_delete": "Не вдалося видалити %@",
            "startup_failed_to_open_login_items": "Не вдалося відкрити список елементів входу"
        ]
    ]
}
