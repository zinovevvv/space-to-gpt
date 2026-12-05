import AppKit

/// Space to GPT: a global shortcut (default ⌥Space, changeable) toggles a floating
/// panel running chatgpt.com, in the spirit of ChatGPT Classic's companion chat.
///
/// If the shortcut is the same as ChatGPT's Show Mini shortcut, Show Mini is unbound
/// (through `ShowMiniController`) while this feature is on, so the two don't fight.
@MainActor
final class QuickChatFeature: Feature {
    let id = "miniChat" // pre-rename id; persisted, keep
    var title: String { "Enable Global Shortcut" }
    private(set) var isEnabled = false

    private let log = Log.make("QuickChat")
    private let showMini: ShowMiniController
    private var shortcut = Shortcut.load()
    private var hotKey: GlobalHotKey?
    private lazy var chat = QuickChatWindows()
    private let recorder = ShortcutRecorderWindow()

    init(showMini: ShowMiniController) {
        self.showMini = showMini
    }

    func enable() throws {
        guard !isEnabled else { return }
        try showMini.set(.quickChatShortcut, active: showMini.conflicts(with: shortcut))
        do {
            try registerHotKey()
        } catch {
            try? showMini.set(.quickChatShortcut, active: false)
            throw error
        }
        isEnabled = true
        if recorder.isOpen { suspendHotKey() }
        chat.preloadFirstWindow()
        log.info("Enabled with shortcut \(self.shortcut.displayString, privacy: .public)")
    }

    func disable() {
        isEnabled = false
        suspendHotKey()
        chat.stopPreloading()
        try? showMini.set(.quickChatShortcut, active: false)
        log.info("Disabled")
    }

    private func registerHotKey() throws {
        hotKey?.unregister()
        hotKey = try GlobalHotKey(shortcut) { [weak self] in self?.toggleWindows() }
    }

    func showWindows() { chat.show() }

    func toggleWindows() { chat.toggle() }

    var hasVisibleWindows: Bool { chat.hasVisibleWindows }
    var shortcutLabel: String? { isEnabled ? shortcut.displayString : nil }
    func openWindow() { chat.openWindow() }
    func signOut() { chat.signOut() }

    private func suspendHotKey() {
        hotKey?.unregister()
        hotKey = nil
    }

    func showSettings(options: SettingsOptions) {
        if recorder.isOpen { return recorder.bringToFront() }
        suspendHotKey()
        let previous = shortcut
        let previousResetSize = chat.resetSizeShortcut
        let previousMaximize = chat.maximizeShortcut
        recorder.show(current: shortcut, resetSize: chat.resetSizeShortcut, maximize: chat.maximizeShortcut,
                      miniShortcut: showMini.userShortcutDescription, options: options, onChange: { [weak self] new in
            self?.shortcut = new
        }, onResetSizeChange: { [weak self] new in
            self?.chat.resetSizeShortcut = new
            new.saveAsResetSize()
        }, onMaximizeChange: { [weak self] new in
            self?.chat.maximizeShortcut = new
            new.saveAsMaximize()
        }, onClose: { [weak self] in
            guard let self else { return }
            guard self.isEnabled else {
                // Turned off while recording: keep the choice; the next enable() registers it.
                self.shortcut.save()
                return
            }
            do {
                try self.registerHotKey()
                try self.showMini.set(.quickChatShortcut, active: self.showMini.conflicts(with: self.shortcut))
                self.shortcut.save()
                self.log.info("Shortcut changed to \(self.shortcut.displayString, privacy: .public)")
                self.showMini.offerRestartIfNeeded()
            } catch {
                self.log.error("Shortcut rejected: \(error.localizedDescription, privacy: .public)")
                self.shortcut = previous
                // Keep the shortcuts distinct after reverting.
                if self.chat.resetSizeShortcut == previous {
                    self.chat.resetSizeShortcut = previousResetSize
                    previousResetSize.saveAsResetSize()
                }
                if self.chat.maximizeShortcut == previous {
                    self.chat.maximizeShortcut = previousMaximize
                    previousMaximize.saveAsMaximize()
                }
                self.shortcut.save()
                try? self.registerHotKey()
                NSApp.activate()
                NSAlert(error: error).runModal()
            }
        })
    }
}
