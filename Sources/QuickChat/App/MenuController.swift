import AppKit

@MainActor
final class MenuController: NSObject, NSMenuDelegate {
    let menu = NSMenu()
    private let manager: FeatureManager
    private lazy var settings = SettingsOptions(manager: manager)

    init(manager: FeatureManager) {
        self.manager = manager
        super.init()
        menu.delegate = self
        menu.autoenablesItems = false
        rebuild()
    }

    func menuNeedsUpdate(_ menu: NSMenu) { rebuild() }

    func showSettings() {
        settings.refresh()
        manager.chatPanel.showSettings(options: settings)
    }

    private func rebuild() {
        menu.removeAllItems()
        let chat = manager.chatPanel
        let action = chat.hasVisibleWindows ? "Hide Chat Windows" : "Show Chat Windows"
        let title = chat.shortcutLabel.map { "\(action)    \($0)" } ?? action
        menu.addItem(ActionMenuItem(title) { [weak chat] in chat?.toggleWindows() })
        menu.addItem(ActionMenuItem("New Chat Window", keyEquivalent: "n") { [weak chat] in chat?.openWindow() })
        menu.addItem(.separator())
        menu.addItem(ActionMenuItem("Open Downloads Folder") { QuickChatDownloads.shared.openFolder() })
        menu.addItem(ActionMenuItem("Settings…", keyEquivalent: ",") { [weak self] in self?.showSettings() })
        if let restart = manager.restartMenuItem() { menu.addItem(restart) }
        menu.addItem(.separator())
        menu.addItem(NSMenuItem(title: "Quit Space to GPT",
                                action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q"))
    }
}
