//
//  AppDelegateAndWindowHelpers.swift
//  Clean Mac
//
//  Created by driz on 05.12.2026.
//

import Foundation
import AppKit
import SwiftUI

// Делегат приложения: полный выход при закрытии последнего окна и настройка дабл-клика по шапке
final class AppDelegate: NSObject, NSApplicationDelegate, NSWindowDelegate {
    private var savedFrameBeforeZoom: NSRect?
    
    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
        return true
    }
    
    func applicationDidBecomeActive(_ notification: Notification) {
        for window in NSApplication.shared.windows {
            if window.delegate == nil {
                window.delegate = self
            }
            enableTitlebarDoubleClickZoom(for: window)
        }
    }
    
    // Настраиваем поведение двойного клика по заголовку/шапке: разворачиваем в пределах visibleFrame (без fullscreen)
    func enableTitlebarDoubleClickZoom(for window: NSWindow) {
        window.collectionBehavior.remove(.fullScreenPrimary)
        UserDefaults.standard.set("Zoom", forKey: "AppleActionOnDoubleClick")
    }
    
    func windowShouldZoom(_ window: NSWindow, toFrame newFrame: NSRect) -> Bool {
        guard let screen = window.screen ?? NSScreen.main else { return true }
        let visible = screen.visibleFrame
        
        // Проверяем, развернуто ли окно уже почти на весь visibleFrame
        let isAlreadyMaximized =
            abs(window.frame.origin.x - visible.origin.x) < 4 &&
            abs(window.frame.origin.y - visible.origin.y) < 4 &&
            abs(window.frame.width - visible.width) < 4 &&
            abs(window.frame.height - visible.height) < 4
        
        if isAlreadyMaximized, let previous = savedFrameBeforeZoom {
            window.setFrame(previous, display: true, animate: true)
            savedFrameBeforeZoom = nil
            return false
        } else {
            savedFrameBeforeZoom = window.frame
            window.setFrame(visible, display: true, animate: true)
            return false
        }
    }
}

// View-модификатор для дабл-клика по кастомной шапке внутри SwiftUI
struct HeaderDoubleClickZoomModifier: ViewModifier {
    @State private var savedFrame: NSRect?
    
    func body(content: Content) -> some View {
        content
            .onTapGesture(count: 2) {
                toggleMaximizeWindow()
            }
    }
    
    private func toggleMaximizeWindow() {
        guard let window = NSApplication.shared.keyWindow ?? NSApplication.shared.windows.first,
              let screen = window.screen ?? NSScreen.main else { return }
        
        let visible = screen.visibleFrame
        let current = window.frame
        
        let isMaximized =
            abs(current.origin.x - visible.origin.x) < 4 &&
            abs(current.origin.y - visible.origin.y) < 4 &&
            abs(current.width - visible.width) < 4 &&
            abs(current.height - visible.height) < 4
        
        if isMaximized, let prev = savedFrame {
            window.setFrame(prev, display: true, animate: true)
            savedFrame = nil
        } else {
            savedFrame = current
            window.setFrame(visible, display: true, animate: true)
        }
    }
}

extension View {
    func maximizeWindowOnDoubleClick() -> some View {
        modifier(HeaderDoubleClickZoomModifier())
    }
}

// Безопасное удаление: сначала пробуем в Корзину через FileManager, при ошибке прав - запрашиваем права администратора
enum PrivilegedFileRemover {
    static func removeItemSafely(at url: URL) throws {
        let fm = FileManager.default
        guard fm.fileExists(atPath: url.path) else { return }
        
        do {
            try fm.trashItem(at: url, resultingItemURL: nil)
        } catch {
            let nsError = error as NSError
            let needsAdmin = nsError.code == NSFileWriteNoPermissionError ||
                             nsError.code == NSFileWriteFileExistsError ||
                             nsError.domain == NSPOSIXErrorDomain
            if needsAdmin {
                try removeWithAdminPrivileges(at: url)
            } else {
                throw error
            }
        }
    }
    
    static func removeWithAdminPrivileges(at url: URL) throws {
        let escapedPath = url.path.replacingOccurrences(of: "\"", with: "\\\"")
        let shellCommand = "rm -rf \"\(escapedPath)\""
        let appleScriptSource = "do shell script \"\(shellCommand.replacingOccurrences(of: "\\", with: "\\\\").replacingOccurrences(of: "\"", with: "\\\""))\" with administrator privileges"

        var errorDict: NSDictionary?
        guard let script = NSAppleScript(source: appleScriptSource) else {
            throw NSError(domain: "CleanMac.PrivilegedRemover", code: -1, userInfo: [NSLocalizedDescriptionKey: LanguageManager.tr("uninstaller.applescript_create_failed")])
        }

        _ = script.executeAndReturnError(&errorDict)
        if let errorDict = errorDict {
            let message = (errorDict[NSAppleScript.errorMessage] as? String) ?? LanguageManager.tr("uninstaller.admin_auth_failed_or_denied")
            throw NSError(domain: "CleanMac.PrivilegedRemover", code: -2, userInfo: [NSLocalizedDescriptionKey: message])
        }
    }
}
