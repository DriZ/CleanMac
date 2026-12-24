//
//  Clean_MacApp.swift
//  Clean Mac
//
//  Created by driz on 05.12.2026.
//

import SwiftUI

@main
struct Clean_MacApp: App {
    @ObservedObject private var lang = LanguageManager.shared
    @NSApplicationDelegateAdaptor(AppDelegate.self) var appDelegate
    var body: some Scene {
        WindowGroup {
            ContentView()
                .environment(\.locale, lang.activeLocale)
        }
            .windowStyle(.hiddenTitleBar)
    }
}
