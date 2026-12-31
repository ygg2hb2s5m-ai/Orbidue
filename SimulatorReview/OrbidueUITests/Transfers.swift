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
                let labels = info.compactMap { $0.components(separatedBy: "label: '").dropFirst().first?.split(separator:"'").first }
                log("FAIL \(step) " + labels.suffix(process === app ? 24 : 4).joined(separator: " / ").suffix(440))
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
        func row(_ title: String, timeout: TimeInterval) -> XCUIElement? {
            find(NSPredicate(format: "label BEGINSWITH %@",title + " "), seconds:timeout)
        }
        func touch(_ title: String) throws {
            guard let target = row(title, timeout:45) else { try fail("locate-" + title) }
            // Let the sheet finish settling. Tap the actual CSS hit point, not
            // the union frame of a scaled WebKit accessibility subtree.
            Thread.sleep(forTimeInterval: 0.65)
            let parts = target.label.split(separator:" ").suffix(2).compactMap { Double($0) }
            guard parts.count == 2, parts.allSatisfy({$0 > 0 && $0 < 1}) else { try fail("coordinates") }
            let rect = app.webViews.firstMatch.frame
            let point = CGVector(dx:rect.minX+rect.width*CGFloat(parts[0]),dy:rect.minY+rect.height*CGFloat(parts[1]))
            log("\(title) physical=(\(point.dx),\(point.dy)) accessibility=\(target.frame)")
            app.coordinate(withNormalizedOffset:.zero).withOffset(point).tap()
        }
        func launch(_ phase: String) throws {
            app.launchArguments = ["-AppleLanguages", "(en)", "-AppleLocale", "en_US", "-test-" + phase]
            if pose != "standard" { app.launchArguments += ["-Duo", "-pose-" + pose] }
            app.launchEnvironment["ORBIT_TRANSFER_TEST"] = tag
            app.launch()
            try touch("Transfer " + phase)
        }
        func file(_ seconds: TimeInterval) -> XCUIElement? {
            find(NSPredicate(format: "label BEGINSWITH[c] %@ OR identifier BEGINSWITH[c] %@",tag,tag),seconds: seconds, system:true)
        }
        log("start \(tag)")
        try launch(csv ? "export50" : "backup57")
        let activity = NSPredicate(format:"label BEGINSWITH[c] 'Save to Files' OR label BEGINSWITH '存储到' OR label BEGINSWITH '儲存到' OR identifier CONTAINS[c] 'SaveToFiles'")
        var action = find(activity, seconds: 7, system: true)
        if action == nil {
            let button = csv ? "Transfer export50" : "Transfer backup57"
            // Only retry a missed tap. Once the share begins the app switches
            // to System pending, even if Files has a slow cold launch.
            if row(button, timeout: 1) != nil, row("System", timeout: 1) == nil {
                log("retry unhandled first tap")
                try touch(button)
            }
            action = find(activity, seconds: 35, system: true)
        }
        if action == nil, let share = named(["Copy", "Share", "拷贝"], 2, system: true) {
            share.swipeUp()
            action = find(activity, seconds: 5, system: true)
        }
        guard let saveAction = action else { try fail("Save-to-Files") }
        log("share sheet open \(saveAction.label)")
        capture("share")
        saveAction.tap()
        let localNames = ["DOC.sidebar.item.On My iPhone", "On My iPhone", "我的 iPhone"]
        let saveNames = ["Save","存储","儲存","保存"]
        // A new simulator may show Browse with only Tags for over 40s.
        // Wait specifically for a writable location or a real Save action.
        guard let first = named(saveNames + localNames, 95, system:true) else { try fail("save-locations") }
        if localNames.contains(first.label) || first.identifier.hasPrefix("DOC.sidebar.item.") {
            first.tap()
        }
        guard let save = named(saveNames, 25, system:true) else { try fail("save-dialog") }
        if !save.isEnabled, let local = named(localNames, 2, system:true) { local.tap() }
        let deadline = Date().addingTimeInterval(15)
        while (!save.isEnabled || !save.isHittable) && Date() < deadline { Thread.sleep(forTimeInterval: 0.3) }
        guard save.isEnabled && save.isHittable else { try fail("save-unavailable") }
        capture("save-dialog")
        save.tap()
        // Dismissing a remote sheet does not guarantee the copy finished.
        guard row("System completed", timeout:50) != nil else { try fail("system-completion") }
        log("UIActivityViewController confirmed completion")
        Thread.sleep(forTimeInterval: 1.0)
        capture("completed")
        app.terminate()

        try launch("import57")
        // WebKit can miss a coordinate tap while the system is still
        // bringing a freshly launched app to the foreground. Retry opening
        // the chooser once only when the original button is still exposed.
        let chooseNames = ["Choose File","Choose Files","Browse…","Choose File…","选取文件","選擇檔案"]
        if let choose = named(chooseNames, 4, system:true) { choose.tap() }
        var doc = file(12)
        if doc == nil, let source = row("Transfer import57", timeout:1),
           source.isHittable, row("Confirm import", timeout:1) == nil,
           named(chooseNames + ["Recents","Browse","Cancel","取消","Open"],1,system:true) == nil {
            log("retry unhandled document chooser tap")
            try touch("Transfer import57")
            if let choose = named(chooseNames, 4, system:true) { choose.tap() }
            doc = file(12)
        }
        if doc == nil {
            for label in ["DOC.sidebar.item.On My iPhone", "Browse", "DOC.sidebar.item.On My iPhone"] {
                if let location = named([label], 3, system:true) {
                    location.tap()
                    doc = file(label == "Browse" ? 4 : 15)
                    if doc != nil { break }
                }
            }
        }
        guard let target = doc else { try fail("pick-document") }
        log("Files selected \(target.label)")
        capture("open-dialog")
        // A provider can expose its cell while Files is still animating.
        // Act only on this test's unique filename, never on another row.
        func selectDocument(_ item: XCUIElement) {
            Thread.sleep(forTimeInterval:0.45)
            item.tap()
            if let open = named(["Open","打开","打開"], 2, system:true),
               open.isEnabled && open.isHittable { open.tap() }
        }
        selectDocument(target)
        var preview = row("Confirm import", timeout:10)
        if preview == nil, let same = file(1), same.isHittable,
           named(["Browse","Recents","Cancel","取消","On My iPhone"], 1, system:true) != nil,
           row("Confirm import", timeout:1) == nil {
            log("retry file selection still in Files")
            selectDocument(same)
        }
        if preview == nil { preview = row("Confirm import", timeout:26) }
        guard preview != nil else { try fail("file-preview") }
        capture("import-preview")
        try touch("Confirm import")
        guard row("Verified transfer", timeout:22) != nil else { try fail("verify-persisted-values") }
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
