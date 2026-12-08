//
//  UninstallerView.swift
//  Clean Mac
//
//  Created by driz on 05.12.2026.
//

import SwiftUI

struct UninstallerView: View {
    let accentColor: Color
    
    @StateObject private var service = AppUninstallerService()
    @State private var selectedAppID: InstalledApp.ID?
    @State private var searchText: String = ""
    @State private var statusMessage: String?
    @State private var isUninstalling: Bool = false
    
    private var filteredApps: [InstalledApp] {
        if searchText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            return service.apps
        }
        return service.apps.filter {
            $0.name.localizedCaseInsensitiveContains(searchText) ||
            ($0.bundleIdentifier?.localizedCaseInsensitiveContains(searchText) ?? false)
        }
    }
    
    private var selectedAppIndex: Int? {
        guard let id = selectedAppID else { return nil }
        return service.apps.firstIndex(where: { $0.id == id })
    }
    
    var body: some View {
        HStack(spacing: 16) {
            leftColumn
                .frame(width: 320)
            
            rightColumn
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .padding(.top, 44) // Отступ под верхнюю панель окна
        .padding([.leading, .trailing, .bottom], 20)
        .task {
            await service.loadApplications()
            if let firstID = service.apps.first?.id {
                selectedAppID = firstID
                await triggerResidualScan(for: firstID)
            }
        }
        .onChange(of: selectedAppID) { newValue in
            guard let newValue else { return }
            Task {
                await triggerResidualScan(for: newValue)
            }
        }
        .maximizeWindowOnDoubleClick()
    }
    
    // MARK: - Левая колонка: поиск и список приложений
    private var leftColumn: some View {
        VStack(spacing: 12) {
            // Поиск
            HStack(spacing: 8) {
                Image(systemName: "magnifyingglass")
                    .foregroundColor(.white.opacity(0.5))
                TextField("Поиск программы...", text: $searchText)
                    .textFieldStyle(.plain)
                    .foregroundColor(.white)
                if !searchText.isEmpty {
                    Button(action: { searchText = "" }) {
                        Image(systemName: "xmark.circle.fill")
                            .foregroundColor(.white.opacity(0.5))
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(10)
            .background(Color.white.opacity(0.07))
            .cornerRadius(12)
            .overlay(
                RoundedRectangle(cornerRadius: 12)
                    .stroke(Color.white.opacity(0.12), lineWidth: 1)
            )
            
            // Список приложений
            if service.isLoadingApps {
                VStack(spacing: 12) {
                    ProgressView()
                    Text("Загружаем программы...")
                        .font(.caption)
                        .foregroundColor(.white.opacity(0.6))
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                ScrollView {
                    LazyVStack(spacing: 6) {
                        ForEach(filteredApps) { app in
                            AppRowView(
                                app: app,
                                isSelected: app.id == selectedAppID,
                                accentColor: accentColor
                            )
                            .onTapGesture {
                                selectedAppID = app.id
                            }
                        }
                    }
                }
            }
        }
        .padding(14)
        .background(Color.white.opacity(0.04))
        .cornerRadius(20)
        .overlay(
            RoundedRectangle(cornerRadius: 20)
                .stroke(Color.white.opacity(0.12), lineWidth: 1)
        )
    }
    
    // MARK: - Правая колонка: детали и остаточные файлы
    private var rightColumn: some View {
        VStack(alignment: .leading, spacing: 16) {
            if let statusMessage {
                HStack {
                    Image(systemName: "checkmark.circle.fill")
                        .foregroundColor(.green)
                    Text(statusMessage)
                        .font(.caption)
                        .foregroundColor(.white)
                    Spacer()
                    Button("Скрыть") {
                        self.statusMessage = nil
                    }
                    .font(.caption)
                    .buttonStyle(.plain)
                    .foregroundColor(.white.opacity(0.6))
                }
                .padding(10)
                .background(Color.green.opacity(0.15))
                .cornerRadius(10)
            }
            
            if let idx = selectedAppIndex {
                let app = service.apps[idx]
                
                // Шапка выбранного приложения
                HStack(spacing: 16) {
                    Image(nsImage: app.icon)
                        .resizable()
                        .frame(width: 64, height: 64)
                    
                    VStack(alignment: .leading, spacing: 4) {
                        Text(app.name)
                            .font(.system(size: 22, weight: .bold))
                            .foregroundColor(.white)
                        
                        Text(app.bundleIdentifier ?? "Без Bundle ID")
                            .font(.system(size: 12, design: .monospaced))
                            .foregroundColor(.white.opacity(0.55))
                        
                        Text("Версия \(app.version) • Программа: \(app.appSize.formattedFileSize)")
                            .font(.caption)
                            .foregroundColor(.white.opacity(0.7))
                    }
                    
                    Spacer()
                }
                
                Divider().background(Color.white.opacity(0.12))
                
                // Заголовок списка остатков
                HStack {
                    Text("Остаточные файлы в Library")
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundColor(.white.opacity(0.9))
                    
                    if app.isScanningResiduals {
                        ProgressView()
                            .scaleEffect(0.7)
                    }
                    
                    Spacer()
                    
                    let residualsTotal = app.residuals.filter(\.isSelected).reduce(0) { $0 + $1.size }
                    Text("Хвосты: \(residualsTotal.formattedFileSize)")
                        .font(.caption)
                        .foregroundColor(accentColor)
                }
                
                // Список найденных следов
                if app.residuals.isEmpty && !app.isScanningResiduals {
                    VStack(spacing: 8) {
                        Image(systemName: "tray")
                            .font(.system(size: 28))
                            .foregroundColor(.white.opacity(0.35))
                        Text("Следов в ~/Library не найдено")
                            .font(.caption)
                            .foregroundColor(.white.opacity(0.55))
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                } else {
                    ScrollView {
                        LazyVStack(spacing: 8) {
                            ForEach(app.residuals.indices, id: \.self) { rIdx in
                                ResidualRowView(
                                    item: $service.apps[idx].residuals[rIdx],
                                    accentColor: accentColor
                                )
                            }
                        }
                    }
                }
                
                Spacer(minLength: 0)
                
                // Нижняя панель с кнопкой удаления
                HStack {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Всего к удалению в Корзину")
                            .font(.caption)
                            .foregroundColor(.white.opacity(0.6))
                        Text(app.totalRemovalSize.formattedFileSize)
                            .font(.system(size: 18, weight: .bold))
                            .foregroundColor(.white)
                    }
                    
                    Spacer()
                    
                    Button(action: {
                        Task {
                            await performUninstall(app: app)
                        }
                    }) {
                        HStack(spacing: 8) {
                            if isUninstalling {
                                ProgressView()
                                    .scaleEffect(0.75)
                            } else {
                                Image(systemName: "trash.fill")
                            }
                            Text(isUninstalling ? "Удаляем..." : "В Корзину")
                                .fixedSize(horizontal: true, vertical: false)
                        }
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundColor(.white)
                        .padding(.horizontal, 22)
                        .padding(.vertical, 11)
                        .background(Capsule().fill(accentColor))
                        .overlay(
                            Capsule().stroke(Color.white.opacity(0.25), lineWidth: 1)
                        )
                    }
                    .buttonStyle(.plain)
                    .disabled(isUninstalling)
                }
                .padding(.top, 8)
                
            } else {
                VStack(spacing: 10) {
                    Image(systemName: "app.dashed")
                        .font(.system(size: 40))
                        .foregroundColor(.white.opacity(0.35))
                    Text("Выберите программу слева")
                        .foregroundColor(.white.opacity(0.6))
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
        .padding(20)
        .background(Color.white.opacity(0.04))
        .cornerRadius(20)
        .overlay(
            RoundedRectangle(cornerRadius: 20)
                .stroke(Color.white.opacity(0.12), lineWidth: 1)
        )
    }
    
    private func triggerResidualScan(for appID: InstalledApp.ID) async {
        guard let idx = service.apps.firstIndex(where: { $0.id == appID }) else { return }
        if service.apps[idx].residuals.isEmpty {
            await service.scanResiduals(for: idx)
        }
    }
    
    private func performUninstall(app: InstalledApp) async {
        isUninstalling = true
        defer { isUninstalling = false }
        
        do {
            let freed = app.totalRemovalSize
            try await service.uninstall(app: app)
            statusMessage = "«\(app.name)» перемещено в Корзину (освобождено \(freed.formattedFileSize))"
            selectedAppID = service.apps.first?.id
        } catch {
            statusMessage = "Ошибка удаления: \(error.localizedDescription)"
        }
    }
}

// Строка приложения в левом списке
private struct AppRowView: View {
    let app: InstalledApp
    let isSelected: Bool
    let accentColor: Color
    
    var body: some View {
        HStack(spacing: 10) {
            Image(nsImage: app.icon)
                .resizable()
                .frame(width: 32, height: 32)
            
            VStack(alignment: .leading, spacing: 2) {
                Text(app.name)
                    .font(.system(size: 13, weight: isSelected ? .semibold : .medium))
                    .foregroundColor(.white)
                    .lineLimit(1)
                
                Text(app.appSize.formattedFileSize)
                    .font(.system(size: 11))
                    .foregroundColor(.white.opacity(0.55))
            }
            
            Spacer()
        }
        .padding(8)
        .background(
            RoundedRectangle(cornerRadius: 10)
                .fill(isSelected ? accentColor.opacity(0.22) : Color.clear)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 10)
                .stroke(isSelected ? accentColor.opacity(0.5) : Color.clear, lineWidth: 1)
        )
    }
}

// Строка остаточного файла с чекбоксом
private struct ResidualRowView: View {
    @Binding var item: ResidualItem
    let accentColor: Color
    
    var body: some View {
        HStack(spacing: 10) {
            Toggle("", isOn: $item.isSelected)
                .toggleStyle(.checkbox)
                .tint(accentColor)
                .labelsHidden()
            
            VStack(alignment: .leading, spacing: 2) {
                Text(item.url.lastPathComponent)
                    .font(.system(size: 12, weight: .medium))
                    .foregroundColor(.white.opacity(item.isSelected ? 0.95 : 0.45))
                    .lineLimit(1)
                
                Text("\(item.category) • \(item.url.path)")
                    .font(.system(size: 10))
                    .foregroundColor(.white.opacity(0.45))
                    .lineLimit(1)
            }
            
            Spacer()
            
            Text(item.isDockTile ? "Dock" : item.size.formattedFileSize)
                .font(.system(size: 11, weight: .medium))
                .foregroundColor(.white.opacity(0.7))
                .fixedSize(horizontal: true, vertical: false)

            Button {
                NSWorkspace.shared.activateFileViewerSelecting([item.url])
            } label: {
                Image(systemName: "magnifyingglass")
                    .font(.callout)
                    .foregroundStyle(.white.opacity(0.7))
            }
            .buttonStyle(.plain)
            .help("Показать в Finder")
        }
        .padding(8)
        .background(Color.white.opacity(0.04))
        .cornerRadius(8)
        .contextMenu {
            Button {
                NSPasteboard.general.clearContents()
                NSPasteboard.general.setString(item.url.path, forType: .string)
            } label: {
                Label("Скопировать путь", systemImage: "doc.on.doc")
            }
        }
    }
    
    private func revealInFinder(url: URL) {
        let targetURL = url.standardizedFileURL
        NSWorkspace.shared.activateFileViewerSelecting([targetURL])
    }
}
