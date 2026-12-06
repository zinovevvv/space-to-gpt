import AppKit
import WebKit

@MainActor
final class QuickChatWindows {
    /// Least recently focused first, so restoring the group also restores its stacking order.
    private var windows: [QuickChatController] = []
    private var isHiding = false
    private var keepsWindowPreloaded = false

    var resetSizeShortcut = Shortcut.loadResetSize() {
        didSet { windows.forEach { $0.resetSizeShortcut = resetSizeShortcut } }
    }

    var maximizeShortcut = Shortcut.loadMaximize() {
        didSet { windows.forEach { $0.maximizeShortcut = maximizeShortcut } }
    }

    var hasVisibleWindows: Bool { windows.contains(where: { $0.isVisibleOnActiveSpace }) }

    func toggle() {
        if hasVisibleWindows {
            hideAll()
        } else {
            show()
        }
    }

    func show() {
        guard let front = windows.last else {
            openWindow()
            return
        }
        for window in windows.dropLast() { window.show(focused: false) }
        front.show()
    }

    func preloadFirstWindow() {
        keepsWindowPreloaded = true
        guard windows.isEmpty else { return }
        makeWindow(request: nil).preload()
    }

    func openWindow(request: URLRequest? = nil) {
        if request == nil, let first = windows.first, first.isPreloaded {
            first.show()
            return
        }
        for window in windows where !window.isVisibleOnActiveSpace { window.show(focused: false) }
        makeWindow(request: request).show()
    }

    private func makeWindow(request: URLRequest?) -> QuickChatController {
        let window = QuickChatController(cascadeFrom: windows.last?.frame, initialRequest: request)
        window.resetSizeShortcut = resetSizeShortcut
        window.maximizeShortcut = maximizeShortcut
        window.onNewWindow = { [weak self] in self?.openWindow() }
        window.onCycleWindows = { [weak self, weak window] in
            if let window { self?.cycleWindows(from: window) }
        }
        window.onOpenLinkInNewWindow = { [weak self] request in self?.openWindow(request: request) }
        window.onCancel = { [weak self] in self?.hideAll() }
        window.onClose = { [weak self, weak window] in
            if let window { self?.close(window) }
        }
        window.onFocus = { [weak self, weak window] in
            guard let self, !isHiding, let window,
                  let index = windows.firstIndex(where: { $0 === window }) else { return }
            windows.remove(at: index)
            windows.append(window)
        }
        window.canReclaimFocus = { [weak self, weak window] in
            guard let self, !isHiding, let window else { return false }
            return windows.last === window
        }
        windows.append(window)
        return window
    }

    private func cycleWindows(from current: QuickChatController) {
        // Use a stable order: focusing a window moves it to the end of `windows`.
        let visible = windows.filter(\.isVisibleOnActiveSpace).sorted { $0.windowNumber < $1.windowNumber }
        guard visible.count > 1, let index = visible.firstIndex(where: { $0 === current }) else { return }
        visible[(index + 1) % visible.count].focusIfVisible()
    }

    private func hideAll() {
        isHiding = true
        defer { isHiding = false }
        let focused = windows.first { $0.isFocused }
        for window in windows where window !== focused { window.hide(restoreFocus: false) }
        focused?.hide(restoreFocus: true)
    }

    private func close(_ window: QuickChatController) {
        let wasFocused = window.isFocused
        windows.removeAll { $0 === window }
        if wasFocused && windows.isEmpty { window.hide(restoreFocus: true) }
        window.tearDown()
        if wasFocused { windows.last?.focusIfVisible() }
        if keepsWindowPreloaded, windows.isEmpty { preloadFirstWindow() }
    }

    func stopPreloading() {
        keepsWindowPreloaded = false
        guard let first = windows.first, first.isPreloaded else { return }
        close(first)
    }

    func signOut() {
        let store = WKWebsiteDataStore.default()
        store.removeData(ofTypes: WKWebsiteDataStore.allWebsiteDataTypes(), modifiedSince: .distantPast) { [weak self] in
            MainActor.assumeIsolated {
                self?.windows.forEach { $0.returnToChat() }
            }
        }
    }
}
