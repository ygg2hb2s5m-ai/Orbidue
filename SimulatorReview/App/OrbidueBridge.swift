import UIKit
import WebKit

/// Keep file encoding independent of the share sheet. Each presentation owns
/// exactly one temporary directory, even when two exports have the same name.
private final class TemporaryExport: Sendable {
    let file: URL

    init(_ content: String, filename: String) throws {
        guard filename.hasSuffix(".csv") || filename.hasSuffix(".json"),
              !filename.hasPrefix("."), filename.utf8.count < 220,
              filename.rangeOfCharacter(from: .controlCharacters) == nil,
              filename.rangeOfCharacter(from: CharacterSet(charactersIn: "/\\:")) == nil else {
            throw CocoaError(.fileWriteInvalidFileName)
        }
        let manager = FileManager.default
        let directory = manager.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        let target = directory.appendingPathComponent(filename, isDirectory: false)
        var bytes = Data()
        if filename.hasSuffix(".csv") { bytes.append(contentsOf: [0xef, 0xbb, 0xbf]) }
        // Excel expects a BOM for UTF-8 CSV. JSON must start at its first token.
        bytes.append(contentsOf: content.drop(while: { $0 == "\u{feff}" }).utf8)
        try manager.createDirectory(at: directory, withIntermediateDirectories: false)
        do {
            try bytes.write(to: target, options: [.atomic, .completeFileProtection])
            file = target
        } catch {
            try? manager.removeItem(at: directory)
            throw error
        }
    }

    deinit {
        try? FileManager.default.removeItem(at: file.deletingLastPathComponent())
    }
}

/// WKUserContentController retains its handler. Keep the reference back to the screen weak.
@MainActor final class OrbidueBridge: NSObject, WKScriptMessageHandler {
    weak var owner: OrbidueController?
    private var preparingExport = false

    func userContentController(_ userContentController: WKUserContentController,
                               didReceive message: WKScriptMessage) {
        guard let owner, message.name == "orbidue", message.frameInfo.isMainFrame,
              owner.isPage(message.frameInfo.request.url),
              let body = message.body as? [String: Any], let action = body["action"] as? String else { return }
        switch action {
        case "appearance":
            owner.updateAppearance(light: body["light"] as? Bool == true, duo: body["duo"] as? Bool == true)
        case "selection":
            if !UIAccessibility.isReduceMotionEnabled { UISelectionFeedbackGenerator().selectionChanged() }
        case "exportCSV", "shareFile":
            let legacy = action == "exportCSV"
            guard let text = body[legacy ? "csv" : "content"] as? String,
                  let name = body["filename"] as? String, !legacy || name.hasSuffix(".csv"),
                  !preparingExport, owner.presentedViewController == nil else {
                owner.shareFinished(.cancelled)
                return
            }
            var output = name
            #if DEBUG && targetEnvironment(simulator)
            // Each UI test must select the exact document it just saved, even
            // when Files still lists previous runs or truncates a long title.
            if let tag = ProcessInfo.processInfo.environment["ORBIT_TRANSFER_TEST"],
               tag.range(of: "^[A-Z0-9]{6}$", options: .regularExpression) != nil {
                output = tag + "-" + name
            }
            #endif
            share(text, as: output)
        default: break
        }
    }

    private func share(_ content: String, as filename: String) {
        preparingExport = true
        Task { @MainActor in
            defer { preparingExport = false }
            do {
                let export = try await Task.detached(priority: .userInitiated) {
                    try TemporaryExport(content, filename: filename)
                }.value
                guard let owner else { return }
                guard owner.viewIfLoaded?.window != nil, owner.presentedViewController == nil else {
                    owner.shareFinished(.cancelled)
                    return
                }
                let sheet = UIActivityViewController(activityItems: [export.file], applicationActivities: nil)
                // Retain through the activity, including Save to Files. Cancelling,
                // failing to present or dismissing the sheet releases the file.
                sheet.completionWithItemsHandler = { [weak self, export] _, completed, _, error in
                    Task { @MainActor in
                        defer { withExtendedLifetime(export) {} }
                        if let error, (error as NSError).code != NSUserCancelledError {
                            self?.owner?.shareFinished(.failed)
                            self?.report(error)
                        } else {
                            self?.owner?.shareFinished(completed && error == nil ? .completed : .cancelled)
                        }
                    }
                }
                owner.present(sheet, animated: true)
            } catch {
                owner?.shareFinished(.failed)
                report(error)
            }
        }
    }

    private func report(_ error: Error) {
        guard let owner, owner.viewIfLoaded?.window != nil, owner.presentedViewController == nil else { return }
        let dialog = UIAlertController(title: "Orbidue", message: error.localizedDescription, preferredStyle: .alert)
        dialog.addAction(UIAlertAction(title: "OK", style: .default))
        owner.present(dialog, animated: true)
    }
}
