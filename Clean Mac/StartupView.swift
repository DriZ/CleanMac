//
//  StartupView.swift
//  Clean Mac
//
//  Created by driz on 08.12.2026.
//

import SwiftUI

struct StartupView: View {
    let accentColor: Color

    @StateObject private var manager = StartupManager()
    @State private var statusMessage: String?
    @State private var showStatus = false

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            header

            if let statusMessage, showStatus {
                statusBanner(text: statusMessage)
            }

            if manager.isLoading {
                loadingView
            } else if manager.items.isEmpty {
                emptyView
            } else {
                itemList
            }

            footer
        }
        .padding(18)
        .task {
            await manager.load()
        }
        .maximizeWindowOnDoubleClick()
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text("Автозагрузка")
                .font(.title2.bold())
            Text("Управление элементами, которые запускаются при входе в систему")
                .font(.subheadline)
                .foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var loadingView: some View {
        VStack(spacing: 10) {
            ProgressView("Сканирование...")
            Text("Чтение LaunchAgents, LaunchDaemons и элементов входа...")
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
            Text("Элементы автозагрузки не найдены")
                .font(.headline)
            Text("Не обнаружено LaunchAgent, LaunchDaemon или записей входа в систему.")
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private var itemList: some View {
        ScrollView {
            LazyVStack(spacing: 8) {
                ForEach(manager.items) { item in
                    StartupRowView(
                        item: item,
                        accentColor: accentColor,
                        onToggle: { newValue in
                            Task {
                                let success = await manager.toggle(item: item)
                                if success {
                                    showStatus("Статус изменён: \(item.name)")
                                } else if let error = manager.lastError {
                                    showStatus(error)
                                }
                            }
                        },
                        onRemove: {
                            Task {
                                if item.type == .loginItem {
                                    let success = await manager.toggle(item: item)
                                    if success {
                                        showStatus("Удалено из входа: \(item.name)")
                                    } else if let error = manager.lastError {
                                        showStatus(error)
                                    }
                                } else {
                                    let success = await manager.removeLaunchItem(item: item)
                                    if success {
                                        showStatus("Удалён: \(item.name)")
                                    } else if let error = manager.lastError {
                                        showStatus(error)
                                    }
                                }
                            }
                        }
                    )
                }
            }
        }
    }

    private var footer: some View {
        HStack {
            Text("Всего: \(manager.items.count)")
                .font(.caption)
                .foregroundStyle(.secondary)

            Spacer()

            Button {
                Task {
                    await manager.load()
                    showStatus("Список обновлён")
                }
            } label: {
                Label("Обновить", systemImage: "arrow.clockwise")
            }
            .buttonStyle(.plain)
            .disabled(manager.isLoading)

            Button {
                showStatus("")
            } label: {
                Image(systemName: "xmark.circle.fill")
                    .foregroundStyle(.secondary)
            }
            .buttonStyle(.plain)
            .opacity(showStatus ? 1 : 0)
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

    private func showStatus(_ message: String) {
        statusMessage = message
        showStatus = true
        DispatchQueue.main.asyncAfter(deadline: .now() + 4) {
            withAnimation {
                showStatus = false
            }
        }
    }
}

// MARK: - Строка элемента автозагрузки

private struct StartupRowView: View {
    let item: StartupItem
    let accentColor: Color
    let onToggle: (Bool) -> Void
    let onRemove: () -> Void

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: typeIcon)
                .font(.system(size: 14, weight: .medium))
                .foregroundColor(typeColor)
                .frame(width: 20)

            VStack(alignment: .leading, spacing: 2) {
                Text(item.name)
                    .font(.body.weight(.medium))
                    .foregroundColor(.primary)
                    .lineLimit(1)

                Text(item.path)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                    .truncationMode(.middle)
            }

            Spacer()

            Text(item.type.rawValue)
                .font(.caption2.weight(.semibold))
                .padding(.horizontal, 6)
                .padding(.vertical, 2)
                .background(typeColor.opacity(0.15), in: Capsule())
                .foregroundColor(typeColor)

            Toggle("", isOn: Binding(
                get: { item.isEnabled },
                set: { onToggle($0) }
            ))
            .toggleStyle(.switch)
            .tint(accentColor)
            .labelsHidden()
            .scaleEffect(0.85)

            Button(action: onRemove) {
                Image(systemName: "trash")
                    .font(.callout)
                    .foregroundColor(.red)
            }
            .buttonStyle(.plain)
            .help("Удалить")
        }
        .padding(10)
        .background(Color.white.opacity(0.04), in: RoundedRectangle(cornerRadius: 10))
        .overlay(
            RoundedRectangle(cornerRadius: 10)
                .stroke(Color.white.opacity(0.08), lineWidth: 1)
        )
    }

    private var typeIcon: String {
        switch item.type {
        case .launchAgent: return "clock"
        case .launchDaemon: return "gear"
        case .loginItem: return "arrow.right.circle"
        }
    }

    private var typeColor: Color {
        switch item.type {
        case .launchAgent: return .blue
        case .launchDaemon: return .purple
        case .loginItem: return .green
        }
    }
}
