//
//  AppMode.swift
//  Single-site app mode on top of Reynard (ChatGPT / Claude variants).
//  The home URL is stamped into Info.plist (AppModeHomeURL) at packaging time.
//

import Foundation

enum AppMode {
    // Single-site app mode switch. When true the browser chrome (address bar, toolbars,
    // tab bar, homepage) is never shown, page zoom gestures are off, and a pop-up tab
    // gets a small close button instead.
    static let isEnabled = true
    
    static let homeURL: String =
        (Bundle.main.object(forInfoDictionaryKey: "AppModeHomeURL") as? String) ?? "https://chatgpt.com/"
}
