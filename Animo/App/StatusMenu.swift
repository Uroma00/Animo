import AppKit
import SwiftUI

/// The menu bar icon: a miniature of Animo's mark.
final class StatusMenu: NSObject, NSMenuDelegate {
    private let app: AppState
    private let onOpen: (IslandPage) -> Void
    private let onSettings: () -> Void
    private var item: NSStatusItem?

    init(app: AppState, onOpen: @escaping (IslandPage) -> Void, onSettings: @escaping () -> Void) {
        self.app = app
        self.onOpen = onOpen
        self.onSettings = onSettings
    }

    var isVisible = false {
        didSet {
            guard isVisible != oldValue else { return }
            if isVisible {
                let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
                item.button?.image = Self.icon
                item.button?.setAccessibilityLabel(Brand.name)
                let menu = NSMenu()
                menu.delegate = self
                item.menu = menu
                self.item = item
            } else if let item {
                NSStatusBar.system.removeStatusItem(item)
                self.item = nil
            }
        }
    }

    static let icon: NSImage = {
        let size = NSSize(width: 18, height: 18)
        let image = NSImage(size: size, flipped: true) { bounds in
            let width: CGFloat = 16
            let rect = CGRect(x: (bounds.width - width) / 2, y: (bounds.height - width / BrandMark.aspect) / 2, width: width, height: width / BrandMark.aspect)
            NSColor.black.setFill()
            NSBezierPath(cgPath: BrandMark().path(in: rect).cgPath).fill()
            return true
        }
        image.isTemplate = true
        return image
    }()

    func menuNeedsUpdate(_ menu: NSMenu) {
        menu.removeAllItems()
        for page in IslandPage.tabs {
            let entry = NSMenuItem(title: page.title, action: #selector(openPage(_:)), keyEquivalent: "")
            entry.target = self
            entry.representedObject = page.rawValue
            entry.image = NSImage(systemSymbolName: page.symbol, accessibilityDescription: nil)
            menu.addItem(entry)
        }
        menu.addItem(.separator())

        let timers = NSMenuItem(title: app.timer.isActive ? "Timer running: \(TimerStore.clock(app.timer.secondsLeft))" : "Start Timer", action: nil, keyEquivalent: "")
        timers.image = NSImage(systemSymbolName: "timer", accessibilityDescription: nil)
        let submenu = NSMenu()
        if app.timer.isActive {
            submenu.addItem(entry("Cancel", #selector(cancelTimer)))
        } else {
            for minutes in [1, 5, 10, 15, 25, 45, 60] {
                let choice = entry("\(minutes) min", #selector(startTimer(_:)))
                choice.tag = minutes
                submenu.addItem(choice)
            }
        }
        timers.submenu = submenu
        menu.addItem(timers)

        let awake = entry("Keep Display Awake", #selector(toggleAwake))
        awake.image = NSImage(systemSymbolName: "cup.and.heat.waves.fill", accessibilityDescription: nil)
        awake.state = app.controls.isAwake ? .on : .off
        menu.addItem(awake)

        menu.addItem(.separator())
        let settings = entry("Settings…", #selector(openSettings))
        settings.keyEquivalent = ","
        menu.addItem(settings)
        let quit = NSMenuItem(title: "Quit \(Brand.name)", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
        menu.addItem(quit)
    }

    private func entry(_ title: String, _ action: Selector) -> NSMenuItem {
        let entry = NSMenuItem(title: title, action: action, keyEquivalent: "")
        entry.target = self
        return entry
    }

    @objc private func openPage(_ sender: NSMenuItem) {
        if let raw = sender.representedObject as? String, let page = IslandPage(rawValue: raw) { onOpen(page) }
    }

    @objc private func startTimer(_ sender: NSMenuItem) { app.timer.start(minutes: Double(sender.tag)) }
    @objc private func cancelTimer() { app.timer.cancel() }
    @objc private func toggleAwake() { app.controls.onAwake() }
    @objc private func openSettings() { onSettings() }
}
