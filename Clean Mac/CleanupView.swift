//
//  CleanupView.swift
//  Clean Mac
//
//  Created by driz on 06.12.2026.
//

import SwiftUI

struct CleanupView: View {
    @StateObject private var viewModel = CleanupViewModel()
    @State private var showReviewConfirmation = false

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            headerBar

            if let message = viewModel.lastReportMessage {
                statusBanner(text: message)
            }

            if viewModel.isScanning {
                ProgressView("Сканирование...")
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else if viewModel.items.isEmpty {
                VStack(spacing: 10) {
                    Image(systemName: "sparkles")
                        .font(.system(size: 36))
                        .foregroundStyle(.secondary)
                    Text("Ничего не найдено")
                        .font(.headline)
                    Text("Нажмите «Сканировать», чтобы проверить кэши, логи и временные файлы.")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                        .multilineTextAlignment(.center)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                itemList
            }

            footerBar
        }
        .padding(18)
        .task {
            if viewModel.items.isEmpty {
                await viewModel.scan()
            }
        }
    }

    private var headerBar: some View {
        HStack {
            VStack(alignment: .leading, spacing: 2) {
                Text("Очистка системы")
                    .font(.title2.bold())
                Text("Найдено: \(CleanupViewModel.formatBytes(viewModel.totalBytes))")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }

            Spacer()

            Button("Безопасные") {
                viewModel.selectAllSafe()
            }
            .disabled(viewModel.items.isEmpty || viewModel.isScanning || viewModel.isCleaning)

            Button("Снять выбор") {
                viewModel.deselectAll()
            }
            .disabled(!viewModel.hasSelectedItems || viewModel.isScanning || viewModel.isCleaning)

            Button {
                Task { await viewModel.scan() }
            } label: {
                Label("Сканировать", systemImage: "arrow.clockwise")
            }
            .disabled(viewModel.isScanning || viewModel.isCleaning)
        }
    }

    private var itemList: some View {
        List(viewModel.items) { item in
            HStack(spacing: 12) {
                Toggle(
                    "",
                    isOn: Binding(
                        get: { item.isSelected },
                        set: { _ in viewModel.toggleSelection(for: item.id) }
                    )
                )
                .labelsHidden()
                .disabled(viewModel.isCleaning)

                VStack(alignment: .leading, spacing: 2) {
                    HStack(spacing: 6) {
                        Text(item.name)
                            .font(.body.weight(.medium))
                            .lineLimit(1)

                        Text(item.kind.rawValue)
                            .font(.caption)
                            .padding(.horizontal, 6)
                            .padding(.vertical, 2)
                            .background(.quaternary, in: Capsule())
                    }

                    Text(item.url.path)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                        .truncationMode(.middle)
                }

                Spacer()

                Text(CleanupViewModel.formatBytes(item.sizeBytes))
                    .font(.callout.monospacedDigit())
                    .foregroundStyle(.secondary)
                
                Button {
                    NSWorkspace.shared.activateFileViewerSelecting([item.url])
                } label: {
                    Image(systemName: "magnifyingglass")
                        .font(.callout)
                        .foregroundStyle(.secondary)
                }
                .buttonStyle(.plain)
                .help("Показать в Finder")
            }
            .padding(.vertical, 3)
            .contextMenu {
                Button {
                    NSPasteboard.general.clearContents()
                    NSPasteboard.general.setString(item.url.path, forType: .string)
                } label: {
                    Label("Скопировать путь", systemImage: "doc.on.doc")
                }
            }
        }
        .listStyle(.inset)
    }

    private var footerBar: some View {
            HStack {
                Text("Выбрано к удалению: \(CleanupViewModel.formatBytes(viewModel.selectedBytes))")
                    .font(.callout.weight(.medium))

                Spacer()

                Button(role: .destructive) {
                    showReviewConfirmation = true
                } label: {
                    if viewModel.isCleaning {
                        ProgressView()
                            .controlSize(.small)
                    } else {
                        Label("В Корзину", systemImage: "trash")
                    }
                }
                .buttonStyle(.borderedProminent)
                .fixedSize(horizontal: true, vertical: false)
                .disabled(!viewModel.hasSelectedItems || viewModel.isScanning || viewModel.isCleaning)
                .confirmationDialog(
                    "Переместить выбранные элементы в Корзину?",
                    isPresented: $showReviewConfirmation,
                    titleVisibility: .visible
                ) {
                    Button("Переместить в Корзину", role: .destructive) {
                        Task { await viewModel.cleanSelected() }
                    }
                    Button("Отмена", role: .cancel) {}
                } message: {
                    Text("Среди выбранных есть элементы, требующие проверки (логи или остаточные файлы приложений).")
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
