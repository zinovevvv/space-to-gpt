import AppKit
import UniformTypeIdentifiers
import WebKit

/// Holds files selected before the site's upload control is available.
@MainActor
final class QuickChatAttachments: NSView {
    private weak var webView: WKWebView?
    private let initialURL: URL
    private var files: [URL] = []
    private var destination: URL?
    private var transfer: Task<Void, Never>?
    private var picker: NSOpenPanel?
    private let status = NSTextField(labelWithString: "")
    private let attach = NSButton(title: "Attach Files…", target: nil, action: nil)
    private let cancel = NSButton(title: "Clear", target: nil, action: nil)

    init(webView: WKWebView, initialURL: URL) {
        self.webView = webView
        self.initialURL = initialURL
        super.init(frame: .zero)
        registerForDraggedTypes([.fileURL])
        attach.target = self
        attach.action = #selector(chooseFiles)
        attach.toolTip = "Select files or drop them on this row"
        cancel.target = self
        cancel.action = #selector(clear)
        for button in [attach, cancel] {
            button.controlSize = .small
            button.bezelStyle = .rounded
        }
        status.font = .systemFont(ofSize: NSFont.smallSystemFontSize)
        status.textColor = .secondaryLabelColor
        status.lineBreakMode = .byTruncatingMiddle
        status.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        status.setAccessibilityLabel("Attachments")
        let row = NSStackView(views: [attach, status, cancel])
        row.translatesAutoresizingMaskIntoConstraints = false
        row.spacing = 6
        addSubview(row)
        NSLayoutConstraint.activate([
            row.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 8),
            row.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -8),
            row.topAnchor.constraint(equalTo: topAnchor, constant: 2),
            row.bottomAnchor.constraint(equalTo: bottomAnchor, constant: -2),
        ])
        updateStatus("")
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError() }

    @objc private func chooseFiles() {
        guard picker == nil, let window, let route = currentDestination else { return }
        let dialog = NSOpenPanel()
        dialog.allowsMultipleSelection = true
        dialog.canChooseDirectories = false
        picker = dialog
        dialog.beginSheetModal(for: window) { [weak self] response in
            guard let self else { return }
            picker = nil
            if response == .OK, currentDestination == route { enqueue(dialog.urls, for: route) }
        }
    }

    override func draggingEntered(_ sender: any NSDraggingInfo) -> NSDragOperation {
        currentDestination != nil && !draggedFiles(sender).isEmpty ? .copy : []
    }

    override func performDragOperation(_ sender: any NSDraggingInfo) -> Bool {
        guard let route = currentDestination else { return false }
        return enqueue(draggedFiles(sender), for: route)
    }

    private func draggedFiles(_ sender: any NSDraggingInfo) -> [URL] {
        sender.draggingPasteboard.readObjects(
            forClasses: [NSURL.self], options: [.urlReadingFileURLsOnly: true]) as? [URL] ?? []
    }

    @discardableResult
    private func enqueue(_ urls: [URL], for route: URL) -> Bool {
        let regularFiles = urls.filter {
            $0.isFileURL && (try? $0.resourceValues(forKeys: [.isRegularFileKey]).isRegularFile) == true
        }
        guard !regularFiles.isEmpty else { return false }
        if destination != route { clear() }
        destination = route
        for file in regularFiles where !files.contains(file) { files.append(file) }
        updateStatus("Waiting for ChatGPT")
        startTransfer()
        return true
    }

    @objc func clear() {
        transfer?.cancel()
        files.removeAll()
        destination = nil
        updateStatus("")
    }

    private var currentDestination: URL? {
        guard var url = URLComponents(url: webView?.url ?? initialURL, resolvingAgainstBaseURL: false),
              url.scheme == "https", ["chatgpt.com", "www.chatgpt.com"].contains(url.host),
              url.port == nil, url.user == nil, !url.path.hasPrefix("/auth") else { return nil }
        url.fragment = nil
        return url.url
    }

    private func updateStatus(_ message: String) {
        let names = files.map(\.lastPathComponent).joined(separator: ", ")
        status.stringValue = files.isEmpty ? message : "\(message) — \(names)"
        status.toolTip = status.stringValue
        cancel.isHidden = files.isEmpty
    }

    private enum TransferError: Error {
        case chatChanged
    }

    private func startTransfer() {
        guard transfer == nil, let route = destination, !files.isEmpty else { return }
        transfer = Task { [weak self] in
            guard let self else { return }
            defer {
                transfer = nil
                if Task.isCancelled, destination != nil, !files.isEmpty { startTransfer() }
            }
            await deliver(to: route)
        }
    }

    private func deliver(to route: URL) async {
        let deadline = ContinuousClock.now + .seconds(20)
        while !Task.isCancelled, let file = files.first {
            guard currentDestination == route else {
                files.removeAll()
                destination = nil
                updateStatus("Attachments cleared after the chat changed")
                return
            }
            do {
                if try await page("return !!upload && (inputs.length > 0 || !!picker);", route: route) {
                    try Task.checkCancellation()
                    updateStatus("Handing off to ChatGPT")
                    if try await send(file, to: route) {
                        guard !Task.isCancelled else { return }
                        files.removeFirst()
                        updateStatus(files.isEmpty ? "" : "Waiting for ChatGPT")
                        continue
                    }
                    break
                }
            } catch is CancellationError {
                return
            } catch {
                guard !Task.isCancelled else { return }
                if currentDestination != route {
                    files.removeAll()
                    destination = nil
                    updateStatus("Attachments cleared after the chat changed")
                } else {
                    updateStatus("Couldn’t attach automatically. Use + in ChatGPT")
                }
                return
            }
            if ContinuousClock.now >= deadline { break }
            try? await Task.sleep(for: .milliseconds(300))
        }
        if !Task.isCancelled, !files.isEmpty { updateStatus("Couldn’t attach automatically. Use + in ChatGPT") }
    }

    private func send(_ file: URL, to route: URL) async throws -> Bool {
        let handle = try FileHandle(forReadingFrom: file)
        defer { try? handle.close() }
        let id = UUID().uuidString
        do {
            while let chunk = try await Task.detached(operation: {
                try handle.read(upToCount: 384 * 1024)
            }).value, !chunk.isEmpty {
                try Task.checkCancellation()
                guard try await page("""
                    const chunks = (globalThis.spaceToGPTUploads ??= new Map());
                    if (!chunks.has(id)) chunks.set(id, []);
                    chunks.get(id).push(Uint8Array.from(atob(data), char => char.charCodeAt(0)));
                    return true;
                    """, route: route, arguments: ["id": id, "data": chunk.base64EncodedString()]) else {
                    throw TransferError.chatChanged
                }
            }
            try Task.checkCancellation()
            let mime = UTType(filenameExtension: file.pathExtension)?.preferredMIMEType ?? ""
            let delivered = try await page("""
                const chunks = globalThis.spaceToGPTUploads?.get(id) ?? [];
                globalThis.spaceToGPTUploads?.delete(id);
                if (!upload) return false;
                const selection = new DataTransfer();
                selection.items.add(new File(chunks, name, {type: mime}));
                const input = inputs.find(item => !item.accept.trim()) ?? inputs.find(item =>
                    item.accept.toLowerCase().split(',').map(value => value.trim()).some(type =>
                        type.startsWith('.') ? name.toLowerCase().endsWith(type)
                            : type.endsWith('/*') ? mime.startsWith(type.slice(0, -1))
                            : mime === type
                    )
                );
                if (input) {
                    input.files = selection.files;
                    input.dispatchEvent(new Event('change', {bubbles: true}));
                    return true;
                }
                if (!picker) return false;
                return !editor.dispatchEvent(new DragEvent('drop', {
                    bubbles: true, cancelable: true, composed: true, dataTransfer: selection
                }));
                """, route: route, arguments: ["id": id, "name": file.lastPathComponent, "mime": mime])
            if !delivered { await discardBufferedFile(id) }
            return delivered
        } catch {
            await discardBufferedFile(id)
            throw error
        }
    }

    private func discardBufferedFile(_ id: String) async {
        _ = try? await webView?.callAsyncJavaScript(
            "globalThis.spaceToGPTUploads?.delete(id)", arguments: ["id": id],
            contentWorld: .defaultClient)
    }

    private func page(_ body: String, route: URL, arguments: [String: Any] = [:]) async throws -> Bool {
        guard let webView else { return false }
        var parameters = arguments
        parameters["expectedURL"] = route.absoluteString
        let result = try await webView.callAsyncJavaScript("""
            const here = new URL(location.href);
            here.hash = '';
            if (here.href !== expectedURL) return false;
            const editor = document.querySelector('#prompt-textarea');
            const upload = editor?.getClientRects().length && editor.isContentEditable
                ? (editor.closest('form') ?? editor.closest('[data-type="unified-composer"]')) : null;
            const inputs = [...(upload?.querySelectorAll('input[type=file]:not(:disabled)') ?? [])];
            const picker = upload?.querySelector('button[data-testid="composer-plus-btn"]:not(:disabled)');
            \(body)
            """, arguments: parameters, contentWorld: .defaultClient)
        return result as? Bool == true
    }
}
