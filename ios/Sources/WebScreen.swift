import SwiftUI
import WebKit

/* ======= Staff screens that are still web pages: admin panel, UNO AI, waiter phone (ofitsiant.html), attendance terminal (davomat.html), cashier.
   Same as the Android app's WebActivity: when the page goes back to the menu, this screen closes and the native menu is shown again. ======= */

/* the device set-up the admin made in the page (localStorage uno_device_mode / uno_table), mirrored into the app */
final class DeviceMode: ObservableObject {
    static let shared = DeviceMode()
    @Published private(set) var mode = Prefs.deviceMode
    func set(_ m: String, table: String) {
        let changed = m != Prefs.deviceMode
        Prefs.deviceMode = m; Prefs.table = table
        UserDefaults.standard.synchronize()   // written to disk now: the phone may be closed from the app switcher right after
        if mode != m { mode = m }
        if changed { PushManager.shared.register() }
    }
    /* the page a staff phone always shows instead of the menu */
    var staffPage: String? { ["waiter", "att", "admin", "kassa", "cleaner", "chef", "buyer"].contains(mode) ? mode : nil }
}

enum StaffWeb {
    static var appVersion: String { Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "1" }
    static func url(_ page: String) -> URL {
        let site = Config.siteURL.absoluteString
        let l = LangStore.shared.lang
        let s: String
        switch page {
        case "waiter": s = site + "ofitsiant.html"
        case "att": s = site + "davomat.html"
        case "cleaner", "chef": s = site + "ofitsiant.html"   // cleaning staff / chef: tasks, chat and profile
        case "ai": s = site + "?app=ios&lang=\(l)#ai"
        case "kassa": s = site + "?app=ios&lang=\(l)#kassa"
        case "buyer": s = site + "xarajat.html"   // xarajatchi phone
        default: s = site + "?app=ios&lang=\(l)#admin"
        }
        return URL(string: s) ?? Config.siteURL
    }
    static let readJS = "(function(){try{var s=localStorage;return JSON.stringify({m:s.getItem('uno_device_mode')||'',t:s.getItem('uno_table')||'',l:s.getItem('uno_lang')||''});}catch(e){return '{}'}})()"

    static func config() -> WKWebViewConfiguration {
        let c = WKWebViewConfiguration()
        c.allowsInlineMediaPlayback = true
        c.mediaTypesRequiringUserActionForPlayback = []
        c.applicationNameForUserAgent = "UNOAirwaysApp/" + appVersion
        c.websiteDataStore = .default()          // the same storage as the old web app: logins and device set-up stay
        c.limitsNavigationsToAppBoundDomains = true
        return c
    }

    /* apply what the page keeps in localStorage */
    static func apply(_ json: Any?) {
        guard let s = json as? String, let o = parseJSON(s) as? JSON else { return }
        /* a passive read never takes a staff role away (a page whose storage is not ready yet reads empty);
           the role is cleared only when the page says so itself (unoMode "" from «Menyu rejimiga qaytarish») */
        let m = o.s("m")
        if !m.isEmpty || DeviceMode.shared.staffPage == nil { DeviceMode.shared.set(m, table: o.s("t")) }
        let l = o.s("l")
        if ["uz", "ru", "en"].contains(l) { LangStore.shared.set(l) }
    }
}

/* message handlers hold their target weakly (WKUserContentController keeps handlers alive) */
private final class WeakHandler: NSObject, WKScriptMessageHandler {
    weak var target: WKScriptMessageHandler?
    init(_ t: WKScriptMessageHandler) { target = t }
    func userContentController(_ c: WKUserContentController, didReceive m: WKScriptMessage) { target?.userContentController(c, didReceive: m) }
}

final class StaffModel: NSObject, ObservableObject, WKNavigationDelegate, WKUIDelegate, WKScriptMessageHandler, WKDownloadDelegate {
    private var dlFile: [ObjectIdentifier: URL] = [:]
    @Published var loading = true
    @Published var cover = true          // the logo over the page until it has drawn itself (no black screen, no half-built page)
    @Published var failed = false
    let page: String
    var onClose: () -> Void = {}
    weak var web: WKWebView?
    private var loc: LocationBridge?
    private var urlObs: NSKeyValueObservation?
    private var watchdog: DispatchWorkItem?
    private var closed = false

    init(page: String) { self.page = page }

    func make() -> WKWebView {
        let c = StaffWeb.config()
        let uc = c.userContentController
        // no guest tab bar on these pages
        uc.addUserScript(WKUserScript(source: "document.documentElement.classList.add('nat-nobar');", injectionTime: .atDocumentEnd, forMainFrameOnly: true))
        let loc = LocationBridge()
        uc.add(WeakHandler(loc), name: "unoLocate")
        for n in ["unoLang", "unoWaiter", "unoChrome", "closeWeb", "unoMode"] { uc.add(WeakHandler(self), name: n) }
        let w = WKWebView(frame: .zero, configuration: c)
        loc.web = w; self.loc = loc
        w.navigationDelegate = self
        w.uiDelegate = self
        w.isOpaque = false
        w.backgroundColor = UIColor(red: 0x0A / 255, green: 0x09 / 255, blue: 0x08 / 255, alpha: 1)
        w.scrollView.backgroundColor = w.backgroundColor
        w.scrollView.contentInsetAdjustmentBehavior = .never   // the page draws under the Dynamic Island / home bar itself (env(safe-area-inset-*))
        w.allowsBackForwardNavigationGestures = false
        w.allowsLinkPreview = false
        web = w
        /* hash changes (#admin → #menyu) do not finish a navigation: watch the address instead */
        urlObs = w.observe(\.url, options: [.new]) { [weak self] wv, _ in
            DispatchQueue.main.async { if let u = wv.url { self?.sync(u) } }
        }
        load()
        return w
    }

    func load() {
        failed = false; loading = true
        web?.load(URLRequest(url: StaffWeb.url(page)))
        armWatchdog()
    }
    private func armWatchdog() {
        watchdog?.cancel()
        let w = DispatchWorkItem { [weak self] in
            guard let self = self, self.loading else { return }
            self.loading = false; self.web?.stopLoading(); self.failed = true
        }
        watchdog = w
        DispatchQueue.main.asyncAfter(deadline: .now() + 20, execute: w)
    }

    private func onSite(_ u: URL) -> Bool { u.host == Config.siteURL.host && u.path.hasPrefix(Config.siteURL.path) }

    /* mirror the device set-up into the app, and leave when the page is back on the menu */
    private func sync(_ u: URL) {
        guard onSite(u), let w = web else { return }
        w.evaluateJavaScript(StaffWeb.readJS) { [weak self] r, _ in
            guard let self = self else { return }
            StaffWeb.apply(r)
            let file = u.lastPathComponent == "/" ? "" : u.lastPathComponent
            let hash = u.fragment ?? ""
            let onMenu = (file.isEmpty || file == "index.html" || file == String(Config.siteURL.path.split(separator: "/").last ?? "")) && !["admin", "kassa", "ai"].contains(hash)
            guard onMenu else { return }
            let m = Prefs.deviceMode
            if m == "admin" || m == "kassa" || m == "buyer" { if !self.loading { self.web?.load(URLRequest(url: StaffWeb.url(m))) } }
            else if m != "waiter" && m != "att" && m != "cleaner" && m != "chef" { self.close() }
        }
    }

    func close() {
        if closed { return }
        closed = true
        onClose()
    }

    func detach() {
        urlObs?.invalidate(); urlObs = nil
        watchdog?.cancel()
        if let uc = web?.configuration.userContentController {
            for n in ["unoLocate", "unoLang", "unoWaiter", "unoChrome", "closeWeb", "unoMode"] { uc.removeScriptMessageHandler(forName: n) }
        }
    }

    // MARK: bridge
    func userContentController(_ c: WKUserContentController, didReceive m: WKScriptMessage) {
        switch m.name {
        case "unoLang": if let l = m.body as? String { LangStore.shared.set(l) }
        /* the page set or cleared the device role (waiter / cashier / chef / cleaner / admin phone): keep it in the app at once,
           so after closing the app, an update or a restart the phone opens its own screen, not the menu */
        case "unoMode": let md = (m.body as? String) ?? ""; DispatchQueue.main.async { DeviceMode.shared.set(md, table: Prefs.table) }
        case "unoWaiter": let t = (m.body as? String) ?? ""; DispatchQueue.main.async { PushManager.shared.setWaiter(t) }
        case "unoChrome": m.webView?.evaluateJavaScript("document.documentElement.classList.add('nat-nobar')", completionHandler: nil)
        case "closeWeb":
            DispatchQueue.main.async {
                // a staff phone never shows the menu: back to its own page
                if let p = DeviceMode.shared.staffPage, p == "admin" || p == "kassa" || p == "buyer" { self.web?.load(URLRequest(url: StaffWeb.url(p))) }
                else if DeviceMode.shared.staffPage == nil { self.close() }
            }
        default: break
        }
    }

    // MARK: navigation
    func webView(_ webView: WKWebView, didCommit navigation: WKNavigation!) {
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.8) { [weak self] in if self?.failed == false { self?.loading = false } }
    }
    func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
        loading = false; failed = false; watchdog?.cancel()
        if cover { DispatchQueue.main.asyncAfter(deadline: .now() + 0.45) { [weak self] in withAnimation(.easeOut(duration: 0.25)) { self?.cover = false } } }
        if let u = webView.url { sync(u) }
    }
    func webView(_ webView: WKWebView, didFail navigation: WKNavigation!, withError error: Error) { fail(error) }
    func webView(_ webView: WKWebView, didFailProvisionalNavigation navigation: WKNavigation!, withError error: Error) { fail(error) }
    private func fail(_ error: Error) {
        let e = error as NSError
        if e.code == NSURLErrorCancelled || (e.domain == "WebKitErrorDomain" && e.code == 102) { return }
        loading = false; failed = true; watchdog?.cancel(); cover = false
    }
    func webViewWebContentProcessDidTerminate(_ webView: WKWebView) { webView.reload() }

    /* our site stays inside; phone, maps, Telegram and other sites open in their own apps */
    func webView(_ webView: WKWebView, decidePolicyFor a: WKNavigationAction, decisionHandler: @escaping (WKNavigationActionPolicy) -> Void) {
        guard let url = a.request.url else { decisionHandler(.cancel); return }
        let sc = (url.scheme ?? "").lowercased()
        if a.shouldPerformDownload { decisionHandler(.download); return }   // <a download> (QR ZIP, PNG): saved through the share sheet
        if sc == "about" || sc == "blob" || sc == "data" { decisionHandler(.allow); return }
        if (sc == "https" || sc == "http") && onSite(url) && a.targetFrame != nil { decisionHandler(.allow); return }
        if a.targetFrame?.isMainFrame == false && (sc == "https" || sc == "http") { decisionHandler(.allow); return }
        decisionHandler(.cancel)
        UIApplication.shared.open(url, options: [:], completionHandler: nil)
    }
    /* downloads: WKWebView saves nothing by itself — write the file to a temporary folder, then offer «Save to Files» */
    func webView(_ webView: WKWebView, navigationAction: WKNavigationAction, didBecome download: WKDownload) { download.delegate = self }
    func webView(_ webView: WKWebView, navigationResponse: WKNavigationResponse, didBecome download: WKDownload) { download.delegate = self }
    func download(_ download: WKDownload, decideDestinationUsing response: URLResponse, suggestedFilename: String, completionHandler: @escaping (URL?) -> Void) {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("uno-dl", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let name = suggestedFilename.isEmpty ? "UNO" : suggestedFilename
        let url = dir.appendingPathComponent(name)
        try? FileManager.default.removeItem(at: url)
        dlFile[ObjectIdentifier(download)] = url
        completionHandler(url)
    }
    func downloadDidFinish(_ download: WKDownload) {
        guard let url = dlFile.removeValue(forKey: ObjectIdentifier(download)) else { return }
        DispatchQueue.main.async { self.share(url) }
    }
    func download(_ download: WKDownload, didFailWithError error: Error, resumeData: Data?) { dlFile.removeValue(forKey: ObjectIdentifier(download)) }
    private func share(_ url: URL) {
        guard var top = UIApplication.shared.connectedScenes.compactMap({ ($0 as? UIWindowScene)?.keyWindow }).first?.rootViewController else { return }
        while let p = top.presentedViewController { top = p }
        let vc = UIActivityViewController(activityItems: [url], applicationActivities: nil)
        if let pop = vc.popoverPresentationController { pop.sourceView = top.view; pop.sourceRect = CGRect(x: top.view.bounds.midX, y: top.view.bounds.midY, width: 1, height: 1); pop.permittedArrowDirections = [] }
        top.present(vc, animated: true)
    }
    func webView(_ webView: WKWebView, createWebViewWith configuration: WKWebViewConfiguration, for a: WKNavigationAction, windowFeatures: WKWindowFeatures) -> WKWebView? {
        if let url = a.request.url {
            if onSite(url) { webView.load(a.request) } else { UIApplication.shared.open(url, options: [:], completionHandler: nil) }
        }
        return nil
    }
    /* camera (attendance) and microphone (UNO AI voice): only our own site */
    @available(iOS 15.0, *)
    func webView(_ webView: WKWebView, requestMediaCapturePermissionFor origin: WKSecurityOrigin, initiatedByFrame frame: WKFrameInfo, type: WKMediaCaptureType, decisionHandler: @escaping (WKPermissionDecision) -> Void) {
        decisionHandler(origin.host == Config.siteURL.host ? .grant : .deny)
    }
    func webView(_ webView: WKWebView, runJavaScriptAlertPanelWithMessage message: String, initiatedByFrame frame: WKFrameInfo, completionHandler: @escaping () -> Void) {
        present(UIAlertController(title: nil, message: message, preferredStyle: .alert), actions: [("OK", { completionHandler() })], fallback: completionHandler)
    }
    func webView(_ webView: WKWebView, runJavaScriptConfirmPanelWithMessage message: String, initiatedByFrame frame: WKFrameInfo, completionHandler: @escaping (Bool) -> Void) {
        present(UIAlertController(title: nil, message: message, preferredStyle: .alert),
                actions: [(StaffModel.cancelText, { completionHandler(false) }), ("OK", { completionHandler(true) })], fallback: { completionHandler(false) })
    }
    func webView(_ webView: WKWebView, runJavaScriptTextInputPanelWithPrompt prompt: String, defaultText: String?, initiatedByFrame frame: WKFrameInfo, completionHandler: @escaping (String?) -> Void) {
        let a = UIAlertController(title: nil, message: prompt, preferredStyle: .alert)
        a.addTextField { $0.text = defaultText }
        present(a, actions: [(StaffModel.cancelText, { completionHandler(nil) }), ("OK", { [weak a] in completionHandler(a?.textFields?.first?.text) })], fallback: { completionHandler(nil) })
    }
    static var cancelText: String { L.lang == "ru" ? "Отмена" : L.lang == "en" ? "Cancel" : "Bekor" }
    private func present(_ a: UIAlertController, actions: [(String, () -> Void)], fallback: @escaping () -> Void) {
        for (t, f) in actions { a.addAction(UIAlertAction(title: t, style: .default) { _ in f() }) }
        guard let top = UIApplication.shared.connectedScenes.compactMap({ ($0 as? UIWindowScene)?.keyWindow }).first?.rootViewController else { fallback(); return }
        var vc = top
        while let p = vc.presentedViewController { vc = p }
        vc.present(a, animated: true)
    }
}

private struct StaffWebView: UIViewRepresentable {
    let model: StaffModel
    func makeUIView(context: Context) -> WKWebView { model.make() }
    func updateUIView(_ uiView: WKWebView, context: Context) {}
    static func dismantleUIView(_ uiView: WKWebView, coordinator: ()) { uiView.stopLoading() }
}

struct WebScreen: View {
    let page: String
    let onClose: () -> Void
    @StateObject private var model: StaffModel
    @ObservedObject private var lang = LangStore.shared

    init(page: String, onClose: @escaping () -> Void) {
        self.page = page; self.onClose = onClose
        _model = StateObject(wrappedValue: StaffModel(page: page))
    }

    var body: some View {
        ZStack {
            Color(argb: 0xFF0A0908).ignoresSafeArea()
            StaffWebView(model: model).ignoresSafeArea(.container, edges: .all)   // edge to edge: no empty band under the Dynamic Island
            if model.cover && !model.failed {
                ZStack {
                    Color(argb: 0xFF0A0908)
                    VStack(spacing: 26) {
                        Image(uiImage: Bundle.main.path(forResource: "uno_logo", ofType: "png").flatMap { UIImage(contentsOfFile: $0) } ?? UIImage(named: "Logo") ?? UIImage())
                            .resizable().scaledToFit().frame(width: 110, height: 110).opacity(0.95)
                        ProgressView().tint(Color(argb: 0xFFE8B04B)).scaleEffect(1.2)
                    }
                }
                .ignoresSafeArea()
                .transition(.opacity)
            }
            if model.failed {
                VStack(spacing: 14) {
                    Image(systemName: "wifi.slash").font(.system(size: 44)).foregroundColor(C.pGold)
                    Text(L.tr(lang.lang, "offline.title")).font(.manr(20, .extrabold)).foregroundColor(.white)
                    Text(L.tr(lang.lang, "offline.text")).font(.manr(15)).foregroundColor(.white.opacity(0.65)).multilineTextAlignment(.center)
                    Button { model.load() } label: {
                        Text(L.tr(lang.lang, "retry")).font(.manr(16, .extrabold)).foregroundColor(.black)
                            .padding(.horizontal, 28).padding(.vertical, 12).background(Capsule().fill(C.pGold))
                    }.padding(.top, 6)
                    if DeviceMode.shared.staffPage == nil {
                        Button { onClose() } label: { Text("✕").font(.system(size: 18, weight: .bold)).foregroundColor(.white.opacity(0.7)).padding(12) }
                    }
                }
                .padding(32)
            }
        }
        .onAppear { model.onClose = onClose }
        .onDisappear { model.detach() }
    }
}

/* the old iPhone app was the web page itself: a waiter / admin phone set up there keeps its mode in the page's storage.
   Read it once (hidden), so such a phone opens its own screen straight away. */
struct ModeProbe: UIViewRepresentable {
    let done: () -> Void
    func makeCoordinator() -> Co { Co(done) }
    func makeUIView(context: Context) -> WKWebView {
        let w = WKWebView(frame: CGRect(x: 0, y: 0, width: 2, height: 2), configuration: StaffWeb.config())
        w.isHidden = true
        w.navigationDelegate = context.coordinator
        context.coordinator.arm()
        w.load(URLRequest(url: Config.privacyURL))
        return w
    }
    func updateUIView(_ uiView: WKWebView, context: Context) {}
    final class Co: NSObject, WKNavigationDelegate {
        let done: () -> Void
        private var finished = false
        init(_ d: @escaping () -> Void) { done = d }
        func arm() { DispatchQueue.main.asyncAfter(deadline: .now() + 15) { [weak self] in self?.finish(markChecked: false) } }
        func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
            webView.evaluateJavaScript(StaffWeb.readJS) { [weak self] r, _ in
                if r != nil { StaffWeb.apply(r) }
                self?.finish(markChecked: r != nil)
            }
        }
        func webView(_ webView: WKWebView, didFailProvisionalNavigation navigation: WKNavigation!, withError error: Error) { finish(markChecked: false) }
        func webView(_ webView: WKWebView, didFail navigation: WKNavigation!, withError error: Error) { finish(markChecked: false) }
        private func finish(markChecked: Bool) {
            if finished { return }
            finished = true
            if markChecked { Prefs.modeChecked = true }
            DispatchQueue.main.async { self.done() }
        }
    }
}
