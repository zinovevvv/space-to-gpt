import AppKit

@MainActor
final class SettingsOptions: NSStackView {
    private let manager: FeatureManager
    private let downloads = QuickChatDownloads.shared
    private let globalShortcut = NSButton(checkboxWithTitle: "Enable Global Shortcut", target: nil, action: nil)
    private let showMini = NSButton(checkboxWithTitle: "Disable ChatGPT Show Mini Shortcut", target: nil, action: nil)
    private let destination = NSPopUpButton(frame: .zero, pullsDown: false)
    let shortcutToggles = NSStackView()
    private let folder = NSTextField(labelWithString: "")

    init(manager: FeatureManager) {
        self.manager = manager
        super.init(frame: .zero)
        orientation = .vertical
        alignment = .leading
        spacing = 8

        globalShortcut.target = self
        globalShortcut.action = #selector(toggleGlobalShortcut)
        showMini.target = self
        showMini.action = #selector(toggleShowMini)
        shortcutToggles.orientation = .vertical
        shortcutToggles.alignment = .leading
        shortcutToggles.spacing = 6
        shortcutToggles.addArrangedSubview(globalShortcut)
        shortcutToggles.addArrangedSubview(showMini)

        let title = NSTextField(labelWithString: "Downloads")
        title.font = .boldSystemFont(ofSize: NSFont.systemFontSize)
        addArrangedSubview(title)

        destination.addItems(withTitles: ["Downloads", "Choose Folder…", "Ask Every Time"])
        destination.target = self
        destination.action = #selector(changeDestination)
        destination.setAccessibilityLabel("Save files to")
        let row = NSStackView(views: [NSTextField(labelWithString: "Save files to"), destination])
        addArrangedSubview(row)
        folder.font = .systemFont(ofSize: NSFont.smallSystemFontSize)
        folder.textColor = .secondaryLabelColor
        folder.lineBreakMode = .byTruncatingMiddle
        addArrangedSubview(folder)
        folder.widthAnchor.constraint(lessThanOrEqualTo: widthAnchor).isActive = true

        let signOut = NSButton(title: "Sign Out of Space to GPT…", target: self, action: #selector(confirmSignOut))
        addArrangedSubview(signOut)
        refresh()
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError() }

    func refresh() {
        globalShortcut.state = manager.chatPanel.isEnabled ? .on : .off
        let mini = manager.disableShowMini
        showMini.state = mini.isChecked ? .on : .off
        showMini.isEnabled = mini.canToggle
        showMini.toolTip = mini.statusText
        showMini.isHidden = !mini.chatGPTInstalled
        let folderChoice = downloads.customFolder == nil ? 0 : 1
        destination.selectItem(at: downloads.askEveryTime ? 2 : folderChoice)
        folder.isHidden = downloads.askEveryTime || downloads.customFolder == nil
        folder.stringValue = downloads.customFolder?.path(percentEncoded: false) ?? ""
        folder.toolTip = folder.stringValue
    }

    @objc private func toggleGlobalShortcut() {
        manager.toggle(manager.chatPanel)
        refresh()
    }

    @objc private func toggleShowMini() {
        manager.toggle(manager.disableShowMini)
        refresh()
    }

    @objc private func changeDestination() {
        switch destination.indexOfSelectedItem {
        case 0:
            downloads.customFolder = nil
            downloads.askEveryTime = false
        case 1:
            let panel = NSOpenPanel()
            panel.canChooseFiles = false
            panel.canChooseDirectories = true
            panel.canCreateDirectories = true
            panel.directoryURL = downloads.downloadFolder
            if panel.runModal() == .OK, let url = panel.url {
                downloads.customFolder = url
                downloads.askEveryTime = false
            }
        default:
            downloads.askEveryTime = true
        }
        refresh()
    }

    @objc private func confirmSignOut() {
        guard let window else { return }
        let alert = NSAlert()
        alert.messageText = "Sign out of Space to GPT?"
        alert.informativeText = "This clears ChatGPT website data in this app and signs out all its windows."
        alert.addButton(withTitle: "Cancel")
        let signOut = alert.addButton(withTitle: "Sign Out")
        signOut.hasDestructiveAction = true
        alert.beginSheetModal(for: window) { [weak self] response in
            if response == .alertSecondButtonReturn { self?.manager.chatPanel.signOut() }
        }
    }
}
