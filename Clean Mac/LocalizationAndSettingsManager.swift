//
//  LocalizationAndSettingsManager.swift
//  Clean Mac
//
//  Created by driz on 05.12.2026.
//

import Foundation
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

struct GitHubReleaseInfo: Decodable {
    let tagName: String
    let name: String?
    let htmlUrl: String
    let body: String?
    
    enum CodingKeys: String, CodingKey {
        case tagName = "tag_name"
        case name
        case htmlUrl = "html_url"
        case body
    }
}

@MainActor
final class AppSettingsManager: ObservableObject {
    // ЗАМЕНИ НА СВОИ ДАННЫЕ GITHUB
    private let githubOwner = "YOUR_GITHUB_USERNAME"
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
    @Published var updateStatusText: String = ""
    @Published var latestReleaseURL: URL?
    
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
            
            if remoteVersion.compare(localVersion, options: .numeric) == .orderedDescending {
                updateStatusText = "\(localized("update_available")): v\(remoteVersion)"
            } else if !silent {
                updateStatusText = localized("update_up_to_date")
            }
        } catch {
            if !silent {
                updateStatusText = localized("update_error")
            }
        }
    }
    
    private static let translations: [String: [String: String]] = [
        "en": [
            "settings_title": "Settings",
            "language_label": "Language",
            "version_label": "Version",
            "auto_update_label": "Check for updates automatically",
            "check_updates_btn": "Check for Updates",
            "open_release_btn": "Open on GitHub",
            "update_up_to_date": "You are on the latest version",
            "update_available": "New version available",
            "update_no_releases": "No published releases found",
            "update_error": "Failed to check updates",
            "update_configure_repo": "Set your GitHub username in AppSettingsManager",
            "settings_subtitle": "Customize language and update preferences",
            "language_section_title": "Interface",
            "language_subtitle": "Defaults to system language",
            "updates_section_title": "Application & Updates",
            "auto_update_subtitle": "Check GitHub Releases when the app starts",
        ],
        "ru": [
            "settings_title": "Настройки",
            "language_label": "Язык",
            "version_label": "Версия",
            "auto_update_label": "Автоматически проверять обновления",
            "check_updates_btn": "Проверить обновления",
            "open_release_btn": "Открыть на GitHub",
            "update_up_to_date": "Установлена актуальная версия",
            "update_available": "Доступна новая версия",
            "update_no_releases": "Опубликованные релизы не найдены",
            "update_error": "Не удалось проверить обновления",
            "update_configure_repo": "Укажите свой GitHub логин в AppSettingsManager",
            "settings_subtitle": "Параметры интерфейса и проверки обновлений",
            "language_section_title": "Интерфейс",
            "language_subtitle": "По умолчанию берется язык системы",
            "updates_section_title": "Приложение и обновления",
            "auto_update_subtitle": "Проверять новые релизы на GitHub при запуске",
        ],
        "uk": [
            "settings_title": "Налаштування",
            "language_label": "Мова",
            "version_label": "Версія",
            "auto_update_label": "Автоматично перевіряти оновлення",
            "check_updates_btn": "Перевірити оновлення",
            "open_release_btn": "Відкрити на GitHub",
            "update_up_to_date": "Встановлено актуальну версію",
            "update_available": "Доступна нова версія",
            "update_no_releases": "Опубліковані релізи не знайдено",
            "update_error": "Не вдалося перевірити оновлення",
            "update_configure_repo": "Вкажіть свій GitHub логін у AppSettingsManager",
            "settings_subtitle": "Параметри інтерфейсу та перевірки оновлень",
            "language_section_title": "Інтерфейс",
            "language_subtitle": "За замовчуванням береться мова системи",
            "updates_section_title": "Програма та оновлення",
            "auto_update_subtitle": "Перевіряти нові релізи на GitHub під час запуску",
        ]
    ]
}
