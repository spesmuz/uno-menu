import SwiftUI
import WebKit
import UIKit

/* The live UNO menu (photos, videos, prices — always current, managed from the admin panel) */
struct MenuView: View {
    @StateObject private var model = WebModel()
    var body: some View {
        ZStack {
            Config.bg.ignoresSafeArea()
            WebView(model: model).ignoresSafeArea()   /* full screen; the page keeps its header/footer clear of the clock and the tab bar (insets sent from here) */
            if model.loading && !model.failed {
                VStack(spacing: 18) {
                    Image("Logo").resizable().scaledToFit().frame(width: 140, height: 140)
                        .clipShape(RoundedRectangle(cornerRadius: 30, style: .continuous))
                    ProgressView().tint(Config.gold)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(Config.bg.ignoresSafeArea())
                .transition(.opacity)
            }
            if model.failed {
                VStack(spacing: 14) {
                    Image(systemName: "wifi.slash").font(.system(size: 44)).foregroundColor(Config.gold)
                    Text(L.t("offline.title")).font(.title3.bold())
                    Text(L.t("offline.text")).font(.subheadline).foregroundColor(.secondary).multilineTextAlignment(.center)
                    Button(action: { model.reload() }) {
                        Text(L.t("retry")).bold().padding(.horizontal, 28).padding(.vertical, 12)
                            .background(Config.gold).foregroundColor(.black).clipShape(Capsule())
                    }.padding(.top, 6)
                }
                .padding(32)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(Config.bg.ignoresSafeArea())
            }
        }
        .animation(.easeOut(duration: 0.35), value: model.loading)
    }
}

final class WebModel: NSObject, ObservableObject, WKNavigationDelegate, WKUIDelegate {
    @Published var loading = true
    @Published var failed = false
    weak var web: WKWebView?
    var loc: LocationBridge?
    private var loadedOnce = false

    override init() {
        super.init()
        /* profile saved in the "Profil" tab → the menu page gets the new name/phone right away */
        /* the page itself never scrolls: when the keyboard goes away, iOS can leave it shifted up (header cut off) — put it back */
        NotificationCenter.default.addObserver(forName: UIResponder.keyboardDidHideNotification, object: nil, queue: .main) { [weak self] _ in
            guard let sv = self?.web?.scrollView else { return }
            if sv.contentOffset != .zero { sv.setContentOffset(.zero, animated: true) }
        }
        NotificationCenter.default.addObserver(forName: .unoProfileChanged, object: nil, queue: .main) { [weak self] _ in
            guard let w = self?.web else { return }
            let js = ProfileBridge.script()
            w.configuration.userContentController.removeAllUserScripts()
            w.configuration.userContentController.addUserScript(WKUserScript(source: js, injectionTime: .atDocumentStart, forMainFrameOnly: true))
            w.evaluateJavaScript(js, completionHandler: nil)
        }
    }

    func reload() {
        failed = false; loading = true
        if let w = web {
            if w.url == nil { w.load(URLRequest(url: Config.siteURL)) } else { w.reload() }
        }
    }

    /* show the menu as soon as the page starts drawing, without waiting for every photo and video */
    func webView(_ webView: WKWebView, didCommit navigation: WKNavigation!) {
        (webView as? InsetWebView)?.resend()
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.2) { [weak self] in
            guard let self = self, !self.failed else { return }
            self.loadedOnce = true; self.loading = false
        }
    }
    func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
        (webView as? InsetWebView)?.resend()
        MenuVisibility.apply()
        loadedOnce = true; loading = false; failed = false
    }
    func webView(_ webView: WKWebView, didFail navigation: WKNavigation!, withError error: Error) { fail(error) }
    func webView(_ webView: WKWebView, didFailProvisionalNavigation navigation: WKNavigation!, withError error: Error) { fail(error) }
    private func fail(_ error: Error) {
        let e = error as NSError
        if e.code == NSURLErrorCancelled { return }
        if e.domain == "WebKitErrorDomain" && e.code == 102 { return }   /* frame load interrupted (handled link) */
        loading = false
        if !loadedOnce { failed = true }
    }
    func webViewWebContentProcessDidTerminate(_ webView: WKWebView) { webView.reload() }

    /* our site stays inside; phone, maps, Instagram, Telegram and other sites open in their own apps */
    func webView(_ webView: WKWebView, decidePolicyFor navigationAction: WKNavigationAction,
                 decisionHandler: @escaping (WKNavigationActionPolicy) -> Void) {
        guard let url = navigationAction.request.url else { decisionHandler(.cancel); return }
        let scheme = (url.scheme ?? "").lowercased()
        if scheme == "about" || scheme == "blob" || scheme == "data" { decisionHandler(.allow); return }
        if (scheme == "https" || scheme == "http") && url.host == Config.siteURL.host
            && url.path.hasPrefix(Config.siteURL.path) && navigationAction.targetFrame != nil {
            decisionHandler(.allow); return
        }
        if navigationAction.targetFrame?.isMainFrame == false && (scheme == "https" || scheme == "http") {
            decisionHandler(.allow); return     /* embedded frames */
        }
        decisionHandler(.cancel)
        UIApplication.shared.open(url, options: [:], completionHandler: nil)
    }
    /* target=_blank links */
    func webView(_ webView: WKWebView, createWebViewWith configuration: WKWebViewConfiguration,
                 for navigationAction: WKNavigationAction, windowFeatures: WKWindowFeatures) -> WKWebView? {
        if let url = navigationAction.request.url {
            if url.host == Config.siteURL.host { webView.load(navigationAction.request) }
            else { UIApplication.shared.open(url, options: [:], completionHandler: nil) }
        }
        return nil
    }
}

/* tells the page how much of the screen the clock (top) and the tab bar + home line (bottom) cover */
final class InsetWebView: WKWebView {
    private var sent = UIEdgeInsets(top: -1, left: -1, bottom: -1, right: -1)
    private var sentIsland = "-"
    override func layoutSubviews() {
        super.layoutSubviews()
        guard let win = window else { return }
        let safe = win.safeAreaInsets
        var bottom = safe.bottom
        var left = safe.left, right = safe.right
        /* the clock is hidden. Portrait: the header row goes up beside the camera island (the page keeps clear of it).
           Landscape: the menu runs edge to edge, under the island too. */
        let landscape = bounds.width > bounds.height
        var top: CGFloat = landscape ? 4 : max(safe.top, 10)
        var island = ""
        if !landscape {
            if safe.top >= 56 { island = String(format: "{x:%.1f,y:11.3,w:126,h:37.4}", (bounds.width - 126) / 2) }        // Dynamic Island
            else if safe.top >= 40 { island = String(format: "{x:%.1f,y:0,w:162,h:32}", (bounds.width - 162) / 2) }      // notch
            if !island.isEmpty { top = 0 }
        } else { left = 0; right = 0 }
        bottom = max(bottom, UNOBar.reserved(landscape, safe: safe.bottom))   /* our floating tab bar */
        top = max(0, top); bottom = max(0, bottom)
        if abs(top - sent.top) < 0.5 && abs(bottom - sent.bottom) < 0.5 && abs(left - sent.left) < 0.5 && abs(right - sent.right) < 0.5 && island == sentIsland { return }
        sent = UIEdgeInsets(top: top, left: left, bottom: bottom, right: right); sentIsland = island
        evaluateJavaScript("window.UNO_INSETS={t:\(Int(top.rounded())),b:\(Int(bottom.rounded())),l:\(Int(left.rounded())),r:\(Int(right.rounded())),island:\(island.isEmpty ? "null" : island)};window.dispatchEvent(new Event('resize'));", completionHandler: nil)
    }
    func resend() { sent = UIEdgeInsets(top: -1, left: -1, bottom: -1, right: -1); sentIsland = "-"; setNeedsLayout() }
}

/* The menu page stays alive under the other tabs. While it is not on screen (another tab, app in the background)
   its videos and animations are stopped, so the phone does not decode video and redraw the page for nobody. */
enum MenuVisibility {
    static weak var web: WKWebView?
    private static var on = true
    static func set(_ v: Bool) {
        if v == on { return }
        on = v
        apply()
    }
    static func apply() {
        guard let w = web else { return }
        if #available(iOS 15.0, *) { w.setAllMediaPlaybackSuspended(!on, completionHandler: nil) }
        w.evaluateJavaScript("window.UNO_APPVIS&&window.UNO_APPVIS(\(on))", completionHandler: nil)
    }
}

struct WebView: UIViewRepresentable {
    @ObservedObject var model: WebModel
    func makeUIView(context: Context) -> WKWebView {
        let c = WKWebViewConfiguration()
        c.allowsInlineMediaPlayback = true
        c.mediaTypesRequiringUserActionForPlayback = []          /* dish videos play by themselves */
        c.applicationNameForUserAgent = "UNOAirwaysApp/" + (Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "1")
        c.websiteDataStore = .default()
        if #available(iOS 14.0, *) { c.limitsNavigationsToAppBoundDomains = true }   /* enables offline cache (service worker) */
        c.userContentController.addUserScript(WKUserScript(source: ProfileBridge.script(), injectionTime: .atDocumentStart, forMainFrameOnly: true))
        let loc = LocationBridge()
        c.userContentController.add(loc, name: "unoLocate")
        c.userContentController.add(LangBridge(), name: "unoLang")   /* the menu tells the app which language was chosen */
        c.userContentController.add(ChromeBridge(), name: "unoChrome")
        c.userContentController.add(WaiterBridge(), name: "unoWaiter")   /* waiter page: its session, so the rotation push reaches this phone */   /* admin / kassa pages: hide the guest tab bar */
        let w = InsetWebView(frame: .zero, configuration: c)
        loc.web = w
        model.loc = loc
        w.navigationDelegate = model
        w.uiDelegate = model
        w.isOpaque = false
        w.backgroundColor = Config.uiBg
        w.scrollView.backgroundColor = Config.uiBg
        w.scrollView.contentInsetAdjustmentBehavior = .never
        w.scrollView.bounces = false
        if #available(iOS 26.0, *) {        /* no dark fade under the tab bar / above the content: the background stays whole */
            w.scrollView.topEdgeEffect.isHidden = true
            w.scrollView.bottomEdgeEffect.isHidden = true
        }
        w.allowsBackForwardNavigationGestures = false
        w.allowsLinkPreview = false
        if #available(iOS 16.4, *) { w.isInspectable = false }
        model.web = w
        MenuVisibility.web = w
        w.load(URLRequest(url: Config.siteURL))
        return w
    }
    func updateUIView(_ uiView: WKWebView, context: Context) {}
}

/* window.webkit.messageHandlers.unoChrome.postMessage("staff" | "guest"): admin and kassa pages have their own bottom bar */
final class ChromeStore: ObservableObject {
    static let shared = ChromeStore()
    @Published var staff = false
}
final class ChromeBridge: NSObject, WKScriptMessageHandler {
    func userContentController(_ userContentController: WKUserContentController, didReceive message: WKScriptMessage) {
        let staff = (message.body as? String) == "staff"
        DispatchQueue.main.async {
            if ChromeStore.shared.staff != staff { ChromeStore.shared.staff = staff }
            /* tell the page the bar is gone, so it stops leaving room for it */
            message.webView?.evaluateJavaScript("document.documentElement.classList.toggle('nat-nobar',\(staff))", completionHandler: nil)
        }
    }
}
/* window.webkit.messageHandlers.unoWaiter.postMessage(token | "") */
final class WaiterBridge: NSObject, WKScriptMessageHandler {
    func userContentController(_ userContentController: WKUserContentController, didReceive message: WKScriptMessage) {
        let t = (message.body as? String) ?? ""
        DispatchQueue.main.async { PushManager.shared.setWaiter(t) }
    }
}
/* window.webkit.messageHandlers.unoLang.postMessage("uz" | "ru" | "en") */
final class LangBridge: NSObject, WKScriptMessageHandler {
    func userContentController(_ userContentController: WKUserContentController, didReceive message: WKScriptMessage) {
        if let l = message.body as? String { LangStore.shared.set(l) }
    }
}
