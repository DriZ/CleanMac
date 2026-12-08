//
//  CleanupViewModel.swift
//  Clean Mac
//
//  Created by driz on 06.12.2026.
//

import Foundation
import Combine

@MainActor
final class CleanupViewModel: ObservableObject {
    private let scanner = CleanupScanner()
    private let executor = CleanupExecutor()

    @Published var items: [CleanupItem] = []
    @Published var skippedURLs: [URL] = []
    @Published var isScanning = false
    @Published var isCleaning = false
    @Published var lastReportMessage: String?

    var totalBytes: Int64 {
        items.reduce(0) { $0 + $1.sizeBytes }
    }

    var selectedBytes: Int64 {
        items.filter(\.isSelected).reduce(0) { $0 + $1.sizeBytes }
    }

    var hasSelectedItems: Bool {
        items.contains(where: \.isSelected)
    }

    func scan() async {
        guard !isScanning, !isCleaning else { return }
        isScanning = true
        lastReportMessage = nil
        defer { isScanning = false }

        let report = await scanner.scanSystemCleanup()
        items = report.items
        skippedURLs = report.skippedProtectedURLs
    }

    func scanAppLeftovers(appName: String, bundleIdentifier: String?) async {
        guard !isScanning, !isCleaning else { return }
        isScanning = true
        lastReportMessage = nil
        defer { isScanning = false }

        let report = await scanner.findAppLeftovers(
            appName: appName,
            bundleIdentifier: bundleIdentifier
        )
        items = report.items
        skippedURLs = report.skippedProtectedURLs
    }

    func toggleSelection(for itemID: UUID) {
        guard let index = items.firstIndex(where: { $0.id == itemID }) else { return }
        items[index].isSelected.toggle()
    }

    func selectAllSafe() {
        for index in items.indices {
            items[index].isSelected = (items[index].safety == .safe)
        }
    }

    func deselectAll() {
        for index in items.indices {
            items[index].isSelected = false
        }
    }

    func cleanSelected() async {
        guard !isCleaning, !isScanning, hasSelectedItems else { return }
        isCleaning = true
        defer { isCleaning = false }

        let deletionReport = await executor.moveToTrash(items: items)
        let trashedIDs = Set(deletionReport.trashedItems.map(\.id))
        items.removeAll { trashedIDs.contains($0.id) }

        let freedText = Self.formatBytes(deletionReport.freedBytes)
        if deletionReport.failedItems.isEmpty {
            lastReportMessage = "Перемещено в Корзину: \(deletionReport.trashedItems.count) элементов (освобождено \(freedText))."
        } else {
            lastReportMessage = "Удалено: \(deletionReport.trashedItems.count) (\(freedText)), ошибок доступа: \(deletionReport.failedItems.count)."
        }
    }

    nonisolated static func formatBytes(_ bytes: Int64) -> String {
        if bytes <= 0 {
            return "0 Б"
        }
        let formatter = ByteCountFormatter()
        formatter.allowedUnits = [.useKB, .useMB, .useGB]
        formatter.countStyle = .file
        return formatter.string(fromByteCount: bytes)
    }
}
