//
//  DashboardView.swift
//  Clean Mac
//
//  Created by driz on 08.12.2026.
//

import SwiftUI

struct DashboardView: View {
    let accentColor: Color
    let hasFullDiskAccess: Bool
    @ObservedObject var cleanupViewModel: CleanupViewModel
    @ObservedObject var uninstallerService: AppUninstallerService
    @ObservedObject var startupManager: StartupManager
    let onSelectTab: (NavigationTab) -> Void
    let onRequestFDA: () -> Void

    private var enabledStartupCount: Int {
        startupManager.items.filter(\.isEnabled).count
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                HStack {
                    VStack(alignment: .leading, spacing: 4) {
                        Text(L10n.Dashboard.title)
                            .font(.title2.bold())
                        Text(L10n.Dashboard.subtitle)
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                    }

                    Spacer()

                    Button {
                        Task {
                            await cleanupViewModel.scan()
                            await uninstallerService.loadApplications()
                            await startupManager.load()
                        }
                    } label: {
                        Label(L10n.Dashboard.rescanAll, systemImage: "arrow.clockwise")
                    }
                    .buttonStyle(.bordered)
                }

                if !hasFullDiskAccess {
                    HStack(spacing: 12) {
                        Image(systemName: "exclamationmark.shield.fill")
                            .foregroundStyle(.orange)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(L10n.Dashboard.fdaWarningTitle)
                                .font(.callout.weight(.semibold))
                            Text(L10n.Dashboard.fdaWarningSubtitle)
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                        Spacer()
                        Button(L10n.Common.openFullDiskAccess) {
                            onRequestFDA()
                        }
                        .buttonStyle(.borderedProminent)
                        .tint(.orange)
                    }
                    .padding(12)
                    .background(Color.orange.opacity(0.12), in: RoundedRectangle(cornerRadius: 12))
                }

                LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible()), GridItem(.flexible())], spacing: 14) {
                    summaryCard(
                        title: L10n.Sidebar.cleaner,
                        value: cleanupViewModel.isScanning
                            ? L10n.Cleanup.scanning
                            : CleanupViewModel.formatBytes(cleanupViewModel.totalBytes),
                        subtitle: L10n.Dashboard.itemsCount(cleanupViewModel.items.count),
                        icon: "sparkles",
                        color: NavigationTab.cleaner.accentColor,
                        isLoading: cleanupViewModel.isScanning
                    ) {
                        onSelectTab(.cleaner)
                    }

                    summaryCard(
                        title: L10n.Sidebar.uninstaller,
                        value: uninstallerService.isLoadingApps
                            ? L10n.Uninstaller.loadingApps
                            : "\(uninstallerService.apps.count)",
                        subtitle: L10n.Dashboard.installedAppsSubtitle,
                        icon: "trash.square",
                        color: NavigationTab.uninstaller.accentColor,
                        isLoading: uninstallerService.isLoadingApps
                    ) {
                        onSelectTab(.uninstaller)
                    }

                    summaryCard(
                        title: L10n.Sidebar.startup,
                        value: startupManager.isLoading
                            ? L10n.Startup.scanning
                            : "\(enabledStartupCount) / \(startupManager.items.count)",
                        subtitle: L10n.Dashboard.startupActiveSubtitle,
                        icon: "bolt.circle",
                        color: NavigationTab.startup.accentColor,
                        isLoading: startupManager.isLoading
                    ) {
                        onSelectTab(.startup)
                    }
                }
            }
            .padding(20)
        }
        .padding(.top, 32)
    }

    private func summaryCard(
        title: String,
        value: String,
        subtitle: String,
        icon: String,
        color: Color,
        isLoading: Bool,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            VStack(alignment: .leading, spacing: 10) {
                HStack {
                    Image(systemName: icon)
                        .font(.title3)
                        .foregroundStyle(color)
                    Spacer()
                    if isLoading {
                        ProgressView()
                            .scaleEffect(0.75)
                    } else {
                        Image(systemName: "chevron.right")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }

                Text(title)
                    .font(.headline)
                    .foregroundStyle(.primary)

                Text(value)
                    .font(.title3.bold().monospacedDigit())
                    .foregroundStyle(color)

                Text(subtitle)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            .padding(14)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Color.white.opacity(0.05), in: RoundedRectangle(cornerRadius: 14))
            .overlay(
                RoundedRectangle(cornerRadius: 14)
                    .stroke(Color.white.opacity(0.12), lineWidth: 1)
            )
        }
        .buttonStyle(.plain)
    }
}
