import SwiftUI

/* ======= UNO tab: logo, quick actions, story, afisha, halls, contacts (ui/AboutScreen.kt) ======= */
struct AboutScreen: View {
    @ObservedObject private var lang = LangStore.shared
    @ObservedObject private var repo = Repo.shared
    @ObservedObject private var extra = Extra.shared
    @ObservedObject private var nav = AppNav.shared

    private var l: String { lang.lang }
    private func t(_ k: String) -> String { L.tr(l, k) }
    private var version: String { Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "" }

    var body: some View {
        WPage {
            VStack(spacing: 8) {
                logo
                Text("UNO Airways").font(.system(size: 32, weight: .heavy, design: .serif)).foregroundColor(C.pGold).padding(.top, 4)
                Text(t("about.sub")).font(.manr(16)).foregroundColor(.white.opacity(0.6))
            }
            .frame(maxWidth: .infinity).padding(.top, 6)
            HStack(spacing: 10) {
                Act(icon: "phone.fill", label: t("about.call")) { Ext.call() }
                Act(icon: "map.fill", label: t("about.map")) { Ext.open(Ext.mapURL) }
                Act(icon: "camera.fill", label: t("about.insta")) { Ext.open("https://www.instagram.com/\(Config.instagram)/") }
                Act(icon: "square.and.arrow.up", label: t("about.share")) { Ext.share(t("share.text") + " " + Config.siteURL.absoluteString) }
            }
            WCard {
                Text(t("about.story.t")).font(.manr(17, .bold)).foregroundColor(C.pGold)
                Text(t("about.story")).font(.manr(16)).foregroundColor(.white.opacity(0.88)).lineSpacing(7).padding(.top, 8)
                    .fixedSize(horizontal: false, vertical: true)
            }
            if !extra.events.isEmpty {
                WH2(text: "🎶 " + t("ab.events"))
                ForEach(extra.events) { e in
                    NewsCard(img: e.img, title: e.title(l), text: e.text(l), top: "📅 " + evDate(e), button: t("ab.bookEv")) {
                        let f = DateFormatter(); f.locale = Locale(identifier: "en_US_POSIX"); f.dateFormat = "yyyy-MM-dd HH:mm"
                        nav.bookMode = 0
                        nav.bookPreAt = f.date(from: e.date + " " + e.time.or("19:00")) ?? Date()
                        nav.tab = 1
                    }
                }
            }
            if !extra.halls.isEmpty {
                WH2(text: "🏛 " + t("ab.halls"))
                ForEach(extra.halls) { h in
                    NewsCard(img: h.img, title: h.name(l), text: h.desc(l), top: h.cap > 0 ? "👥 " + t("ab.cap").replacingOccurrences(of: "%@", with: String(h.cap)) : "", topAfterTitle: true)
                }
                WBtn(text: "💍 " + t("ab.banq")) { nav.bookMode = 1; nav.tab = 1 }.padding(.top, 4)
            }
            WCard(pad: 0) {
                WRow(icon: "mappin.and.ellipse", title: t("about.address"), sub: Config.address, first: true) { Ext.open(Ext.mapURL) }
                WRow(icon: "phone.fill", title: t("about.op"), sub: Config.phonePretty, first: false) { Ext.call() }
                WRow(icon: "music.note", title: t("about.music"), sub: t("about.music.t"), first: false)
                WRow(icon: "person.3.fill", title: t("about.seats"), sub: t("about.seats.t"), first: false)
                WRow(icon: "gift.fill", title: t("about.events"), sub: t("about.events.t"), first: false)
            }
            Text(t("about.privacy")).font(.manr(13)).underline().foregroundColor(C.pGold)
                .frame(maxWidth: .infinity).padding(.top, 4)
                .onTapGesture { UIApplication.shared.open(Config.privacyURL) }
            Text("iOS · " + t("about.version") + " " + version).font(.manr(12)).foregroundColor(.white.opacity(0.45))
                .frame(maxWidth: .infinity).padding(.top, 2)
        }
        .onAppear { Task { await extra.load() } }
    }

    @ViewBuilder private var logo: some View {
        let shape = RoundedRectangle(cornerRadius: 28, style: .continuous)
        Group {
            if !repo.settings.logoId.blank { RemoteImage(url: repo.media(repo.settings.logoId)) }
            else { Image(uiImage: Bundle.main.path(forResource: "uno_logo", ofType: "png").flatMap { UIImage(contentsOfFile: $0) } ?? UIImage(named: "Logo") ?? UIImage()).resizable().scaledToFill() }
        }
        .frame(width: 120, height: 120).clipShape(shape)
        .shadow(color: C.pGold.opacity(0.25), radius: 18)
    }

    private func evDate(_ e: Extra.Ev) -> String {
        let f = DateFormatter(); f.locale = Locale(identifier: "en_US_POSIX"); f.dateFormat = "yyyy-MM-dd HH:mm"
        let tail = e.time.blank ? "" : " · " + e.time
        guard let d = f.date(from: e.date + " " + e.time.or("12:00")) else { return e.date + tail }
        return fmtDate(d, "EEE, d MMMM", l) + tail
    }
}

private struct Act: View {
    let icon: String
    let label: String
    let action: () -> Void
    var body: some View {
        Button(action: action) {
            VStack(spacing: 8) {
                Image(systemName: icon).font(.system(size: 20, weight: .medium)).foregroundColor(C.pGold).frame(height: 22)
                Text(label).font(.manr(12, .semibold)).foregroundColor(C.pGold).lineLimit(1).minimumScaleFactor(0.75)
            }
            .padding(.vertical, 14).padding(.horizontal, 4)
            .frame(maxWidth: .infinity)
            .background(RoundedRectangle(cornerRadius: 18).fill(C.pageMid).overlay(RoundedRectangle(cornerRadius: 18).fill(wCardBg)))
            .overlay(RoundedRectangle(cornerRadius: 18).strokeBorder(C.wLine, lineWidth: 1))
        }.buttonStyle(PressDim())
    }
}
