//
//  MacVPN_SSTPApp.swift
//  MacVPN-SSTP
//
//  Created by even on 2025/11/28.
//

import SwiftUI

final class AppDelegate: NSObject, NSApplicationDelegate {
    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
        true
    }

    func applicationWillTerminate(_ notification: Notification) {
        SSTPManager.shared.cleanupConnection()
    }
}

@main
struct MacVPN_SSTPApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate

    var body: some Scene {
        WindowGroup {
            ContentView()
        }
    }
}
