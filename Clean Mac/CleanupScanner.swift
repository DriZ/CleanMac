//
//  CleanupScanner.swift
//  Clean Mac
//
//  Created by driz on 06.12.2026.
//

import Foundation

actor CleanupScanner {
    private let fileManager = FileManager.default

    // Критичные пути, в которые сканер не должен заходить для удаления
    private let protectedRoots: [String] = [
        "/",
        "/System",
        "/usr",
        "/bin",
        "/sbin",
        "/private/var/db",
        "/private/var/vm",
        "/private/etc",
        NSHomeDirectory()
    ]

    func scanSystemCleanup() async -> CleanupScanReport {
        var collected: [CleanupItem] = []
        var skipped: [URL] = []

        let home = URL(fileURLWithPath: NSHomeDirectory(), isDirectory: true)

        let targets: [(URL, CleanupKind, SafetyLevel)] = [
            (home.appendingPathComponent("Library/Caches", isDirectory: true), .userCaches, .safe),
            (home.appendingPathComponent("Library/Logs", isDirectory: true), .userLogs, .safe),
            (home.appendingPathComponent("Library/Saved Application State", isDirectory: true), .savedState, .safe),
            (URL(fileURLWithPath: "/Library/Logs", isDirectory: true), .systemLogs, .review)
        ]

        for (dirURL, kind, safety) in targets {
            let entries = listTopLevelEntries(in: dirURL, skipped: &skipped)
            for entryURL in entries {
                guard isSafeToInspect(entryURL) else { continue }
                let size = directoryOrFileSize(at: entryURL, skipped: &skipped)
                if size > 0 {
                    collected.append(
                        CleanupItem(
                            url: entryURL,
                            kind: kind,
                            sizeBytes: size,
                            safety: safety,
                            isSelected: safety == .safe
                        )
                    )
                }
            }
        }

        collected.sort { $0.sizeBytes > $1.sizeBytes }
        return CleanupScanReport(items: collected, skippedProtectedURLs: skipped)
    }

    func findAppLeftovers(appName: String, bundleIdentifier: String?) async -> CleanupScanReport {
        var collected: [CleanupItem] = []
        var skipped: [URL] = []
        var seenPaths = Set<String>()

        let tokens = buildMatchTokens(appName: appName, bundleIdentifier: bundleIdentifier)
        guard !tokens.isEmpty else {
            return CleanupScanReport(items: [], skippedProtectedURLs: [])
        }

        let home = URL(fileURLWithPath: NSHomeDirectory(), isDirectory: true)
        let searchDirectories: [URL] = [
            home.appendingPathComponent("Library/Application Support", isDirectory: true),
            home.appendingPathComponent("Library/Caches", isDirectory: true),
            home.appendingPathComponent("Library/Preferences", isDirectory: true),
            home.appendingPathComponent("Library/Saved Application State", isDirectory: true),
            home.appendingPathComponent("Library/Containers", isDirectory: true),
            home.appendingPathComponent("Library/Group Containers", isDirectory: true),
            home.appendingPathComponent(".cache", isDirectory: true),
            home.appendingPathComponent(".ollama", isDirectory: true)
        ]

        for dirURL in searchDirectories {
            let entries = listTopLevelEntries(in: dirURL, skipped: &skipped)
            for entryURL in entries {
                let normalizedPath = entryURL.standardizedFileURL.path
                guard !seenPaths.contains(normalizedPath) else { continue }
                guard isSafeToInspect(entryURL) else { continue }

                // Если это специальная директория вроде ~/.ollama, берем содержимое, а не всю папку целиком без разбора
                let isKnownModelRoot = normalizedPath == home.appendingPathComponent(".ollama").path
                let matches = isKnownModelRoot
                    ? tokens.contains("ollama")
                    : matchesTokens(candidateName: entryURL.lastPathComponent, tokens: tokens)

                if matches {
                    seenPaths.insert(normalizedPath)
                    let size = directoryOrFileSize(at: entryURL, skipped: &skipped)
                    if size > 0 {
                        collected.append(
                            CleanupItem(
                                url: entryURL,
                                kind: .appResidue,
                                sizeBytes: size,
                                safety: .review,
                                relatedAppName: appName,
                                isSelected: false // остаточные файлы лучше помечать на проверку пользователем
                            )
                        )
                    }
                }
            }
        }

        collected.sort { $0.sizeBytes > $1.sizeBytes }
        return CleanupScanReport(items: collected, skippedProtectedURLs: skipped)
    }

    // MARK: - Helpers

    private func buildMatchTokens(appName: String, bundleIdentifier: String?) -> Set<String> {
        var result = Set<String>()

        let cleanName = appName
            .replacingOccurrences(of: ".app", with: "", options: .caseInsensitive)
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .lowercased()

        // Короткие слова вроде "app" или "ai" отсекаем, чтобы не цеплять лишнее
        if cleanName.count >= 3 {
            result.insert(cleanName)
            result.insert(cleanName.replacingOccurrences(of: " ", with: ""))
            result.insert(cleanName.replacingOccurrences(of: " ", with: "-"))
            result.insert(cleanName.replacingOccurrences(of: " ", with: "_"))
        }

        if let bundleId = bundleIdentifier?.lowercased(), !bundleId.isEmpty {
            result.insert(bundleId)
            let parts = bundleId.split(separator: ".").map(String.init)
            if let last = parts.last, last.count >= 3 {
                result.insert(last)
            }
        }

        return result
    }

    private func matchesTokens(candidateName: String, tokens: Set<String>) -> Bool {
        let lowerCandidate = candidateName.lowercased()
        if tokens.contains(lowerCandidate) {
            return true
        }

        // Разбиваем имя файла/папки по разделителям (. - _ пробел) на отдельные сегменты
        let parts = lowerCandidate.components(separatedBy: CharacterSet(charactersIn: ".-_ "))
            .filter { $0.count >= 3 }

        for token in tokens {
            if lowerCandidate == token { return true }
            if lowerCandidate.hasPrefix(token + ".") || lowerCandidate.hasPrefix(token + "-") || lowerCandidate.hasPrefix(token + "_") {
                return true
            }
            if parts.contains(token) {
                return true
            }
        }

        return false
    }

    private func isSafeToInspect(_ url: URL) -> Bool {
        let path = url.standardizedFileURL.path
        for protected in protectedRoots {
            if path == protected {
                return false
            }
        }
        return true
    }

    private func listTopLevelEntries(in directory: URL, skipped: inout [URL]) -> [URL] {
        var isDir: ObjCBool = false
        guard fileManager.fileExists(atPath: directory.path, isDirectory: &isDir), isDir.boolValue else {
            return []
        }

        do {
            return try fileManager.contentsOfDirectory(
                at: directory,
                includingPropertiesForKeys: [.isDirectoryKey, .totalFileAllocatedSizeKey, .fileSizeKey],
                options: [.skipsSubdirectoryDescendants]
            )
        } catch {
            skipped.append(directory)
            return []
        }
    }

    private func directoryOrFileSize(at url: URL, skipped: inout [URL]) -> Int64 {
        var isDir: ObjCBool = false
        guard fileManager.fileExists(atPath: url.path, isDirectory: &isDir) else {
            return 0
        }

        if !isDir.boolValue {
            return singleFileSize(at: url, skipped: &skipped)
        }

        var total: Int64 = 0
        guard let enumerator = fileManager.enumerator(
            at: url,
            includingPropertiesForKeys: [.isRegularFileKey, .totalFileAllocatedSizeKey, .fileSizeKey],
            options: []
        ) else {
            skipped.append(url)
            return 0
        }

        for case let fileURL as URL in enumerator {
            total += singleFileSize(at: fileURL, skipped: &skipped)
        }

        return total
    }

    private func singleFileSize(at url: URL, skipped: inout [URL]) -> Int64 {
        do {
            let values = try url.resourceValues(forKeys: [.isRegularFileKey, .totalFileAllocatedSizeKey, .fileSizeKey])
            guard values.isRegularFile == true else { return 0 }
            if let allocated = values.totalFileAllocatedSize {
                return Int64(allocated)
            }
            if let size = values.fileSize {
                return Int64(size)
            }
            return 0
        } catch {
            skipped.append(url)
            return 0
        }
    }
}
