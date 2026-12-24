//
//  SettingsView.swift
//  Clean Mac
//
//  Created by driz on 05.12.2026.
//

import SwiftUI
import AppKit

struct SettingsView: View {
    @ObservedObject var settings: AppSettingsManager
    let accentColor: Color
    
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                // Шапка раздела
                headerView
                
                // Карточка 1: Локализация
                settingsCard(
                    title: LanguageManager.tr("settings_title"),
                    icon: "globe"
                ) {
                    VStack(alignment: .leading, spacing: 14) {
                        HStack {
                            VStack(alignment: .leading, spacing: 3) {
                                Text(LanguageManager.tr("language_label"))
                                    .font(.system(size: 13, weight: .medium))
                                    .foregroundColor(.white.opacity(0.92))
                                Text(LanguageManager.tr("settings_subtitle"))
                                    .font(.system(size: 11))
                                    .foregroundColor(.white.opacity(0.5))
                            }
                            
                            Spacer()
                            
                            Menu {
                                ForEach(AppLanguage.allCases) { lang in
                                    Button {
                                        settings.selectedLanguage = lang
                                    } label: {
                                        HStack {
                                            Text(lang.displayName)
                                            if settings.selectedLanguage == lang {
                                                Image(systemName: "checkmark")
                                            }
                                        }
                                    }
                                }
                            } label: {
                                HStack(spacing: 8) {
                                    Text(settings.selectedLanguage.displayName)
                                        .font(.system(size: 12, weight: .medium))
                                    Image(systemName: "chevron.up.chevron.down")
                                        .font(.system(size: 10, weight: .semibold))
                                        .foregroundColor(.white.opacity(0.6))
                                }
                                .foregroundColor(.white)
                                .padding(.horizontal, 12)
                                .padding(.vertical, 7)
                                .background(Color.white.opacity(0.08))
                                .overlay(
                                    RoundedRectangle(cornerRadius: 8)
                                        .stroke(Color.white.opacity(0.12), lineWidth: 1)
                                )
                                .cornerRadius(8)
                            }
                            .menuStyle(.borderlessButton)
                            .fixedSize()
                        }
                    }
                }
                
                // Карточка 2: О программе и обновления
                settingsCard(
                    title: LanguageManager.tr("updates_section_title"),
                    icon: "arrow.triangle.2.circlepath"
                ) {
                    VStack(alignment: .leading, spacing: 16) {
                        
                        // Блок с иконкой приложения и версией
                        HStack(spacing: 14) {
                            Image(nsImage: NSApplication.shared.applicationIconImage)
                                .resizable()
                                .frame(width: 48, height: 48)
                                .cornerRadius(10)
                            
                            VStack(alignment: .leading, spacing: 3) {
                                Text(LanguageManager.tr("app_name"))
                                    .font(.system(size: 15, weight: .semibold))
                                    .foregroundColor(.white)
                                Text(LanguageManager.tr("version_label_format", settings.currentVersionString))
                                    .font(.system(size: 12, design: .monospaced))
                                    .foregroundColor(.white.opacity(0.6))
                            }
                            
                            Spacer()
                            
                            if settings.hasNewerVersion && settings.latestZipDownloadURL != nil {
                                Button {
                                    Task {
                                        await settings.downloadAndInstallUpdate()
                                    }
                                } label: {
                                    HStack(spacing: 6) {
                                        if settings.isInstallingUpdate {
                                            ProgressView()
                                                .controlSize(.small)
                                                .tint(.white)
                                        } else {
                                            Image(systemName: "arrow.down.circle.fill")
                                                .font(.system(size: 12, weight: .semibold))
                                        }
                                        Text(LanguageManager.tr("install_update_btn"))
                                            .font(.system(size: 12, weight: .semibold))
                                    }
                                    .foregroundColor(.white)
                                    .padding(.horizontal, 14)
                                    .padding(.vertical, 8)
                                    .background(Capsule().fill(accentColor))
                                }
                                .buttonStyle(.plain)
                                .disabled(settings.isCheckingUpdates || settings.isInstallingUpdate)
                            } else {
                                Button {
                                    Task {
                                        await settings.checkForUpdates(silent: false)
                                    }
                                } label: {
                                    HStack(spacing: 6) {
                                        if settings.isCheckingUpdates {
                                            ProgressView()
                                                .controlSize(.small)
                                                .tint(.white)
                                        } else {
                                            Image(systemName: "arrow.clockwise")
                                                .font(.system(size: 11, weight: .semibold))
                                        }
                                        Text(LanguageManager.tr("check_updates_btn"))
                                            .font(.system(size: 12, weight: .semibold))
                                    }
                                    .foregroundColor(.white)
                                    .padding(.horizontal, 14)
                                    .padding(.vertical, 8)
                                    .background(Capsule().fill(accentColor))
                                }
                                .buttonStyle(.plain)
                                .disabled(settings.isCheckingUpdates || settings.isInstallingUpdate)
                            }
                        }
                        
                        if !settings.updateStatusText.isEmpty {
                            HStack(spacing: 8) {
                                Image(systemName: settings.latestReleaseURL != nil ? "sparkles" : "info.circle")
                                    .font(.system(size: 12))
                                    .foregroundColor(accentColor)
                                Text(settings.updateStatusText)
                                    .font(.system(size: 12))
                                    .foregroundColor(.white.opacity(0.8))
                                
                                Spacer()
                                
                                if let releaseURL = settings.latestReleaseURL {
                                    Button(LanguageManager.tr("open_release_btn")) {
                                        NSWorkspace.shared.open(releaseURL)
                                    }
                                    .font(.system(size: 12, weight: .medium))
                                    .foregroundColor(accentColor)
                                    .buttonStyle(.plain)
                                }
                            }
                            .padding(10)
                            .background(Color.white.opacity(0.05))
                            .cornerRadius(8)
                        }
                        
                        Divider().background(Color.white.opacity(0.08))
                        
                        // Переключатель автопроверки
                        HStack {
                            VStack(alignment: .leading, spacing: 3) {
                                Text(LanguageManager.tr("auto_update_label"))
                                    .font(.system(size: 13, weight: .medium))
                                    .foregroundColor(.white.opacity(0.92))
                                Text(LanguageManager.tr("auto_update_subtitle"))
                                    .font(.system(size: 11))
                                    .foregroundColor(.white.opacity(0.5))
                            }
                            
                            Spacer()
                            
                            Toggle(isOn: $settings.autoCheckUpdates)
                            {
                                EmptyView()
                            }
                                .toggleStyle(.switch)
                                .tint(accentColor)
                                .labelsHidden()
                        }
                    }
                }
                
                Spacer(minLength: 20)
            }
            .frame(maxWidth: 640, alignment: .leading)
            .padding(.horizontal, 32)
            .padding(.vertical, 28)
            .frame(maxWidth: .infinity, alignment: .center)
        }
    }
    
    private var headerView: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(LanguageManager.tr("settings_title"))
                .font(.system(size: 24, weight: .bold))
                .foregroundColor(.white)
            Text(LanguageManager.tr("settings_subtitle"))
                .font(.system(size: 13))
                .foregroundColor(.white.opacity(0.55))
        }
        .padding(.bottom, 4)
    }
    
    @ViewBuilder
    private func settingsCard<Content: View>(
        title: String,
        icon: String,
        @ViewBuilder content: () -> Content
    ) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 8) {
                Image(systemName: icon)
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundColor(accentColor)
                Text(title.uppercased())
                    .font(.system(size: 11, weight: .bold))
                    .tracking(0.8)
                    .foregroundColor(.white.opacity(0.55))
            }
            
            content()
        }
        .padding(18)
        .background(Color.white.opacity(0.05))
        .overlay(
            RoundedRectangle(cornerRadius: 14)
                .stroke(Color.white.opacity(0.08), lineWidth: 1)
        )
        .cornerRadius(14)
    }
}
