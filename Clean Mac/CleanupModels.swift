//
//  CleanupModels.swift
//  Clean Mac
//
//  Created by driz on 06.12.2026.
//

import Foundation

enum CleanupKind: String, CaseIterable, Identifiable, Sendable {
    case userCaches = "User Caches"
    case userLogs = "User Logs"
    case systemLogs = "System Logs"
    case savedState = "Saved Application State"
    case appResidue = "App Leftovers"

    var id: String { rawValue }
}

enum SafetyLevel: String, Sendable {
    case safe
    case review
}

nonisolated struct CleanupItem: Identifiable, Hashable, Sendable {
    let id: UUID
    let url: URL
    let name: String
    let kind: CleanupKind
    let sizeBytes: Int64
    let safety: SafetyLevel
    let relatedAppName: String?
    var isSelected: Bool

    init(
        id: UUID = UUID(),
        url: URL,
        name: String? = nil,
        kind: CleanupKind,
        sizeBytes: Int64,
        safety: SafetyLevel = .safe,
        relatedAppName: String? = nil,
        isSelected: Bool = true
    ) {
        self.id = id
        self.url = url
        self.name = name ?? url.lastPathComponent
        self.kind = kind
        self.sizeBytes = sizeBytes
        self.safety = safety
        self.relatedAppName = relatedAppName
        self.isSelected = isSelected
    }
}

nonisolated struct CleanupScanReport: Sendable {
    let items: [CleanupItem]
    let skippedProtectedURLs: [URL]

    var totalBytes: Int64 {
        items.reduce(0) { $0 + $1.sizeBytes }
    }

    var selectedBytes: Int64 {
        items.filter(\.isSelected).reduce(0) { $0 + $1.sizeBytes }
    }
}
