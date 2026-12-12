//
//  AppDelegate.swift
//  HostTemplate
//
//  Created by Merlin Dumbledore on 11/12/26.
//

import Cocoa

@main
class AppDelegate: NSObject, NSApplicationDelegate {

    /// The template's own name, which the compiled storyboard bakes into the
    /// window title and the application menu. A nib is a keyed archive, so the
    /// name cannot be substituted there the way the welcome page is; it is
    /// replaced at launch, once the bundle says which conversion this is.
    private let placeholder = "HostTemplate"

    func applicationDidFinishLaunching(_ notification: Notification) {
        let name = displayName
        rename(in: NSApp.mainMenu, to: name)
        for window in NSApp.windows {
            window.title = window.title.replacingOccurrences(of: placeholder, with: name)
        }
    }

    /// The name the assembly writes over the template's own: `CFBundleDisplayName`
    /// when it is there, `CFBundleName` when it is not. The template run from its
    /// own build folder has neither overridden, so it keeps its name.
    private var displayName: String {
        let info = Bundle.main.infoDictionary
        for key in ["CFBundleDisplayName", "CFBundleName"] {
            if let name = info?[key] as? String, !name.isEmpty { return name }
        }
        return placeholder
    }

    /// Titles only: the menu's structure, key equivalents and actions were laid
    /// out by the storyboard and must survive the rename untouched.
    private func rename(in menu: NSMenu?, to name: String) {
        guard let menu else { return }
        menu.title = menu.title.replacingOccurrences(of: placeholder, with: name)
        for item in menu.items {
            item.title = item.title.replacingOccurrences(of: placeholder, with: name)
            rename(in: item.submenu, to: name)
        }
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
        return true
    }

}
