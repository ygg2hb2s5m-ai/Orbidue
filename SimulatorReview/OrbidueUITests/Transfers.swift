import XCTest

/// Exercise the system share sheet and Files. Each half runs in a separate
/// WKWebsiteDataStore, so a stale item cannot satisfy a restore assertion.
final class Transfers: XCTestCase {
    private struct Unavailable: Error { let step: String }

    @MainActor
    private func runTransfer(_ pose: String, csv: Bool) throws {
        continueAfterFailure = false
        let app = XCUIApplication()
        let board = XCUIApplication(bundleIdentifier: "com.apple.springboard")
        let tag = String(UUID().uuidString.prefix(6))
        let format = csv ? "CSV" : "JSON"
        let prefix = "TRANSFER58 \(pose) \(format)"
        func log(_ message: String) { print(prefix + " " + message) }
        func capture(_ step: String) {
            let attachment = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
            attachment.name = "\(pose)-\(format)-\(step)"
            attachment.lifetime = .keepAlways
            add(attachment)
        }
        func fail(_ step: String) throws -> Never {
            capture("failure-" + step)
            for process in [app, board] {
                let tree = process.debugDescription
                let attachment = XCTAttachment(string: tree)
                attachment.name = step + "-accessibility"
                attachment.lifetime = .keepAlways
                add(attachment)
                let info = tree.components(separatedBy: "\n").filter {
                    $0.contains("label:") || $0.contains("identifier:")
                }.map { $0.trimmingCharacters(in: .whitespaces) }
                log("FAIL \(step) " + info.suffix(process === app ? 38 : 6).joined(separator: " / ").suffix(2600))
            }
            throw Unavailable(step: step)
        }
        func find(_ predicate: NSPredicate, seconds: TimeInterval = 5, system: Bool = false) -> XCUIElement? {
            let timeout = Date().addingTimeInterval(seconds)
            repeat {
                for process in (system ? [app, board] : [app]) {
                    let candidate = process.descendants(matching: .any).matching(predicate).firstMatch
                    if candidate.exists { return candidate }
                }
                Thread.sleep(forTimeInterval: 0.35)
            } while Date() < timeout
            return nil
        }
        func named(_ labels: [String], _ seconds: TimeInterval = 5, system: Bool = false) -> XCUIElement? {
            find(NSPredicate(format: "label IN %@ OR identifier IN %@", labels, labels), seconds: seconds, system: system)
        }
        func launch(_ phase: String) throws {
            app.launchArguments = ["-AppleLanguages", "(en)", "-AppleLocale", "en_US", "-test-" + phase]
            if pose != "standard" { app.launchArguments += ["-Duo", "-pose-" + pose] }
            app.launchEnvironment["ORBIT_TRANSFER_TEST"] = tag
            app.launch()
            guard let entry = named(["Transfer " + phase], 32) else { try fail("open-" + phase) }
            log("visible \(phase) \(entry.frame)")
            entry.tap()
        }
        func file(_ seconds: TimeInterval) -> XCUIElement? {
            find(NSPredicate(format: "label BEGINSWITH[c] %@ OR identifier BEGINSWITH[c] %@",tag,tag),seconds: seconds, system:true)
        }
        log("start \(tag)")
        try launch(csv ? "export50" : "backup57")
        let activity = NSPredicate(format:"label BEGINSWITH[c] 'Save to Files' OR identifier CONTAINS[c] 'SaveToFiles'")
        var action = find(activity, seconds: 9, system: true)
        if action == nil, let share = named(["Copy", "Share"], 2, system: true) {
            share.swipeUp()
            action = find(activity, seconds: 5, system: true)
        }
        guard let saveAction = action else { try fail("Save-to-Files") }
        log("share sheet open \(saveAction.label)")
        capture("share")
        saveAction.tap()
        guard let save = named(["Save"], 14, system:true) else { try fail("save-dialog") }
        if !save.isEnabled, let local = named(["On My iPhone"], 2, system:true) { local.tap() }
        capture("save-dialog")
        save.tap()
        let deadline = Date().addingTimeInterval(14)
        while save.exists && Date() < deadline { Thread.sleep(forTimeInterval: 0.3) }
        guard !save.exists else { try fail("save-dismiss") }
        guard named(["Transfer " + (csv ? "export50" : "backup57")],12) != nil else { try fail("return-from-share") }
        log("saved document and returned to app")
        app.terminate()

        try launch("import57")
        if let choose = named(["Choose File","Choose Files","Browse…","Choose File…"],3,system:true) { choose.tap() }
        var doc = file(8)
        if doc == nil {
            for label in ["Browse", "On My iPhone", "Recents"] {
                if let location = named([label], 2, system:true) {
                    location.tap()
                    doc = file(3)
                    if doc != nil { break }
                }
            }
        }
        guard let target = doc else { try fail("pick-document") }
        log("Files selected \(target.label)")
        capture("open-dialog")
        target.tap()
        if let open = named(["Open"], 1, system:true), open.isEnabled { open.tap() }
        guard let addEntry = named(["Confirm import"],16) else { try fail("file-preview") }
        capture("import-preview")
        addEntry.tap()
        guard named(["Verified transfer"],12) != nil else { try fail("verify-persisted-values") }
        log("PASS named file, amount, budget, membership, multiline Unicode note, cover, payment and refund")
        app.terminate()
    }

    @MainActor func test01StandardJSON() throws { try runTransfer("standard", csv:false) }
    @MainActor func test02DuoJSON() throws { try runTransfer("regular", csv:false) }
    @MainActor func test03StandardCSV() throws { try runTransfer("standard", csv:true) }
    @MainActor func test04DuoCSV() throws { try runTransfer("regular", csv:true) }
    @MainActor func test05OuterCSV() throws { try runTransfer("compact", csv:true) }
    @MainActor func test06TableJSON() throws { try runTransfer("table", csv:false) }
    @MainActor func test07OuterJSON() throws { try runTransfer("compact", csv:false) }
    @MainActor func test08TableCSV() throws { try runTransfer("table", csv:true) }
}
