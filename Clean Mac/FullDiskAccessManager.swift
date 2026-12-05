//
//  FullDiskAccessManager.swift
//  Clean Mac
//
//  Created by driz on 05.12.2026.
//

import Foundation
import AppKit
import Combine

@MainActor
final class FullDiskAccessManager: ObservableObject {
    @Published var hasFullDiskAccess: Bool = false
    
    init() {
        refreshStatus()
    }
    
    func refreshStatus() {
        hasFullDiskAccess = Self.checkFullDiskAccess()
    }
    
    func openSystemSettings() {
        let urlString = "x-apple.systempreferences:com.apple.preference.security?Privacy_AllFiles"
        if let url = URL(string: urlString) {
            NSWorkspace.shared.open(url)
        }
    }
    
    nonisolated static func checkFullDiskAccess() -> Bool {
        let fm = FileManager.default
        let home = fm.homeDirectoryForCurrentUser
        
        // Проверяем доступ к директориям, защищенным TCC (Full Disk Access)
        let protectedDirs: [URL] = [
            home.appendingPathComponent("Library/Mail"),
            home.appendingPathComponent("Library/Messages"),
            home.appendingPathComponent("Library/Safari"),
            home.appendingPathComponent("Library/Containers/com.apple.Safari")
        ]
        
        for dir in protectedDirs {
            var isDir: ObjCBool = false
            guard fm.fileExists(atPath: dir.path, isDirectory: &isDir), isDir.boolValue else {
                continue
            }
            
            do {
                _ = try fm.contentsOfDirectory(atPath: dir.path)
                // Успешно прочитали защищенную папку - Full Disk Access есть
                return true
            } catch {
                let nsError = error as NSError
                // Код 257 (NSFileReadNoPermissionError) означает, что папки есть, но FDA не выдан
                if nsError.code == NSFileReadNoPermissionError {
                    continue
                }
            }
        }
        
        return false
    }
}
