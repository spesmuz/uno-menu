import SwiftUI
import UIKit
import UserNotifications

enum Config {
    static let siteURL = URL(string: "https://spesmuz.github.io/uno-menu/")!
    static let privacyURL = URL(string: "https://spesmuz.github.io/uno-menu/privacy.html")!
    static let supabaseURL = "https://eaxavnixuqgwashplnhz.supabase.co"
    static let supabaseKey = "sb_publishable_gILXDU_L8vepyEbsF87Tcg_hYyMpril"
    static let phone = "+998918816979"
    static let phonePretty = "+998 91 881 69 79"
    static let instagram = "uno_airways_restaurante"
    static let address = "Farg'ona sh., Sohibqiron Temur ko'chasi, 30"
    static let gold = Color(red: 0xE8 / 255, green: 0xB0 / 255, blue: 0x4B / 255)
    static let bg = Color(red: 0x0E / 255, green: 0x0F / 255, blue: 0x12 / 255)
    static let card = Color(red: 0x1A / 255, green: 0x1B / 255, blue: 0x20 / 255)
    static let uiBg = UIColor(red: 0x0E / 255, green: 0x0F / 255, blue: 0x12 / 255, alpha: 1)
}

final class AppDelegate: NSObject, UIApplicationDelegate, UNUserNotificationCenterDelegate {
    func application(_ application: UIApplication, didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]? = nil) -> Bool {
        UNUserNotificationCenter.current().delegate = self
        PushManager.shared.start(application)
        return true
    }
    func application(_ application: UIApplication, didRegisterForRemoteNotificationsWithDeviceToken deviceToken: Data) {
        PushManager.shared.setAPNs(deviceToken)
    }
    /* show reminders and calls even while the app is open */
    func userNotificationCenter(_ center: UNUserNotificationCenter, willPresent notification: UNNotification,
                                withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void) {
        completionHandler([.banner, .sound])
    }
    /* "How was your visit?" tapped: show the question on the menu */
    func userNotificationCenter(_ center: UNUserNotificationCenter, didReceive response: UNNotificationResponse, withCompletionHandler completionHandler: @escaping () -> Void) {
        if (response.notification.request.content.userInfo["kind"] as? String) == "rate" {
            DispatchQueue.main.async { AppNav.shared.tab = 0; NotificationCenter.default.post(name: .unoRateCheck, object: nil) }
        }
        completionHandler()
    }
}

extension Notification.Name { static let unoRateCheck = Notification.Name("uno.rateCheck") }

@main
struct UNOAirwaysApp: App {
    @UIApplicationDelegateAdaptor(AppDelegate.self) var delegate
    var body: some Scene {
        WindowGroup { RootView().preferredColorScheme(.dark).statusBarHidden(true).fullScreenOverlays().dynamicTypeSize(.xSmall ... .large) }   // a huge system text setting must not break the layout
    }
}

/* full screen: no clock / battery bar, home line fades out */
extension View {
    @ViewBuilder func fullScreenOverlays() -> some View {
        if #available(iOS 16.0, *) { self.persistentSystemOverlays(.hidden) } else { self }
    }
}

/* bottom inset of the screen itself; geo.safeAreaInsets grows by the keyboard's height while it is up */
private func homeIndicator(_ fallback: CGFloat) -> CGFloat {
    let w = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.flatMap { $0.windows }.first { $0.isKeyWindow }
    return w?.safeAreaInsets.bottom ?? min(fallback, 34)
}

/* The native app, as on Android: Menyu · Bron · UNO · Profil with the floating bar on phones; the menu alone on a table tablet.
   Staff phones (waiter, attendance, admin, cashier) open their web page instead. */
struct RootView: View {
    @ObservedObject private var nav = AppNav.shared
    @ObservedObject private var lang = LangStore.shared
    @ObservedObject private var repo = Repo.shared
    @ObservedObject private var news = NewsStore.shared
    @ObservedObject private var dm = DeviceMode.shared
    @ObservedObject private var th = Th.shared
    @Environment(\.scenePhase) private var phase
    @State private var rate: JSON? = nil
    @State private var probing = !Prefs.modeChecked || Prefs.deviceMode.isEmpty   // a phone set up in the page before this version: read its role again
    @State private var table = Prefs.table
    @State private var veil = false          // blurred screen with the logo while the phone turns
    @State private var veilTok = 0

    private var webPage: String? { nav.web ?? dm.staffPage }

    /* the screen blurs and shows the logo, the new layout appears under it, then the veil fades away */
    private func showVeil() {
        veilTok += 1; let tok = veilTok
        var t = Transaction(); t.disablesAnimations = true
        withTransaction(t) { veil = true }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.75) {
            if tok == veilTok { withAnimation(.easeOut(duration: 0.35)) { veil = false } }
        }
    }

    var body: some View {
        GeometryReader { geo in
            let land = geo.size.width > geo.size.height
            let safeB = homeIndicator(geo.safeAreaInsets.bottom)
            let tabs = min(geo.size.width, geo.size.height) < 600 && table.isEmpty
            let barPad: CGFloat = land ? 6 : max(8, safeB - 12)
            let insB: CGFloat = tabs ? Bar.height(land) + barPad + 6 : 0
            ZStack(alignment: .bottom) {
                th.p.ink.ignoresSafeArea()
                // the menu stays alive under the pages (its carousel position and video are kept)
                MenuScreen(table: table, bottomInset: insB)
                    .ignoresSafeArea(.container, edges: .bottom)
                    .ignoresSafeArea(.keyboard)
                if tabs {
                    Group {
                        switch nav.tab {
                        case 1: BookingScreen()
                        case 2: AboutScreen()
                        case 3: ProfileScreen()
                        default: EmptyView()
                        }
                    }
                    .environment(\.locale, L.locale)
                    Group {
                        TabBar(land: land, dot: news.unseen && nav.tab != 3)
                            .padding(.bottom, barPad)
                            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottom)
                            .ignoresSafeArea(.container, edges: .bottom)
                            .ignoresSafeArea(.keyboard, edges: .bottom)
                    }
                }
                if nav.aiOpen {
                    AiChatScreen { withAnimation(.easeOut(duration: 0.22)) { nav.aiOpen = false } }
                        .transition(.move(edge: .bottom).combined(with: .opacity))
                        .zIndex(6)
                }
                if let b = rate, nav.tab == 0, webPage == nil, !nav.aiOpen {
                    RateVisit(b: b) { withAnimation(.easeOut(duration: 0.2)) { rate = nil } }.zIndex(5)
                }
                if let p = webPage {
                    WebScreen(page: p) { nav.web = nil; table = Prefs.table }
                        .id(p)
                        .ignoresSafeArea()
                        .zIndex(10)
                }
                if veil {
                    RotateVeil().ignoresSafeArea().zIndex(20).transition(.opacity).allowsHitTesting(false)
                }
                if probing {
                    ModeProbe { probing = false; table = Prefs.table }.frame(width: 2, height: 2).opacity(0.01).allowsHitTesting(false)
                }
            }
            .onChange(of: land) { _ in showVeil() }
        }
        /* the veil shows only when the layout really turns (portrait ⇄ landscape); tilting the phone flat and back,
           or turning it with the rotation lock on, no longer flashes the logo over the menu */
        .onAppear {
            UIDevice.current.beginGeneratingDeviceOrientationNotifications()
            Sfx.setup()
            KeyboardDismiss.install()
            /* screenshots in CI open a chosen tab: -tab 1 */
            let a = ProcessInfo.processInfo.arguments
            if let i = a.firstIndex(of: "-tab"), i + 1 < a.count, let n = Int(a[i + 1]) { nav.tab = n }
            if !repo.settings.raw.isEmpty { th.set(repo.settings.theme) }
        }
        .task {
            /* menu data: now, and every 5 minutes while open (the admin may change prices or dishes) */
            while !Task.isCancelled {
                await repo.refresh()
                let vids = repo.dishes.map { $0.videoId }.filter { !$0.blank }
                VideoPreload.start(vids.compactMap { repo.media($0, video: true) })
                if rate == nil { rate = rateCandidate() }
                try? await Task.sleep(nanoseconds: 5 * 60 * 1_000_000_000)
            }
        }
        .task(id: lang.lang) { await news.load(lang.lang) }
        .task { try? await Task.sleep(nanoseconds: 2_500_000_000); if rate == nil { rate = rateCandidate() } }
        .onChange(of: repo.settings.theme) { t in if !repo.settings.raw.isEmpty { th.set(t) } }
        .onChange(of: phase) { p in
            guard p == .active else { return }
            table = Prefs.table
            Task { await repo.refreshSettings() }
            if rate == nil { rate = rateCandidate() }
        }
        .onChange(of: dm.mode) { _ in table = Prefs.table }
        .onChange(of: nav.tab) { t in if t == 3 { news.markSeen() } }
        .animation(.easeOut(duration: 0.25), value: nav.aiOpen)
        .onReceive(NotificationCenter.default.publisher(for: .unoRateCheck)) { _ in if rate == nil { rate = rateCandidate() } }
    }
}

private struct RotateVeil: View {
    @ObservedObject private var repo = Repo.shared
    @ObservedObject private var th = Th.shared
    var body: some View {
        ZStack {
            Rectangle().fill(.ultraThinMaterial)
            th.p.ink.opacity(0.55)
            VStack(spacing: 14) {
                Group {
                    if !repo.settings.logoId.isEmpty { RemoteImage(url: repo.media(repo.settings.logoId), fill: false) }
                    else { Image(uiImage: Bundle.main.path(forResource: "uno_logo", ofType: "png").flatMap { UIImage(contentsOfFile: $0) } ?? UIImage(named: "Logo") ?? UIImage()).resizable().scaledToFit() }
                }
                .frame(width: 210, height: 210)
                .shadow(color: th.p.gold.opacity(0.45), radius: 34)
            }
        }
    }
}
