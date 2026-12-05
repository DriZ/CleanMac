//
//  ContentView.swift
//  Clean Mac
//
//  Created by driz on 05.12.2026.
//

import SwiftUI

// 1. Описываем вкладки нашего приложения
enum NavigationTab: String, CaseIterable, Identifiable {
    case cleaner = "Очистка"
    case uninstaller = "Деинсталлятор"
    case startup = "Автозагрузка"
    case settings = "Настройки"
    
    var id: String { self.rawValue }
    
    // Системные иконки Apple (SF Symbols)
    var icon: String {
        switch self {
        case .cleaner: return "sparkles"
        case .uninstaller: return "trash.square"
        case .startup: return "bolt.circle"
        case .settings: return "gearshape"
        }
    }
    
    // Уникальный цвет акцента для каждой вкладки (как в CleanMyMac)
    var accentColor: Color {
        switch self {
        case .cleaner: return Color(red: 0.2, green: 0.8, blue: 0.6)      // Изумрудный
        case .uninstaller: return Color(red: 0.95, green: 0.35, blue: 0.5) // Малиновый
        case .startup: return Color(red: 0.3, green: 0.6, blue: 1.0)       // Небесно-синий
        case .settings: return Color(red: 0.7, green: 0.7, blue: 0.7)
        }
    }
}

struct ContentView: View {
    // @State - это реактивная переменная. Когда она меняется, UI перерисовывается сам.
    @State private var selectedTab: NavigationTab = .cleaner
    @StateObject private var fdaManager = FullDiskAccessManager()
    @StateObject private var settingsManager = AppSettingsManager()
    
    var body: some View {
        ZStack {
            // СЛОЙ 1: Глубокий цветной фон с градиентом
            backgroundGradient
            
            // СЛОЙ 2: Основной макет (Боковое меню + Рабочая область)
            HStack(spacing: 0) {
                sidebarView
                
                // Тонкий стеклянный разделитель
                Rectangle()
                    .fill(Color.white.opacity(0.12))
                    .frame(width: 1)
                
                mainContentView
            }
        }
        // Задаем минимальный размер окна
        .frame(minWidth: 850, minHeight: 560)
        // Разрешаем контенту заходить под верхнюю панель с кнопками окна
        .ignoresSafeArea()
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in
            fdaManager.refreshStatus()
        }
        .maximizeWindowOnDoubleClick()
    }
    
    // MARK: - Фоновый градиент с эффектом стекла
    private var backgroundGradient: some View {
        ZStack {
            // Темная подложка
            Color(nsColor: .windowBackgroundColor)
            
            // Цветное свечение, которое плавно меняет цвет при переключении вкладок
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
            
            // Тот самый слой матового стекла (Vibrancy) поверх цветов
            Rectangle()
                .fill(.ultraThinMaterial)
        }
    }
    
    // MARK: - Боковое меню (Sidebar)
    private var sidebarView: some View {
        VStack(alignment: .leading, spacing: 8) {
            // Отступ сверху под кнопки управления окном (светофор)
            Spacer().frame(height: 36)
            
            Text("ИНСТРУМЕНТЫ")
                .font(.system(size: 11, weight: .bold))
                .foregroundColor(.white.opacity(0.4))
                .padding(.horizontal, 12)
                .padding(.bottom, 4)
            
            // Перебираем все вкладки из enum NavigationTab
            ForEach(NavigationTab.allCases) { tab in
                SidebarButton(
                    tab: tab,
                    isSelected: selectedTab == tab
                ) {
                    // Плавная пружинная анимация при клике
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
                    Text(fdaManager.hasFullDiskAccess ? "Full Disk Access активен" : "Открыть Full Disk Access")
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
        // Чуть более плотное стекло для сайдбара
        .background(Color.black.opacity(0.15))
    }
    
    // MARK: - Правая рабочая область
    private var mainContentView: some View {
        VStack {
            // Пока тут заглушки, дальше заменим их на реальные модули
            switch selectedTab {
            case .cleaner:
                PlaceholderModuleView(
                    title: "Системный мусор",
                    subtitle: "Безопасное сканирование кэшей, логов и временных файлов",
                    icon: "sparkles",
                    color: selectedTab.accentColor
                )
            case .uninstaller:
                UninstallerView(accentColor: selectedTab.accentColor)
            case .startup:
                PlaceholderModuleView(
                    title: "Автозагрузка",
                    subtitle: "Управление LaunchAgents, Daemons и фоновыми задачами",
                    icon: "bolt.circle",
                    color: selectedTab.accentColor
                )
            case .settings:
                SettingsView(settings: settingsManager, accentColor: selectedTab.accentColor)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

// MARK: - Компонент кнопки в боковом меню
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
                
                Text(tab.rawValue)
                    .font(.system(size: 13, weight: isSelected ? .semibold : .medium))
                    .foregroundColor(isSelected ? .white : .white.opacity(0.75))
                
                Spacer()
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 8)
            .background(
                RoundedRectangle(cornerRadius: 10)
                    .fill(isSelected ? Color.white.opacity(0.12) : Color.clear)
            )
            // Тонкая стеклянная обводка для активного пункта
            .overlay(
                RoundedRectangle(cornerRadius: 10)
                    .stroke(isSelected ? Color.white.opacity(0.2) : Color.clear, lineWidth: 1)
            )
        }
        .buttonStyle(.plain) // Убираем стандартную серую рамку кнопок macOS
    }
}

// MARK: - Временная карточка-заглушка для модулей
struct PlaceholderModuleView: View {
    let title: String
    let subtitle: String
    let icon: String
    let color: Color
    
    var body: some View {
        VStack(spacing: 20) {
            Image(systemName: icon)
                .font(.system(size: 56))
                .foregroundStyle(
                    LinearGradient(colors: [color, .white], startPoint: .topLeading, endPoint: .bottomTrailing)
                )
                .shadow(color: color.opacity(0.5), radius: 20)
            
            VStack(spacing: 8) {
                Text(title)
                    .font(.system(size: 28, weight: .bold))
                    .foregroundColor(.white)
                
                Text(subtitle)
                    .font(.system(size: 14))
                    .foregroundColor(.white.opacity(0.65))
            }
            
            Button(action: {
                print("Запуск \(title)")
            }) {
                Text("Сканировать")
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundColor(.white)
                    .padding(.horizontal, 32)
                    .padding(.vertical, 12)
                    .background(
                        Capsule()
                            .fill(color.opacity(0.8))
                    )
                    .overlay(
                        Capsule()
                            .stroke(Color.white.opacity(0.3), lineWidth: 1)
                    )
                    .shadow(color: color.opacity(0.4), radius: 10, y: 5)
            }
            .buttonStyle(.plain)
            .padding(.top, 10)
        }
        .padding(40)
        // Эффект стеклянной карточки по центру
        .background(Color.white.opacity(0.04))
        .cornerRadius(24)
        .overlay(
            RoundedRectangle(cornerRadius: 24)
                .stroke(Color.white.opacity(0.12), lineWidth: 1)
        )
    }
}
