//
//  CleanupView.swift
//  Clean Mac
//
//  Created by driz on 06.12.2026.
//

import SwiftUI

struct CleanupView: View {
    @ObservedObject var viewModel: CleanupViewModel
    @State private var showReviewConfirmation = false
    @State private var collapsedKinds: Set<String> = []

    private struct CleanupGroup: Identifiable {
        let id: String
        let title: String
        let items: [CleanupItem]
        let totalBytes: Int64
        let selectedCount: Int
    }

    private var groupedItems: [CleanupGroup] {
        var buckets: [String: [CleanupItem]] = [:]
        var order: [String] = []

        for item in viewModel.items {
            let key = item.kind.rawValue
            if buckets[key] == nil {
                order.append(key)
            }
            buckets[key, default: []].append(item)
        }

        return order.compactMap { key in
            guard let groupItems = buckets[key], !groupItems.isEmpty else { return nil }
            let sortedItems = groupItems.sorted { $0.sizeBytes > $1.sizeBytes }
            let total = sortedItems.reduce(into: Int64(0)) { $0 += $1.sizeBytes }
            let selected = sortedItems.reduce(into: 0) { $0 += ($1.isSelected ? 1 : 0) }

            return CleanupGroup(
                id: key,
                title: key,
                items: sortedItems,
                totalBytes: total,
                selectedCount: selected
            )
        }
        .sorted { $0.totalBytes > $1.totalBytes }
    }

    private var allGroupsCollapsed: Bool {
        !groupedItems.isEmpty && groupedItems.allSatisfy { collapsedKinds.contains($0.id) }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            headerBar

            if let message = viewModel.lastReportMessage {
                statusBanner(text: message)
            }

            if viewModel.isScanning {
                ProgressView(LanguageManager.tr("cleanup.scanning"))
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else if viewModel.items.isEmpty {
                emptyStateView
            } else {
                groupedItemList
            }

            footerBar
        }
        .padding(18)
        .task {
            if viewModel.items.isEmpty && !viewModel.isScanning {
                await viewModel.scan()
            }
        }
    }

    private var headerBar: some View {
        HStack {
            VStack(alignment: .leading, spacing: 2) {
                Text(LanguageManager.tr("cleanup.title"))
                    .font(.title2.bold())
                Text(LanguageManager.tr("cleanup.found_format", CleanupViewModel.formatBytes(viewModel.totalBytes)))
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }

            Spacer()

            Button(LanguageManager.tr("cleanup.select_safe")) {
                viewModel.selectAllSafe()
            }
            .disabled(viewModel.items.isEmpty || viewModel.isScanning || viewModel.isCleaning)

            Button(LanguageManager.tr("cleanup.deselect_all")) {
                viewModel.deselectAll()
            }
            .disabled(!viewModel.hasSelectedItems || viewModel.isScanning || viewModel.isCleaning)

            if !groupedItems.isEmpty {
                Button {
                    withAnimation(.easeInOut(duration: 0.18)) {
                        if allGroupsCollapsed {
                            collapsedKinds.removeAll()
                        } else {
                            collapsedKinds = Set(groupedItems.map(\.id))
                        }
                    }
                } label: {
                    Image(systemName: allGroupsCollapsed ? "arrow.down.right.and.arrow.up.left" : "arrow.up.left.and.arrow.down.right")
                }
                .help(LanguageManager.tr(allGroupsCollapsed ? "cleanup.expand_all_groups" : "cleanup.collapse_all_groups"))
                .disabled(viewModel.isScanning || viewModel.isCleaning)
            }

            Button {
                Task { await viewModel.scan() }
            } label: {
                Label(LanguageManager.tr("cleanup.scan"), systemImage: "arrow.clockwise")
            }
            .disabled(viewModel.isScanning || viewModel.isCleaning)
        }
    }

    private var emptyStateView: some View {
        VStack(spacing: 10) {
            Image(systemName: "sparkles")
                .font(.system(size: 36))
                .foregroundStyle(.secondary)
            Text(LanguageManager.tr("cleanup.nothing_found"))
                .font(.headline)
            Text(LanguageManager.tr("cleanup.scan_hint"))
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private var groupedItemList: some View {
        ScrollView {
            LazyVStack(spacing: 12) {
                ForEach(groupedItems) { group in
                    groupCard(group)
                }
            }
            .padding(.vertical, 2)
        }
    }

    private func groupCard(_ group: CleanupGroup) -> some View {
        let isExpanded = !collapsedKinds.contains(group.id)
        let allSelected = group.selectedCount == group.items.count && !group.items.isEmpty
        let someSelected = group.selectedCount > 0 && !allSelected
        let style = styleForKind(group.title)

        return VStack(spacing: 0) {
            HStack(spacing: 10) {
                Button {
                    toggleGroup(group, selectAll: !allSelected)
                } label: {
                    Image(systemName: allSelected ? "checkmark.square.fill" : (someSelected ? "minus.square.fill" : "square"))
                        .font(.system(size: 15))
                        .foregroundStyle(group.selectedCount > 0 ? Color.accentColor : Color.secondary)
                }
                .buttonStyle(.plain)
                .disabled(viewModel.isCleaning)

                Button {
                    withAnimation(.easeInOut(duration: 0.18)) {
                        if isExpanded {
                            collapsedKinds.insert(group.id)
                        } else {
                            collapsedKinds.remove(group.id)
                        }
                    }
                } label: {
                    HStack(spacing: 8) {
                        Image(systemName: isExpanded ? "chevron.down" : "chevron.right")
                            .font(.system(size: 11, weight: .semibold))
                            .foregroundStyle(.secondary)
                            .frame(width: 12)

                        Image(systemName: style.icon)
                            .font(.system(size: 13, weight: .semibold))
                            .foregroundStyle(style.color)
                            .frame(width: 22, height: 22)
                            .background(style.color.opacity(0.15), in: RoundedRectangle(cornerRadius: 6))

                        Text(group.title)
                            .font(.system(size: 13.5, weight: .semibold))

                        Text(verbatim: "(\(group.items.count))")
                            .font(.caption)
                            .foregroundStyle(.secondary)

                        Spacer()

                        Text(CleanupViewModel.formatBytes(group.totalBytes))
                            .font(.callout.weight(.semibold).monospacedDigit())
                            .foregroundStyle(group.totalBytes >= 100_000_000 ? .primary : .secondary)
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 10)
            .background(Color.primary.opacity(0.04))

            if isExpanded {
                Divider()
                    .opacity(0.35)

                VStack(spacing: 0) {
                    ForEach(Array(group.items.enumerated()), id: \.element.id) { idx, item in
                        cleanupRow(item)

                        if idx < group.items.count - 1 {
                            Divider()
                                .padding(.leading, 42)
                                .opacity(0.25)
                        }
                    }
                }
            }
        }
        .background(Color.primary.opacity(0.02))
        .clipShape(RoundedRectangle(cornerRadius: 12))
        .overlay(
            RoundedRectangle(cornerRadius: 12)
                .stroke(Color.primary.opacity(0.08), lineWidth: 1)
        )
    }

    private func cleanupRow(_ item: CleanupItem) -> some View {
        let isSmall = item.sizeBytes < 1_048_576 // < 1 MB
        let isCaution = item.safety != .safe

        return HStack(spacing: 12) {
            Toggle(
                isOn: Binding(
                    get: { item.isSelected },
                    set: { _ in viewModel.toggleSelection(for: item.id) }
                )
            ) {
                EmptyView()
            }
            .labelsHidden()
            .disabled(viewModel.isCleaning)

            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 6) {
                    Text(verbatim: item.name)
                        .font(.body.weight(isSmall ? .regular : .medium))
                        .foregroundStyle(isSmall ? .secondary : .primary)
                        .lineLimit(1)

                    if isCaution {
                        Text(LanguageManager.tr("cleanup.caution_badge"))
                            .font(.caption2.weight(.medium))
                            .foregroundStyle(.orange)
                            .padding(.horizontal, 6)
                            .padding(.vertical, 1.5)
                            .background(Color.orange.opacity(0.14), in: Capsule())
                    }
                }

                Text(verbatim: item.url.path)
                    .font(.caption)
                    .foregroundStyle(.secondary.opacity(isSmall ? 0.75 : 1.0))
                    .lineLimit(1)
                    .truncationMode(.middle)
            }

            Spacer()

            Text(CleanupViewModel.formatBytes(item.sizeBytes))
                .font(.callout.monospacedDigit())
                .foregroundStyle(item.sizeBytes >= 100_000_000 ? .primary : .secondary)

            Button {
                NSWorkspace.shared.activateFileViewerSelecting([item.url])
            } label: {
                Image(systemName: "magnifyingglass")
                    .font(.callout)
                    .foregroundStyle(.secondary)
            }
            .buttonStyle(.plain)
            .help(LanguageManager.tr("common.show_in_finder"))
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 8)
        .contentShape(Rectangle())
        .contextMenu {
            Button {
                NSPasteboard.general.clearContents()
                NSPasteboard.general.setString(item.url.path, forType: .string)
            } label: {
                Label(LanguageManager.tr("common.copy_path"), systemImage: "doc.on.doc")
            }
        }
    }

    private func toggleGroup(_ group: CleanupGroup, selectAll: Bool) {
        for item in group.items where item.isSelected != selectAll {
            viewModel.toggleSelection(for: item.id)
        }
    }

    private func styleForKind(_ rawKind: String) -> (icon: String, color: Color) {
        let lower = rawKind.lowercased()
        if lower.contains("cache") {
            return ("internaldrive", .blue)
        } else if lower.contains("log") {
            return ("doc.text.magnifyingglass", .orange)
        } else {
            return ("folder", .purple)
        }
    }

    private var footerBar: some View {
        HStack {
            Text(LanguageManager.tr("cleanup.selected_format", CleanupViewModel.formatBytes(viewModel.selectedBytes)))
                .font(.callout.weight(.medium))

            Spacer()

            Button(role: .destructive) {
                showReviewConfirmation = true
            } label: {
                if viewModel.isCleaning {
                    ProgressView()
                        .controlSize(.small)
                } else {
                    Label(LanguageManager.tr("cleanup.move_to_trash"), systemImage: "trash")
                }
            }
            .buttonStyle(.borderedProminent)
            .fixedSize(horizontal: true, vertical: false)
            .disabled(!viewModel.hasSelectedItems || viewModel.isScanning || viewModel.isCleaning)
            .confirmationDialog(
                LanguageManager.tr("cleanup.confirm_move.title"),
                isPresented: $showReviewConfirmation,
                titleVisibility: .visible
            ) {
                Button(LanguageManager.tr("cleanup.confirm_move.action"), role: .destructive) {
                    Task { await viewModel.cleanSelected() }
                }
                Button(LanguageManager.tr("common.cancel"), role: .cancel) {}
            } message: {
                Text(LanguageManager.tr("cleanup.confirm_move.message"))
            }
        }
    }

    private func statusBanner(text: String) -> some View {
        HStack(spacing: 8) {
            Image(systemName: "checkmark.circle.fill")
                .foregroundStyle(.green)
            Text(text)
                .font(.callout)
            Spacer()
        }
        .padding(10)
        .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 10))
    }
}
