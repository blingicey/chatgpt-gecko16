//
//  AppMode.swift
//  Single-site app mode on top of Reynard (ChatGPT / Claude variants).
//  The home URL is stamped into Info.plist (AppModeHomeURL) at packaging time.
//

import Foundation

enum AppMode {
    static let homeURL: String =
        (Bundle.main.object(forInfoDictionaryKey: "AppModeHomeURL") as? String) ?? "https://chatgpt.com/"
}
