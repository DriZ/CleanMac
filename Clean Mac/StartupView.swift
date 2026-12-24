//
//  StartupView.swift
//  Clean Mac
//
//  Created by driz on 08.12.2026.
//

import SwiftUI
import AppKit
import UniformTypeIdentifiers

private struct LaunchSubgroup: Identifiable {
    let key: String
    let title: String
    let icon: NSImage
    let items: [StartupItem]

    var id: String { key }
}

struct StartupView: View {
    let accentColor: Color

    @ObservedObject var manager: StartupManager
    @State private var statusMessage: String?
    @State private var isErrorStatus = false
    @State private var showStatus = false
    @State private var statusDismissTask: Task<Void, Never>?
    @State private var pendingDeleteItem: StartupItem?
    @State private var showDeleteConfirmation = false

    private var loginItems: [StartupItem] {
        manager.items.filter { $0.type == .loginItem }
    }

    private var launchItems: [StartupItem] {
        manager.items.filter { $0.type == .launchAgent || $0.type == .launchDaemon }
    }

    private var launchSubgroups: [LaunchSubgroup] {
        let grouped = Dictionary(grouping: launchItems) { manager.groupKey(for: $0) }
        return grouped.compactMap { key, groupItems in
            guard let first = groupItems.first else { return nil }
            let sorted = groupItems.sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
            return LaunchSubgroup(
                key: key,
                title: manager.groupTitle(for: first),
                icon: manager.icon(for: first),
                items: sorted
            )
        }
        .sorted { $0.title.localizedCaseInsensitiveCompare($1.title) == .orderedAscending }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            header

            if let statusMessage, showStatus {
                statusBanner(text: statusMessage, isError: isErrorStatus)
            }

            if manager.isLoading {
                loadingView
            } else if manager.items.isEmpty {
                emptyView
            } else {
                groupedItemList
            }

            footer
            
            .confirmationDialog(
                LanguageManager.tr("startup.confirm_delete_title", pendingDeleteItem?.name ?? ""),
                isPresented: $showDeleteConfirmation,
                presenting: pendingDeleteItem
            ) { target in
                Button(LanguageManager.tr("startup.action.remove"), role: .destructive) {
                    performRemove(item: target)
                    pendingDeleteItem = nil
                }
                Button(LanguageManager.tr("common.cancel"), role: .cancel) {
                    pendingDeleteItem = nil
                }
            } message: { target in
                Text(LanguageManager.tr("startup.confirm_delete_message", target.path))
            }
        }
        .padding(18)
        .task {
            if manager.items.isEmpty && !manager.isLoading {
                await manager.load()
            }
        }
        .onDisappear {
            statusDismissTask?.cancel()
        }
        .maximizeWindowOnDoubleClick()
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(LanguageManager.tr("startup.title"))
                .font(.title2.bold())
            Text(LanguageManager.tr("startup.subtitle"))
                .font(.subheadline)
                .foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var loadingView: some View {
        VStack(spacing: 10) {
            ProgressView(LanguageManager.tr("startup.scanning"))
            Text(LanguageManager.tr("startup.scanning_description"))
                .font(.caption)
                .foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private var emptyView: some View {
        VStack(spacing: 10) {
            Image(systemName: "bolt.circle")
                .font(.system(size: 40))
                .foregroundStyle(.secondary)
            Text(LanguageManager.tr("startup.empty.title"))
                .font(.headline)
            Text(LanguageManager.tr("startup.empty.description"))
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private var groupedItemList: some View {
        ScrollView {
            LazyVStack(spacing: 14) {
                if !loginItems.isEmpty {
                    loginItemsCard
                }

                if !launchSubgroups.isEmpty {
                    launchServicesCard
                }
            }
            .padding(.vertical, 2)
        }
    }

    private var loginItemsCard: some View {
        VStack(spacing: 0) {
            groupHeader(
                title: LanguageManager.tr("startup.login_group.title"),
                subtitle: LanguageManager.tr("startup.login_group.subtitle"),
                icon: "arrow.right.circle",
                color: .green,
                count: loginItems.count,
                showsAddButton: true
            )

            Divider()
                .opacity(0.35)

            VStack(spacing: 0) {
                ForEach(Array(loginItems.enumerated()), id: \.element.id) { idx, item in
                    StartupRowView(
                        item: item,
                        icon: manager.icon(for: item),
                        accentColor: accentColor,
                        allowsToggle: false,
                        indented: false,
                        onToggle: { _ in },
                        onReveal: { reveal(item: item) },
                        onRemove: { remove(item: item) }
                    )

                    if idx < loginItems.count - 1 {
                        Divider()
                            .padding(.leading, 48)
                            .opacity(0.25)
                    }
                }
            }
        }
        .background(Color.white.opacity(0.03))
        .clipShape(RoundedRectangle(cornerRadius: 12))
        .overlay(
            RoundedRectangle(cornerRadius: 12)
                .stroke(Color.white.opacity(0.08), lineWidth: 1)
        )
    }

    private var launchServicesCard: some View {
        VStack(spacing: 0) {
            groupHeader(
                title: LanguageManager.tr("startup.launch_group.title"),
                subtitle: LanguageManager.tr("startup.launch_group.subtitle"),
                icon: "gearshape.2",
                color: .blue,
                count: launchItems.count,
                showsAddButton: false
            )

            Divider()
                .opacity(0.35)

            VStack(spacing: 0) {
                ForEach(Array(launchSubgroups.enumerated()), id: \.element.id) { idx, subgroup in
                    if subgroup.items.count == 1, let single = subgroup.items.first {
                        StartupRowView(
                            item: single,
                            icon: manager.icon(for: single),
                            accentColor: accentColor,
                            allowsToggle: true,
                            indented: false,
                            onToggle: { _ in toggle(item: single) },
                            onReveal: { reveal(item: single) },
                            onRemove: { remove(item: single) }
                        )
                    } else {
                        subgroupSection(subgroup)
                    }

                    if idx < launchSubgroups.count - 1 {
                        Divider()
                            .padding(.leading, 48)
                            .opacity(0.25)
                    }
                }
            }
        }
        .background(Color.white.opacity(0.03))
        .clipShape(RoundedRectangle(cornerRadius: 12))
        .overlay(
            RoundedRectangle(cornerRadius: 12)
                .stroke(Color.white.opacity(0.08), lineWidth: 1)
        )
    }

    private func subgroupSection(_ subgroup: LaunchSubgroup) -> some View {
        VStack(spacing: 0) {
            HStack(spacing: 10) {
                Image(nsImage: subgroup.icon)
                    .resizable()
                    .interpolation(.high)
                    .frame(width: 20, height: 20)
                    .cornerRadius(4)

                Text(subgroup.title)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.primary)

                Text(verbatim: "(\(subgroup.items.count))")
                    .font(.caption)
                    .foregroundStyle(.secondary)

                Spacer()
            }
            .padding(.horizontal, 14)
            .padding(.top, 10)
            .padding(.bottom, 6)
            .background(Color.primary.opacity(0.02))

            VStack(spacing: 0) {
                ForEach(Array(subgroup.items.enumerated()), id: \.element.id) { itemIdx, item in
                    StartupRowView(
                        item: item,
                        icon: manager.icon(for: item),
                        accentColor: accentColor,
                        allowsToggle: true,
                        indented: true,
                        onToggle: { _ in toggle(item: item) },
                        onReveal: { reveal(item: item) },
                        onRemove: { remove(item: item) }
                    )
                    
                    if itemIdx < subgroup.items.count - 1 {
                        Divider()
                            .padding(.leading, 64)
                            .opacity(0.2)
                    }
                }
            }
            .background(Color.black.opacity(0.18))
        }
    }

    private func groupHeader(
        title: String,
        subtitle: String,
        icon: String,
        color: Color,
        count: Int,
        showsAddButton: Bool
    ) -> some View {
        HStack(spacing: 10) {
            Image(systemName: icon)
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(color)
                .frame(width: 24, height: 24)
                .background(color.opacity(0.15), in: RoundedRectangle(cornerRadius: 6))

            VStack(alignment: .leading, spacing: 1) {
                HStack(spacing: 6) {
                    Text(title)
                        .font(.system(size: 13.5, weight: .semibold))
                    Text(verbatim: "(\(count))")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                Text(subtitle)
                    .font(.caption2)
                    .foregroundStyle(.secondary)
            }

            Spacer()

            if showsAddButton {
                Button {
                    addLoginItemViaPanel()
                } label: {
                    Label(LanguageManager.tr("startup.action.add_login_item"), systemImage: "plus")
                        .font(.caption.weight(.medium))
                }
                .buttonStyle(.bordered)
                .controlSize(.small)
                .disabled(manager.isLoading)
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
        .background(Color.primary.opacity(0.04))
    }

    private func toggle(item: StartupItem) {
        Task {
            let success = await manager.toggle(item: item)
            if success {
                presentStatus(LanguageManager.tr("startup.status.toggled_format", item.name), isError: false)
            } else if let error = manager.lastError {
                presentStatus(error, isError: true)
            }
        }
    }

    private func reveal(item: StartupItem) {
        guard !item.path.isEmpty else { return }
        let url = URL(fileURLWithPath: item.path)
        NSWorkspace.shared.activateFileViewerSelecting([url])
    }
    
    private func requestRemove(item: StartupItem) {
        if item.label.hasPrefix("embedded.login:") {
            return
        }

        if item.type == .loginItem {
            performRemove(item: item)
        } else {
            pendingDeleteItem = item
            showDeleteConfirmation = true
        }
    }

    private func performRemove(item: StartupItem) {
        Task {
            if item.type == .loginItem {
                let success = manager.removeLoginItem(item: item)
                if success {
                    presentStatus(LanguageManager.tr("startup.status.removed_login_item_format", item.name), isError: false)
                } else if let error = manager.lastError {
                    presentStatus(error, isError: true)
                }
            } else {
                let success = await manager.removeLaunchItem(item: item)
                if success {
                    let msg = LanguageManager.tr("startup.status.removed_format", item.name)
                    presentStatus("\(msg) — \(LanguageManager.tr("startup.check_leftovers_hint"))", isError: false)
                } else if let error = manager.lastError {
                    presentStatus(error, isError: true)
                }
            }
        }
    }

    private func remove(item: StartupItem) {
        Task {
            if item.type == .loginItem {
                let success = manager.removeLoginItem(item: item)
                if success {
                    presentStatus(LanguageManager.tr("startup.status.removed_login_item_format", item.name), isError: false)
                } else if let error = manager.lastError {
                    presentStatus(error, isError: true)
                }
            } else {
                let success = await manager.removeLaunchItem(item: item)
                if success {
                    presentStatus(LanguageManager.tr("startup.status.removed_format", item.name), isError: false)
                } else if let error = manager.lastError {
                    presentStatus(error, isError: true)
                }
            }
        }
    }

    private func addLoginItemViaPanel() {
        let panel = NSOpenPanel()
        panel.canChooseFiles = true
        panel.canChooseDirectories = false
        panel.allowsMultipleSelection = false
        panel.allowedContentTypes = [.application]
        panel.directoryURL = URL(fileURLWithPath: "/Applications")

        guard panel.runModal() == .OK, let appURL = panel.url else { return }

        Task {
            let added = await manager.addLoginItem(appURL: appURL)
            let appName = appURL.deletingPathExtension().lastPathComponent
            if added {
                presentStatus(LanguageManager.tr("startup.status.added_login_item_format", appName), isError: false)
            } else if let error = manager.lastError {
                presentStatus(error, isError: true)
            }
        }
    }

    private var footer: some View {
        HStack {
            Text(LanguageManager.tr("startup.total_format", manager.items.count))
                .font(.caption)
                .foregroundStyle(.secondary)

            Spacer()

            Button {
                Task {
                    await manager.load()
                    if let error = manager.lastError {
                        presentStatus(error, isError: true)
                    } else {
                        presentStatus(LanguageManager.tr("startup.status.refreshed"), isError: false)
                    }
                }
            } label: {
                Label(LanguageManager.tr("startup.refresh"), systemImage: "arrow.clockwise")
            }
            .buttonStyle(.plain)
            .fixedSize(horizontal: true, vertical: false)
            .disabled(manager.isLoading)
        }
    }

    private func statusBanner(text: String, isError: Bool) -> some View {
        HStack(spacing: 8) {
            Image(systemName: isError ? "exclamationmark.triangle.fill" : "checkmark.circle.fill")
                .foregroundStyle(isError ? .orange : .green)
            Text(text)
                .font(.callout)
            Spacer()
            Button {
                hideStatus()
            } label: {
                Image(systemName: "xmark")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.secondary)
            }
            .buttonStyle(.plain)
        }
        .padding(10)
        .background(
            isError ? Color.orange.opacity(0.14) : Color.green.opacity(0.12),
            in: RoundedRectangle(cornerRadius: 10)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 10)
                .stroke(isError ? Color.orange.opacity(0.35) : Color.green.opacity(0.25), lineWidth: 1)
        )
    }

    private func presentStatus(_ message: String, isError: Bool) {
        statusDismissTask?.cancel()
        statusMessage = message
        isErrorStatus = isError
        withAnimation {
            showStatus = true
        }
        statusDismissTask = Task {
            try? await Task.sleep(nanoseconds: 4_000_000_000)
            guard !Task.isCancelled else { return }
            await MainActor.run {
                hideStatus()
            }
        }
    }

    private func hideStatus() {
        statusDismissTask?.cancel()
        withAnimation {
            showStatus = false
            statusMessage = nil
            isErrorStatus = false
        }
    }
}

// MARK: - Строка элемента автозагрузки

private struct StartupRowView: View {
    let item: StartupItem
    let icon: NSImage
    let accentColor: Color
    let allowsToggle: Bool
    let indented: Bool
    let onToggle: (Bool) -> Void
    let onReveal: () -> Void
    let onRemove: () -> Void

    private var hasValidPath: Bool {
        let trimmed = item.path.trimmingCharacters(in: .whitespacesAndNewlines)
        return !trimmed.isEmpty && FileManager.default.fileExists(atPath: trimmed)
    }
    
    private var isEmbeddedHelper: Bool {
        item.label.hasPrefix("embedded.login:") || item.path.contains(".app/Contents/")
    }

    var body: some View {
        HStack(spacing: 12) {
            Image(nsImage: icon)
                .resizable()
                .interpolation(.high)
                .frame(width: indented ? 18 : 22, height: indented ? 18 : 22)
                .cornerRadius(4)

            VStack(alignment: .leading, spacing: 2) {
                Text(item.name)
                    .font(indented ? .subheadline.weight(.medium) : .body.weight(.medium))
                    .foregroundColor(.primary)
                    .lineLimit(1)

                HStack(spacing: 5) {
                    if !hasValidPath && item.type == .loginItem {
                        Image(systemName: "exclamationmark.triangle.fill")
                            .font(.caption2)
                            .foregroundStyle(.orange)
                    }

                    Text(hasValidPath ? item.path : LanguageManager.tr("startup.missing_app"))
                        .font(.caption)
                        .foregroundStyle(hasValidPath ? Color.secondary : Color.orange.opacity(0.9))
                        .lineLimit(1)
                        .truncationMode(.middle)
                }
            }

            Spacer()

            Text(typeLabel)
                .font(.caption2.weight(.semibold))
                .padding(.horizontal, 6)
                .padding(.vertical, 2)
                .background(typeColor.opacity(0.15), in: Capsule())
                .foregroundColor(typeColor)
                .fixedSize(horizontal: true, vertical: false)

            if allowsToggle {
                Toggle(isOn: Binding(
                    get: { item.isEnabled },
                    set: { onToggle($0) }
                )) {
                    EmptyView()
                }
                .toggleStyle(.switch)
                .tint(accentColor)
                .labelsHidden()
                .scaleEffect(0.85)
                .fixedSize()
            }

            Button(action: onReveal) {
                Image(systemName: "magnifyingglass")
                    .font(.callout)
                    .foregroundStyle(hasValidPath ? Color.secondary : Color.secondary.opacity(0.3))
            }
            .buttonStyle(.plain)
            .disabled(!hasValidPath)
            .help(LanguageManager.tr("common.show_in_finder"))

            Button(action: onRemove) {
                Image(systemName: "trash")
                    .font(.callout)
                    .foregroundStyle(isEmbeddedHelper ? Color.secondary.opacity(0.25) : Color.red)
            }
            .buttonStyle(.plain)
            .disabled(isEmbeddedHelper)
            .help(LanguageManager.tr(
                isEmbeddedHelper
                    ? "startup.embedded_helper_delete_disabled"
                    : "startup.action.remove"
            ))
        }
        .padding(.leading, indented ? 28 : 14)
        .padding(.trailing, 14)
        .padding(.vertical, indented ? 7 : 9)
        .contentShape(Rectangle())
    }

    private var typeColor: Color {
        switch item.type {
        case .launchAgent: return .blue
        case .launchDaemon: return .purple
        case .loginItem: return .green
        }
    }

    private var typeLabel: String {
        switch item.type {
        case .launchAgent: return LanguageManager.tr("startup.type.launch_agent")
        case .launchDaemon: return LanguageManager.tr("startup.type.launch_daemon")
        case .loginItem: return LanguageManager.tr("startup.type.login_item")
        }
    }
}
