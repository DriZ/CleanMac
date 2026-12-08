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
        let ollamaDirPath = home.appendingPathComponent(".ollama", isDirectory: true).standardizedFileURL.path
        let isOllamaTarget = appName.lowercased().contains("ollama")
            || bundleIdentifier?.lowercased().contains("ollama") == true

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
            let isInsideOllamaRoot = dirURL.standardizedFileURL.path == ollamaDirPath
            if isInsideOllamaRoot && !isOllamaTarget {
                continue
            }

            let entries = listTopLevelEntries(in: dirURL, skipped: &skipped)
            for entryURL in entries {
                let normalizedPath = entryURL.standardizedFileURL.path
                guard !seenPaths.contains(normalizedPath) else { continue }
                guard isSafeToInspect(entryURL) else { continue }

                let matches = isInsideOllamaRoot
                    ? isOllamaTarget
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
                                isSelected: false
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
                includingPropertiesForKeys: [.isDirectoryKey, .isSymbolicLinkKey, .totalFileAllocatedSizeKey, .fileSizeKey],
                options: [.skipsHiddenFiles, .skipsSubdirectoryDescendants]
            )
        } catch {
            skipped.append(directory)
            return []
        }
    }

    private func directoryOrFileSize(at url: URL, skipped: inout [URL]) -> Int64 {
        let keys: Set<URLResourceKey> = [
            .isRegularFileKey,
            .isDirectoryKey,
            .isSymbolicLinkKey,
            .totalFileAllocatedSizeKey,
            .fileSizeKey
        ]

        guard let values = try? url.resourceValues(forKeys: keys) else {
            skipped.append(url)
            return 0
        }

        if values.isSymbolicLink == true {
            return Int64(values.totalFileAllocatedSize ?? values.fileSize ?? 0)
        }

        if values.isRegularFile == true {
            return Int64(values.totalFileAllocatedSize ?? values.fileSize ?? 0)
        }

        guard values.isDirectory == true,
              let enumerator = fileManager.enumerator(
                at: url,
                includingPropertiesForKeys: Array(keys),
                options: []
              ) else {
            skipped.append(url)
            return 0
        }

        var total: Int64 = 0
        for case let fileURL as URL in enumerator {
            guard let fileValues = try? fileURL.resourceValues(forKeys: keys) else {
                skipped.append(fileURL)
                continue
            }
            if fileValues.isSymbolicLink == true {
                enumerator.skipDescendants()
                continue
            }
            if fileValues.isRegularFile == true {
                total += Int64(fileValues.totalFileAllocatedSize ?? fileValues.fileSize ?? 0)
            }
        }

        return total
    }
}
