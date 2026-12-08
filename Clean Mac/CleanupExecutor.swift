//
//  CleanupExecutor.swift
//  Clean Mac
//
//  Created by driz on 06.12.2026.
//

import Foundation

nonisolated struct CleanupDeletionError: Identifiable, Sendable {
    let id = UUID()
    let item: CleanupItem
    let message: String
}

nonisolated struct CleanupDeletionReport: Sendable {
    let trashedItems: [CleanupItem]
    let failedItems: [CleanupDeletionError]
    let freedBytes: Int64
}

actor CleanupExecutor {
    private let fileManager = FileManager.default

    func moveToTrash(items: [CleanupItem]) async -> CleanupDeletionReport {
        var trashed: [CleanupItem] = []
        var failed: [CleanupDeletionError] = []
        var freed: Int64 = 0

        for item in items where item.isSelected {
            var isDir: ObjCBool = false
            guard fileManager.fileExists(atPath: item.url.path, isDirectory: &isDir) else {
                continue
            }

            do {
                var resultingURL: NSURL?
                try fileManager.trashItem(at: item.url, resultingItemURL: &resultingURL)
                trashed.append(item)
                freed += item.sizeBytes
            } catch {
                failed.append(
                    CleanupDeletionError(
                        item: item,
                        message: error.localizedDescription
                    )
                )
            }
        }

        return CleanupDeletionReport(
            trashedItems: trashed,
            failedItems: failed,
            freedBytes: freed
        )
    }
}
