import AppKit
import WebKit

@MainActor
final class QuickChatDownloads: NSObject, WKDownloadDelegate, NSOpenSavePanelDelegate {
    static let shared = QuickChatDownloads()

    private struct SaveRequest {
        let id: ObjectIdentifier
        let name: String
        let complete: @MainActor @Sendable (URL?) -> Void
    }

    private let defaults = UserDefaults.standard
    private let log = Log.make("QuickChat")
    private var destinations: [ObjectIdentifier: URL] = [:]
    private var pending: [SaveRequest] = []
    private var savePanel: NSSavePanel?
    private var activeRequest: SaveRequest?
    private var lastSaveFolder: URL?

    private var defaultFolder: URL {
        FileManager.default.urls(for: .downloadsDirectory, in: .userDomainMask)[0]
    }

    var customFolder: URL? {
        get { defaults.string(forKey: "downloads.folder").map { URL(fileURLWithPath: $0, isDirectory: true) } }
        set { defaults.set(newValue?.path(percentEncoded: false), forKey: "downloads.folder") }
    }

    var askEveryTime: Bool {
        get { defaults.bool(forKey: "downloads.askEveryTime") }
        set { defaults.set(newValue, forKey: "downloads.askEveryTime") }
    }

    var downloadFolder: URL { customFolder ?? defaultFolder }

    func openFolder() {
        let folder = askEveryTime ? (lastSaveFolder ?? downloadFolder) : downloadFolder
        NSWorkspace.shared.open(isDirectory(folder) ? folder : defaultFolder)
    }

    private func isDirectory(_ url: URL) -> Bool {
        (try? url.resourceValues(forKeys: [.isDirectoryKey]).isDirectory) == true
    }

    private func isTaken(_ url: URL) -> Bool {
        destinations.values.contains(url) || FileManager.default.fileExists(atPath: url.path)
    }

    private func uniqueURL(for name: String, in folder: URL) -> URL {
        let base = (name as NSString).deletingPathExtension
        let ext = (name as NSString).pathExtension
        var candidate = folder.appendingPathComponent(name)
        var number = 2
        while isTaken(candidate) {
            let suffix = ext.isEmpty ? "" : ".\(ext)"
            candidate = folder.appendingPathComponent("\(base) \(number)\(suffix)")
            number += 1
        }
        return candidate
    }

    func download(_ download: WKDownload, decideDestinationUsing response: URLResponse,
                  suggestedFilename: String, completionHandler: @escaping @MainActor @Sendable (URL?) -> Void) {
        let id = ObjectIdentifier(download)
        var name = (suggestedFilename as NSString).lastPathComponent
            .replacingOccurrences(of: ":", with: "-")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        if name.isEmpty || name.hasPrefix(".") { name = "download" + name }
        if !askEveryTime, isDirectory(downloadFolder) {
            let url = uniqueURL(for: name, in: downloadFolder)
            destinations[id] = url
            completionHandler(url)
            return
        }
        pending.append(SaveRequest(id: id, name: name, complete: completionHandler))
        showNextSavePanel()
    }

    private func showNextSavePanel() {
        guard savePanel == nil, !pending.isEmpty else { return }
        let request = pending.removeFirst()
        let panel = NSSavePanel()
        let preferredFolder = (askEveryTime ? lastSaveFolder : nil) ?? downloadFolder
        let folder = isDirectory(preferredFolder) ? preferredFolder : defaultFolder
        panel.directoryURL = folder
        panel.nameFieldStringValue = uniqueURL(for: request.name, in: folder).lastPathComponent
        panel.canCreateDirectories = true
        panel.delegate = self
        activeRequest = request
        savePanel = panel
        // This dialog also works when the originating chat panel is hidden.
        NSApp.activate()
        panel.begin { [weak self, weak panel] response in
            guard let self else { return }
            let active = activeRequest
            let url = response == .OK ? panel?.url : nil
            activeRequest = nil
            savePanel = nil
            if let url, let active {
                destinations[active.id] = url
                lastSaveFolder = url.deletingLastPathComponent()
            }
            active?.complete(url)
            showNextSavePanel()
        }
    }

    func panel(_ sender: Any, validate url: URL) throws {
        guard !isTaken(url) else {
            throw CocoaError(.fileWriteFileExists, userInfo: [
                NSLocalizedDescriptionKey: "A file with this name already exists. Choose another name."
            ])
        }
    }

    func downloadDidFinish(_ download: WKDownload) {
        destinations.removeValue(forKey: ObjectIdentifier(download))
    }

    func download(_ download: WKDownload, didFailWithError error: Error, resumeData: Data?) {
        let id = ObjectIdentifier(download)
        destinations.removeValue(forKey: id)
        pending.removeAll { $0.id == id }
        if activeRequest?.id == id {
            activeRequest = nil
            savePanel?.cancel(nil)
        }
        guard (error as NSError).code != NSURLErrorCancelled else { return }
        log.error("Download failed: \(error.localizedDescription, privacy: .private)")
        NSSound.beep()
    }
}
