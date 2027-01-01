import UIKit
import WebKit

/// Both shared schemes run this controller. The Duo scheme supplies one launch argument.
final class OrbidueController: UIViewController, WKNavigationDelegate, WKUIDelegate {
    private let webRoot = Bundle.main.resourceURL!.appendingPathComponent("Web", isDirectory: true)
    private let backdrop = UIColor(red: 13/255, green: 14/255, blue: 19/255, alpha: 1)
    private let daylight = UIColor(red: 246/255, green: 247/255, blue: 251/255, alpha: 1)
    private let spinner = UIActivityIndicatorView(style: .large)
    private var web: WKWebView!
    private var light = false
    private var currentURL: URL?
    private var processRetries = 0
    private let bridge = OrbidueBridge()
    private let dissolve = Dissolve63()

    override var preferredStatusBarStyle: UIStatusBarStyle { light ? .darkContent : .lightContent }
    override var canBecomeFirstResponder: Bool { true }

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = backdrop
        let config = WKWebViewConfiguration()
        config.websiteDataStore = .default()
        config.defaultWebpagePreferences.preferredContentMode = .mobile
        config.allowsInlineMediaPlayback = true
        // Initial layout only. The in-app switch stays in the same WebKit data store.
        let args = ProcessInfo.processInfo.arguments
        let layout = args.contains("-Duo") ? "Duo" : "iPhone"
        var startup = "window.orbidueStart = '\(layout)';"
        #if DEBUG
        if let pose = ["compact", "table", "regular"].first(where: { args.contains("-pose-" + $0) }) {
            startup += "window.orbidueStartPose = '\(pose)';"
        }
        #endif
        config.userContentController.addUserScript(WKUserScript(
            source: startup, injectionTime: .atDocumentStart, forMainFrameOnly: true
        ))
        #if DEBUG && targetEnvironment(simulator)
        if args.contains("-MeasureFrames") {
            FrameReport.install(in: config, arguments: args, root: webRoot)
        } else {
            TransferFixture.install(in: config, arguments: args)
        }
        #endif
        dissolve.owner = self
        dissolve.install(config.userContentController)
        bridge.owner = self
        config.userContentController.add(bridge, name: "orbidue")
        web = WKWebView(frame: .zero, configuration: config)
        web.navigationDelegate = self
        web.uiDelegate = self
        web.allowsLinkPreview = false
        // WebKit always fills the viewport. Keep a single opaque base below
        // the transparent Metal surface, including the safe-area margins.
        web.isOpaque = true
        web.backgroundColor = view.backgroundColor
        web.scrollView.backgroundColor = view.backgroundColor
        web.scrollView.contentInsetAdjustmentBehavior = .never
        web.scrollView.bounces = false
        web.scrollView.showsVerticalScrollIndicator = false
        web.scrollView.showsHorizontalScrollIndicator = false
        web.scrollView.keyboardDismissMode = .interactive
        #if DEBUG
        web.isInspectable = true
        #endif
        web.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(web)
        spinner.translatesAutoresizingMaskIntoConstraints = false
        spinner.hidesWhenStopped = true
        view.addSubview(spinner)

        // WKWebView is already inside the safe area. The web app owns all inner scrolling.
        let safe = view.safeAreaLayoutGuide
        let fullHeight = web.bottomAnchor.constraint(equalTo: safe.bottomAnchor)
        fullHeight.priority = .defaultHigh
        NSLayoutConstraint.activate([
            web.leadingAnchor.constraint(equalTo: safe.leadingAnchor),
            web.trailingAnchor.constraint(equalTo: safe.trailingAnchor),
            web.topAnchor.constraint(equalTo: safe.topAnchor),
            web.bottomAnchor.constraint(lessThanOrEqualTo: safe.bottomAnchor),
            web.bottomAnchor.constraint(lessThanOrEqualTo: view.keyboardLayoutGuide.topAnchor),
            fullHeight,
            spinner.centerXAnchor.constraint(equalTo: safe.centerXAnchor),
            spinner.centerYAnchor.constraint(equalTo: safe.centerYAnchor)
        ])
        load(webRoot.appendingPathComponent(entryName))
    }

    override func viewDidAppear(_ animated: Bool) {
        super.viewDidAppear(animated)
        becomeFirstResponder()
    }

    override func motionEnded(_ motion: UIEvent.EventSubtype, with event: UIEvent?) {
        if motion == .motionShake {
            web.evaluateJavaScript("window.orbidueHost?.toggleTools()")
        } else {
            super.motionEnded(motion, with: event)
        }
    }

    enum ShareResult: String { case completed, cancelled, failed }

    func shareFinished(_ result: ShareResult) {
        guard isPage(web.url) else { return }
        web.evaluateJavaScript("window.orbidueHost?.finishShare('\(result.rawValue)')")
    }

    func updateAppearance(light: Bool, duo: Bool) {
        self.light = light
        view.backgroundColor = light ? daylight : (duo ? UIColor(red: 6/255, green: 7/255, blue: 17/255, alpha: 1) : backdrop)
        web.backgroundColor = view.backgroundColor
        web.scrollView.backgroundColor = view.backgroundColor
        setNeedsStatusBarAppearanceUpdate()
    }

    private var entryName: String {
        #if DEBUG && targetEnvironment(simulator)
        let arguments = ProcessInfo.processInfo.arguments
        if arguments.contains("-MeasureFrames") && arguments.contains("-ReferenceMotion73") {
            return "Reference73.html"
        }
        #endif
        return "index.html"
    }

    /// Limit top-level navigation and the native bridge to the single bundled entry point.
    func isPage(_ url: URL?) -> Bool {
        guard let url, url.isFileURL else { return false }
        let path = url.standardizedFileURL.resolvingSymlinksInPath().path
        return path == webRoot.appendingPathComponent(entryName).standardizedFileURL.resolvingSymlinksInPath().path
    }

    private func load(_ url: URL) {
        guard isPage(url), FileManager.default.fileExists(atPath: url.path) else {
            showError("Missing Web/\(url.lastPathComponent) in the app bundle.")
            return
        }
        currentURL = url
        spinner.startAnimating()
        web.loadFileURL(url, allowingReadAccessTo: webRoot)
    }

    // Called before either v52 store is copied. Both originals remain unchanged.
    func webView(_ webView: WKWebView, runJavaScriptConfirmPanelWithMessage message: String,
                 initiatedByFrame frame: WKFrameInfo, completionHandler: @escaping (Bool) -> Void) {
        guard frame.isMainFrame, isPage(frame.request.url), presentedViewController == nil else {
            completionHandler(false)
            return
        }
        let alert = UIAlertController(title: "Orbidue", message: message, preferredStyle: .alert)
        alert.addAction(UIAlertAction(title: "iPhone", style: .default) { _ in completionHandler(true) })
        alert.addAction(UIAlertAction(title: "iPhone Duo", style: .default) { _ in completionHandler(false) })
        present(alert, animated: true)
    }

    func webView(_ webView: WKWebView, decidePolicyFor navigationAction: WKNavigationAction,
                 decisionHandler: @escaping (WKNavigationActionPolicy) -> Void) {
        let allow = navigationAction.targetFrame?.isMainFrame == true && isPage(navigationAction.request.url)
        decisionHandler(allow ? .allow : .cancel)
    }

    func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
        currentURL = webView.url ?? currentURL
        webView.evaluateJavaScript("window.orbidueHost?.readiness()") { [weak self] value, error in
            guard let self, !self.web.isLoading else { return }
            self.spinner.stopAnimating()
            guard let result = value as? [String: Any], result["ready"] as? Bool == true else {
                self.showError(error?.localizedDescription ?? "Could not initialize the bundled Orbidue interface.")
                return
            }
            #if DEBUG
            if ProcessInfo.processInfo.arguments.contains("-SmokeTest") {
                // Only UI readiness metrics. No ledger data is exported by this check.
                let file = FileManager.default.temporaryDirectory.appendingPathComponent("orbidue-smoke.json")
                do {
                    try JSONSerialization.data(withJSONObject: result).write(to: file, options: .atomic)
                } catch { print("Simulator check failed: \(error.localizedDescription)") }
            }
            #endif
        }
    }

    func webView(_ webView: WKWebView, didFail navigation: WKNavigation!, withError error: Error) {
        guard (error as NSError).code != NSURLErrorCancelled else { return }
        showError(error.localizedDescription)
    }

    func webView(_ webView: WKWebView, didFailProvisionalNavigation navigation: WKNavigation!,
                 withError error: Error) {
        self.webView(webView, didFail: navigation, withError: error)
    }

    func webViewWebContentProcessDidTerminate(_ webView: WKWebView) {
        dissolve.stop()
        if processRetries == 0, let url = currentURL {
            processRetries += 1
            load(url)
        } else {
            showError("The web content process stopped.")
        }
    }

    private func showError(_ message: String) {
        spinner.stopAnimating()
        guard presentedViewController == nil else { return }
        let alert = UIAlertController(title: "Orbidue", message: message, preferredStyle: .alert)
        alert.addAction(UIAlertAction(title: "重新加载 · Reload", style: .default) { [weak self] _ in
            guard let self, let url = self.currentURL else { return }
            self.processRetries = 0
            self.load(url)
        })
        present(alert, animated: true)
    }
}

#if DEBUG && targetEnvironment(simulator)
/// Use the real bridge and document UI with disposable local data. Nothing
/// enters the user's website data store, even when run from Xcode manually.
private enum TransferFixture {
    static func install(in config: WKWebViewConfiguration, arguments: [String]) {
        guard let phase = ["backup57", "export50", "import57"].first(where: { arguments.contains("-test-" + $0) }) else { return }
        let pose = ["regular", "compact", "table"].first(where: { arguments.contains("-pose-" + $0) }) ?? "standard"
        config.websiteDataStore = .nonPersistent()
        let seed = #"""
        (() => {
          const phase = '\#(phase)', pose = '\#(pose)';
          const key = 'orbidue.simulator.1.29.books.v1';
          const empty = phase === 'import57';
          const bookId = 'traveller', title = 'Orbit, "月" 🌌', note = 'first\nline, "two"';
          const record = {id:'ticket',name:title,price:12345,unit:'USD',group:'生活服务',paint:'moon4',bookId};
          const books = [{id:'local',type:'planet',customName:'Local',included:true,budget:{}}];
          if (!empty) books.push({id:bookId,type:'moon',customName:'Voyage',included:false,budget:{USD:50000}});
          const full = {ver:3,mode:'dark',tab:'deck',order:'due',hero:'',leadTime:'09:00',reduced:true,hidden:false,budget:{},family:{},
            items:empty?[]:[{...record,lead:-1,period:'m',first:'2024-01-31',note}],
            paid:empty?[]:[{...record,due:'2024-01-31',paidOn:'2024-01-31',refunds:[{date:'2024-02-01',price:345,refundId:'refund58'}]}]};
          localStorage.setItem(key, JSON.stringify({v:1,books,deck:'all',full}));
          localStorage.setItem('orbidue.simulator.preferences.v2',JSON.stringify({appLanguage:'en'}));
          // Only navigate to Settings. XCTest must tap the actual export, file
          // input and confirmation buttons. No file or bridge response is stubbed.
          addEventListener('load', () => {
            const q = s => document.querySelector(s);
            let step=0, retries=0;
            // WebKit can report the union of transformed descendant frames.
            // Pass the real hit point to XCTest only once the row is unobscured.
            const mark=(el,label)=>{
              const r=el.getBoundingClientRect(),x=r.left+r.width*0.5,y=r.top+r.height*0.5;
              if(!el.contains(document.elementFromPoint(x,y)))return;
              const value=label+' '+(x/innerWidth).toFixed(5)+' '+(y/innerHeight).toFixed(5);
              if(el.getAttribute('aria-label')!==value)el.setAttribute('aria-label',value);
            };
            const tick=setInterval(()=>{
              if (++retries>2400) clearInterval(tick);
              const ready=window.orbidueHost?.readiness();
              if(!ready?.ready || ready.pose!==pose) return;
              if(step===0){q('#dc-tabs [data-tab=prefs]')?.click();step++;return}
              if(step===1){const row=q('[data-do="dp-group:ledger"]');if(row){row.click();step++}return}
              const control=q('[data-do="'+phase+'"]');
              if(!control)return;
              if(step===2){control.scrollIntoView({block:'center'});step++}
              let result='Transfer '+phase;
              if(empty){
                const add=q('[data-do="tx57-add"]');
                if(add && !add.hasAttribute('data-qa')){

                  add.setAttribute('data-qa','1');add.scrollIntoView({block:'center'});
                }
                if(add)mark(add,'Confirm import');
                const saved=JSON.parse(localStorage.getItem(key));
                if(saved.full.items.length){
                  const item=saved.full.items[0],p=saved.full.paid[0],b=saved.books.find(b=>b.id===bookId);
                  const ok=saved.books.length===2 && saved.books.some(b=>b.id==='local') && b?.budget.USD===50000 && !b.included &&
                    saved.full.items.length===1 && item.name===title && item.note===note && item.first==='2024-01-31' &&
                    item.unit==='USD' && item.paint==='moon4' && item.bookId===bookId && item.price===12345 && saved.full.paid.length===1 &&
                    p.id===item.id && p.unit==='USD' && p.due==='2024-01-31' && p.paidOn===p.due && p.bookId===bookId && p.price===12345 && p.refunds?.length===1 &&
                    p.refunds[0].price===345 && p.refunds[0].refundId==='refund58' && p.refunds[0].date==='2024-02-01';
                  result=ok?'Verified transfer':'Ledger mismatch';
                }
              }
              if(!empty && document.documentElement.dataset.fileShare)result='System '+document.documentElement.dataset.fileShare;
              mark(control,result);
            },180);
          });
        })();
        """#
        config.userContentController.addUserScript(WKUserScript(source: seed, injectionTime: .atDocumentStart, forMainFrameOnly: true))
    }
}
#endif

#if DEBUG && targetEnvironment(simulator)
/// Only the Simulator test build copies Tools/MeasureFrames.js into the bundled Web folder.
/// Keep the probe separate from the app's shared website data and document bridge.
@MainActor private final class FrameReport: NSObject, WKScriptMessageHandler {
    private let report: URL
    private var firstDeletion: [String: Any]?
    private var repeatMetrics: [String: Any]?
    private var interruptMetrics: [String: Any]?

    private init(pose: String, cover: String) {
        report = URL.documentsDirectory.appendingPathComponent("frames-\(pose)-\(cover).json")
        super.init()
    }

    static func install(in config: WKWebViewConfiguration, arguments: [String], root: URL) {
        config.websiteDataStore = .nonPersistent()
        let pose = ["regular", "compact", "table"].first(where: { arguments.contains("-pose-" + $0) }) ?? "standard"
        let cover = arguments.contains("-cover-moon") ? "moon" : "hole"
        let sink = FrameReport(pose: pose, cover: cover)
        try? FileManager.default.removeItem(at: sink.report)
        do {
            let script = try String(contentsOf: root.appendingPathComponent("MeasureFrames.js"), encoding: .utf8)
            let start = "window.orbidueMeasure={pose:'\(pose)',cover:'\(cover)'};\n"
            config.userContentController.add(sink, name: "frameReport")
            config.userContentController.addUserScript(WKUserScript(
                source: start + script, injectionTime: .atDocumentStart, forMainFrameOnly: true
            ))
        } catch {
            sink.write(["pose": pose, "cover": cover, "ok": false, "error": "Missing Tools/MeasureFrames.js in Web"])
        }
    }

    private func write(_ result: [String: Any]) {
        do {
            let data = try JSONSerialization.data(withJSONObject: result, options: [.sortedKeys])
            try data.write(to: report, options: .atomic)
        } catch {
            print("Simulator frame report failed: \(error.localizedDescription)")
        }
    }

    func userContentController(_ userContentController: WKUserContentController, didReceive message: WKScriptMessage) {
        guard message.frameInfo.isMainFrame, let result = message.body as? [String: Any] else { return }
        // The interrupt test starts another real Metal pass. Snapshot the
        // completed repeat first, so its samples cannot be overwritten.
        if result["checkpoint"] as? String == "beforeInterrupt", firstDeletion != nil {
            repeatMetrics = Dissolve63.metrics()
            return
        }
        // The untimed focus probe also submits a real deletion.
        if result["checkpoint"] as? String == "afterInterrupt", repeatMetrics != nil {
            interruptMetrics = Dissolve63.metrics()
            return
        }
        var report = result
        report["metal"] = repeatMetrics ?? Dissolve63.metrics()
        if repeatMetrics != nil { report["interruptMetal"] = interruptMetrics ?? Dissolve63.metrics() }
        if result["phase"] as? String == "first" {
            firstDeletion = report
            return
        }
        // Keep top-level fields comparable to a single cold launch. The
        // second measurement is retained in full, including slow frames.
        if var first = firstDeletion {
            first["checks"] = report["checks"]
            first["ok"] = report["ok"]
            first["error"] = report["error"]
            first["repeat"] = report
            firstDeletion = nil
            write(first)
        } else {
            write(report)
        }
    }
}
#endif
