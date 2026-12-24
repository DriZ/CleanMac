//
//  ContentView.swift
//  Clean Mac
//
//  Created by driz on 05.12.2026.
//

import SwiftUI

enum NavigationTab: String, CaseIterable, Identifiable {
    case dashboard
    case cleaner
    case uninstaller
    case startup
    case settings

    var id: String { rawValue }

    var title: String {
        switch self {
        case .dashboard: return LanguageManager.tr("sidebar.dashboard")
        case .cleaner: return LanguageManager.tr("sidebar.cleaner")
        case .uninstaller: return LanguageManager.tr("sidebar.uninstaller")
        case .startup: return LanguageManager.tr("sidebar.startup")
        case .settings: return LanguageManager.tr("sidebar.settings")
        }
    }

    var icon: String {
        switch self {
        case .dashboard: return "square.grid.2x2"
        case .cleaner: return "sparkles"
        case .uninstaller: return "trash.square"
        case .startup: return "bolt.circle"
        case .settings: return "gearshape"
        }
    }

    var accentColor: Color {
        switch self {
        case .dashboard: return Color(red: 0.35, green: 0.65, blue: 1.0)
        case .cleaner: return Color(red: 0.2, green: 0.8, blue: 0.6)
        case .uninstaller: return Color(red: 0.95, green: 0.35, blue: 0.5)
        case .startup: return Color(red: 0.3, green: 0.6, blue: 1.0)
        case .settings: return Color(red: 0.7, green: 0.7, blue: 0.7)
        }
    }
}

struct ContentView: View {
    @State private var selectedTab: NavigationTab = .dashboard
    @StateObject private var fdaManager = FullDiskAccessManager()
    @StateObject private var settingsManager = AppSettingsManager()

    // Общие источники данных для сводки, вкладок и фонового прогрева
    @StateObject private var cleanupViewModel = CleanupViewModel()
    @StateObject private var uninstallerService = AppUninstallerService()
    @StateObject private var startupManager = StartupManager()

    @State private var didStartPrefetch = false

    var body: some View {
        ZStack {
            backgroundGradient

            HStack(spacing: 0) {
                sidebarView

                Rectangle()
                    .fill(Color.white.opacity(0.12))
                    .frame(width: 1)

                mainContentView
            }
        }
        .frame(minWidth: 960, minHeight: 620)
        .ignoresSafeArea()
        .task {
            guard !didStartPrefetch else { return }
            didStartPrefetch = true
            await prefetchSectionsInBackground()
        }
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in
            fdaManager.refreshStatus()
        }
        .maximizeWindowOnDoubleClick()
    }

    // MARK: - Фоновый сбор данных по разделам
    @MainActor
    private func prefetchSectionsInBackground() async {
        try? await Task.sleep(nanoseconds: 250_000_000)

        let appsTask = Task { @MainActor in
            if uninstallerService.apps.isEmpty && !uninstallerService.isLoadingApps {
                await uninstallerService.loadApplications()
            }
        }

        let startupTask = Task { @MainActor in
            if startupManager.items.isEmpty && !startupManager.isLoading {
                await startupManager.load()
            }
        }

        _ = await (appsTask.value, startupTask.value)

        guard !Task.isCancelled else { return }
        if cleanupViewModel.items.isEmpty && !cleanupViewModel.isScanning {
            await cleanupViewModel.scan()
        }
    }

    // MARK: - Фоновый градиент с эффектом стекла
    private var backgroundGradient: some View {
        ZStack {
            Color(nsColor: .windowBackgroundColor)

            RadialGradient(
                gradient: Gradient(colors: [
                    selectedTab.accentColor.opacity(0.35),
                    Color.purple.opacity(0.15),
                    Color.clear
                ]),
                center: .topLeading,
                startRadius: 50,
                endRadius: 650
            )
            .animation(.easeInOut(duration: 0.6), value: selectedTab)

            Rectangle()
                .fill(.ultraThinMaterial)
        }
    }

    // MARK: - Боковое меню (Sidebar)
    private var sidebarView: some View {
        VStack(alignment: .leading, spacing: 8) {
            Spacer().frame(height: 36)

            Text(LanguageManager.tr("sidebar.tools_header"))
                .font(.system(size: 11, weight: .bold))
                .foregroundColor(.white.opacity(0.4))
                .padding(.horizontal, 12)
                .padding(.bottom, 4)

            ForEach(NavigationTab.allCases) { tab in
                SidebarButton(
                    tab: tab,
                    isSelected: selectedTab == tab
                ) {
                    withAnimation(.spring(response: 0.3, dampingFraction: 0.75)) {
                        selectedTab = tab
                    }
                }
            }

            Spacer()

            Button(action: {
                if !fdaManager.hasFullDiskAccess {
                    fdaManager.openSystemSettings()
                } else {
                    fdaManager.refreshStatus()
                }
            }) {
                HStack(spacing: 8) {
                    Circle()
                        .fill(fdaManager.hasFullDiskAccess ? Color.green : Color.orange)
                        .frame(width: 8, height: 8)
                    Text(LanguageManager.tr(fdaManager.hasFullDiskAccess ? "common.fda_active" : "common.open_fda"))
                        .font(.caption)
                        .foregroundColor(.white.opacity(fdaManager.hasFullDiskAccess ? 0.8 : 0.9))
                    Spacer()
                    if !fdaManager.hasFullDiskAccess {
                        Image(systemName: "arrow.up.right.square")
                            .font(.caption)
                            .foregroundColor(.white.opacity(0.6))
                    }
                }
                .padding(10)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(Color.white.opacity(0.05))
                .cornerRadius(8)
            }
            .buttonStyle(.plain)
        }
        .padding(16)
        .frame(width: 220)
        .background(Color.black.opacity(0.15))
    }

    // MARK: - Правая рабочая область
    private var mainContentView: some View {
        VStack {
            switch selectedTab {
            case .dashboard:
                DashboardView(
                    accentColor: selectedTab.accentColor,
                    hasFullDiskAccess: fdaManager.hasFullDiskAccess,
                    cleanupViewModel: cleanupViewModel,
                    uninstallerService: uninstallerService,
                    startupManager: startupManager,
                    onSelectTab: { tab in
                        withAnimation(.spring(response: 0.3, dampingFraction: 0.75)) {
                            selectedTab = tab
                        }
                    },
                    onRequestFDA: {
                        fdaManager.openSystemSettings()
                    }
                )
            case .cleaner:
                CleanupView(viewModel: cleanupViewModel)
            case .uninstaller:
                UninstallerView(accentColor: selectedTab.accentColor, service: uninstallerService)
            case .startup:
                StartupView(accentColor: selectedTab.accentColor, manager: startupManager)
            case .settings:
                SettingsView(settings: settingsManager, accentColor: selectedTab.accentColor)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

struct SidebarButton: View {
    let tab: NavigationTab
    let isSelected: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 12) {
                Image(systemName: tab.icon)
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundColor(isSelected ? .white : tab.accentColor)
                    .frame(width: 24, height: 24)
                    .background(
                        RoundedRectangle(cornerRadius: 6)
                            .fill(isSelected ? tab.accentColor : tab.accentColor.opacity(0.15))
                    )

                Text(tab.title)
                    .font(.system(size: 12.5, weight: isSelected ? .semibold : .medium))
                    .foregroundColor(isSelected ? .white : .white.opacity(0.75))
                    .lineLimit(1)
                    .minimumScaleFactor(0.85)

                Spacer()
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 8)
            .contentShape(RoundedRectangle(cornerRadius: 10))
            .background(
                RoundedRectangle(cornerRadius: 10)
                    .fill(isSelected ? Color.white.opacity(0.12) : Color.clear)
            )
            .overlay(
                RoundedRectangle(cornerRadius: 10)
                    .stroke(isSelected ? Color.white.opacity(0.2) : Color.clear, lineWidth: 1)
            )
        }
        .buttonStyle(.plain)
        .focusable(false)
    }
}
