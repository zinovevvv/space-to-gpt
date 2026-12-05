import AppKit
import UniformTypeIdentifiers
import WebKit

/// Holds files selected before the site's upload control is available.
@MainActor
final class QuickChatAttachments: NSStackView {
    // ChatGPT's markdown composer has no ID. The legacy editor still uses prompt-textarea.
    static let editorSelector = """
        form[data-chatgpt-composer] [data-composer-markdown][contenteditable="true"],
        #prompt-textarea[contenteditable="true"]
        """

    private weak var webView: WKWebView?
    private let initialURL: URL
    private var files: [URL] = []
    private var temporaryFiles: Set<URL> = []
    private var destination: URL?
    private var transfer: Task<Void, Never>?
    private var picker: NSOpenPanel?
    private let status = NSTextField(labelWithString: "")
    private let attach = AttachmentButton()
    private let cancel = NSButton()

    init(webView: WKWebView, initialURL: URL) {
        self.webView = webView
        self.initialURL = initialURL
        super.init(frame: .zero)
        orientation = .horizontal
        alignment = .centerY
        spacing = 6

        configure(attach, symbol: "paperclip", label: "Attach Files…", action: #selector(chooseFiles))
        configure(cancel, symbol: "xmark.circle", label: "Clear Pending Attachments", action: #selector(clear))
        attach.toolTip = "Attach files, paste with ⌘V, or drop files on the title bar"
        status.font = .systemFont(ofSize: NSFont.smallSystemFontSize)
        status.textColor = .secondaryLabelColor
        status.lineBreakMode = .byTruncatingMiddle
        status.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        status.setAccessibilityLabel("Attachments")
        addArrangedSubview(status)
        addArrangedSubview(cancel)
        addArrangedSubview(attach)
        status.widthAnchor.constraint(lessThanOrEqualToConstant: 220).isActive = true
        updateStatus("")
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError() }

    private func configure(_ button: NSButton, symbol: String, label: String, action: Selector) {
        button.image = NSImage(systemSymbolName: symbol, accessibilityDescription: label)
        button.imagePosition = .imageOnly
        button.isBordered = false
        button.target = self
        button.action = action
        button.toolTip = label
        button.setAccessibilityLabel(label)
        button.widthAnchor.constraint(equalToConstant: 24).isActive = true
        button.heightAnchor.constraint(equalToConstant: 24).isActive = true
    }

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

    func pasteAttachment(from pasteboard: NSPasteboard = .general) -> Bool {
        guard let route = currentDestination else { return false }
        if enqueue(fileURLs(from: pasteboard), for: route) { return true }

        // Rich text can offer an image preview along with the text. Leave that paste to WebKit.
        let textFormats: [NSPasteboard.PasteboardType] = [.string, .rtf, .rtfd, .html]
        guard pasteboard.availableType(from: textFormats) == nil else { return false }
        let jpeg = NSPasteboard.PasteboardType(UTType.jpeg.identifier)
        let pdf = NSPasteboard.PasteboardType(UTType.pdf.identifier)
        let formats: [(NSPasteboard.PasteboardType, String)] = [(.png, "png"), (jpeg, "jpg"), (pdf, "pdf"), (.tiff, "png")]
        guard let (type, ext) = formats.first(where: { pasteboard.types?.contains($0.0) == true }),
              let bytes = pasteboard.data(forType: type) else { return false }
        let data = type == .tiff ? NSBitmapImageRep(data: bytes)?.representation(using: .png, properties: [:]) : bytes
        guard let data, !data.isEmpty else { return false }

        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        let name = ext == "pdf" ? "Pasted document" : "Pasted image"
        let file = folder.appendingPathComponent(name).appendingPathExtension(ext)
        do {
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: false,
                                                    attributes: [.posixPermissions: 0o700])
            try data.write(to: file, options: .atomic)
            if enqueue([file], for: route) {
                temporaryFiles.insert(file)
                return true
            }
        } catch {
            updateStatus("Couldn’t prepare the clipboard attachment")
        }
        try? FileManager.default.removeItem(at: folder)
        return false
    }

    override func draggingEntered(_ sender: any NSDraggingInfo) -> NSDragOperation {
        currentDestination != nil && !fileURLs(from: sender.draggingPasteboard).isEmpty ? .copy : []
    }

    override func performDragOperation(_ sender: any NSDraggingInfo) -> Bool {
        guard let route = currentDestination else { return false }
        return enqueue(fileURLs(from: sender.draggingPasteboard), for: route)
    }

    private func fileURLs(from pasteboard: NSPasteboard) -> [URL] {
        pasteboard.readObjects(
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
        attach.setWaiting(true)
        updateStatus("Waiting for ChatGPT")
        startTransfer()
        return true
    }

    @objc func clear() {
        transfer?.cancel()
        files.removeAll()
        destination = nil
        for file in temporaryFiles { try? FileManager.default.removeItem(at: file.deletingLastPathComponent()) }
        temporaryFiles.removeAll()
        attach.setWaiting(false)
        updateStatus("")
    }

    private var currentDestination: URL? {
        let document = webView?.url
        let target = document?.absoluteString == "about:blank" ? initialURL : (document ?? initialURL)
        guard var url = URLComponents(url: target, resolvingAgainstBaseURL: false),
              url.scheme == "https", ["chatgpt.com", "www.chatgpt.com"].contains(url.host),
              url.port == nil, url.user == nil, !url.path.hasPrefix("/auth") else { return nil }
        url.fragment = nil
        return url.url
    }

    private func updateStatus(_ message: String) {
        let names = files.map(\.lastPathComponent).joined(separator: ", ")
        status.stringValue = files.isEmpty ? message : "\(message) — \(names)"
        status.isHidden = status.stringValue.isEmpty
        status.toolTip = status.stringValue
        cancel.isHidden = files.isEmpty
    }

    private enum TransferError: Error {
        case chatChanged
    }

    private func startTransfer() {
        guard transfer == nil, let route = destination, !files.isEmpty else { return }
        attach.setWaiting(true)
        transfer = Task { [weak self] in
            guard let self else { return }
            defer {
                transfer = nil
                attach.setWaiting(false)
                if Task.isCancelled, destination != nil, !files.isEmpty { startTransfer() }
            }
            await deliver(to: route)
        }
    }

    private func deliver(to route: URL) async {
        let deadline = ContinuousClock.now + .seconds(60)
        while !Task.isCancelled, let file = files.first {
            guard currentDestination == route else {
                clear()
                updateStatus("Attachments cleared after the chat changed")
                return
            }
            do {
                let ready = try? await page("return !!upload && (inputs.length > 0 || !!picker);", route: route)
                if ready == true {
                    try Task.checkCancellation()
                    updateStatus("Handing off to ChatGPT")
                    if try await send(file, to: route) {
                        guard !Task.isCancelled else { return }
                        files.removeFirst()
                        if temporaryFiles.remove(file) != nil {
                            try? FileManager.default.removeItem(at: file.deletingLastPathComponent())
                        }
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
                    clear()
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
        parameters["editorSelector"] = Self.editorSelector
        let result = try await webView.callAsyncJavaScript("""
            const here = new URL(location.href);
            here.hash = '';
            if (here.href !== expectedURL) return false;
            const editor = [...document.querySelectorAll(editorSelector)].find(node =>
                node.isContentEditable && node.getClientRects().length
            );
            const upload = editor?.closest('form[data-chatgpt-composer]') ??
                editor?.closest('form, [data-type="unified-composer"]');
            const inputs = [...(upload?.querySelectorAll('input[type=file]:not(:disabled):not([capture])') ?? [])];
            const picker = upload?.querySelector(
                'button[data-testid="composer-plus-btn"]:not(:disabled), ' +
                '[data-composer-leading-controls] button[aria-label="Add files and more"]:not(:disabled)'
            );
            \(body)
            """, arguments: parameters, contentWorld: .defaultClient)
        return result as? Bool == true
    }
}


/// Animates a highlight through the paperclip without changing the title-bar layout.
private final class AttachmentButton: NSButton {
    private let highlight = CALayer()
    private let sweep = CAGradientLayer()

    override func layout() {
        super.layout()
        highlight.frame = CGRect(x: bounds.midX - 8, y: bounds.midY - 8, width: 16, height: 16)
        highlight.mask?.frame = highlight.bounds
    }

    func setWaiting(_ waiting: Bool) {
        contentTintColor = waiting ? .controlAccentColor : nil
        if !waiting {
            sweep.removeAllAnimations()
            highlight.removeFromSuperlayer()
            return
        }
        guard sweep.animation(forKey: "waiting") == nil,
              !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion,
              let symbol = image?.cgImage(forProposedRect: nil, context: nil, hints: nil) else { return }

        wantsLayer = true
        let mask = CALayer()
        mask.contents = symbol
        mask.contentsGravity = .resizeAspect
        highlight.mask = mask
        sweep.frame = CGRect(x: -12, y: 0, width: 12, height: 16)
        sweep.colors = [NSColor.clear.cgColor, NSColor.white.cgColor, NSColor.clear.cgColor]
        sweep.startPoint = CGPoint(x: 0, y: 0.25)
        sweep.endPoint = CGPoint(x: 1, y: 0.75)
        if sweep.superlayer == nil { highlight.addSublayer(sweep) }
        layer?.addSublayer(highlight)
        needsLayout = true
        let motion = CABasicAnimation(keyPath: "position.x")
        motion.fromValue = -6
        motion.toValue = 22
        motion.duration = 0.8
        motion.autoreverses = true
        motion.repeatCount = .infinity
        sweep.add(motion, forKey: "waiting")
    }
}
