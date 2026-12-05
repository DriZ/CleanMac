//
//  Clean_MacApp.swift
//  Clean Mac
//
//  Created by driz on 05.12.2026.
//

import SwiftUI

@main
struct Clean_MacApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) var appDelegate
    var body: some Scene {
        WindowGroup {
            ContentView()
        }
            .windowStyle(.hiddenTitleBar)
    }
}
