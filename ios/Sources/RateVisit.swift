import SwiftUI

/* "How was your visit?" — once after a booked visit (2 h – 4 days later), as in the web app.
   4–5 stars invite a Google/Yandex/2GIS review, lower marks go to the management only. (ui/RateVisit.kt) */
func rateCandidate() -> JSON? {
    guard Repo.shared.settings.grow.b("rateOn", true) else { return nil }
    let now = Int64(Date().timeIntervalSince1970 * 1000)
    return Prefs.bookings
        .filter { !$0.b("rated") && !$0.b("banq") && $0.l("at") < now - 2 * 3600_000 && $0.l("at") > now - 4 * 86400_000 }
        .max { $0.l("at") < $1.l("at") }
}

private func markRated(_ id: Int64) {
    Prefs.bookings = Prefs.bookings.map { b in
        var x = b
        if x.l("id") == id { x["rated"] = true }
        return x
    }
}

struct RateVisit: View {
    let b: JSON
    let onClose: () -> Void
    @ObservedObject private var lang = LangStore.shared
    @ObservedObject private var repo = Repo.shared
    @State private var stars = 0
    @State private var step = 0
    @State private var note = ""

    private var id: Int64 { b.l("id") }
    private func t(_ k: String) -> String { L.tr(lang.lang, k) }

    private func send(_ c: String) {
        let body: JSON = ["p_device": Prefs.device, "p_stars": stars,
                          "p_comment": c.blank ? NSNull() as Any : c as Any,
                          "p_name": Prefs.name.blank ? NSNull() as Any : Prefs.name as Any,
                          "p_phone": Prefs.phone.digits.count < 9 ? NSNull() as Any : Prefs.phone as Any,
                          "p_booking": (id >= 1 && id < 1_000_000_000_000) ? id as Any : NSNull() as Any]
        Task { _ = await Net.rpc("uno_feedback_add", body) }
    }
    private func close(_ mark: Bool) { if mark { markRated(id) }; onClose() }

    var body: some View {
        ZStack(alignment: .bottom) {
            Color(argb: 0x9E030610).ignoresSafeArea().onTapGesture { close(true) }
            VStack(spacing: 0) { content }
                .padding(.horizontal, 18).padding(.top, 22).padding(.bottom, 14)
                .frame(maxWidth: 460)
                .background(RoundedRectangle(cornerRadius: 22).fill(LinearGradient(colors: [Color(argb: 0xFF141B33), Color(argb: 0xFF0B1022)], startPoint: .top, endPoint: .bottom)))
                .overlay(RoundedRectangle(cornerRadius: 22).strokeBorder(Color(argb: 0x1FFFFFFF), lineWidth: 1))
                .contentShape(Rectangle()).onTapGesture {}
                .padding(16)
        }
        .transition(.opacity)
    }

    private func title(_ s: String) -> some View { Text(s).font(.manr(20, .extrabold)).foregroundColor(.white).multilineTextAlignment(.center) }
    private func p(_ s: String) -> some View {
        Text(s).font(.manr(15)).foregroundColor(.white.opacity(0.78)).lineSpacing(5).multilineTextAlignment(.center)
            .padding(.top, 8).padding(.bottom, 12).fixedSize(horizontal: false, vertical: true)
    }
    private var row: some View {
        HStack(spacing: 6) {
            ForEach(1...5, id: \.self) { i in
                Text("★").font(.system(size: 40)).foregroundColor(i <= stars ? C.wGold : Color(argb: 0x38FFFFFF)).padding(2)
                    .onTapGesture {
                        stars = i
                        if step == 0 { step = 1; markRated(id); if i >= 4 { send("") } }
                    }
            }
        }
        .padding(.top, 10).padding(.bottom, 6)
    }
    private func later(_ s: String, _ mark: Bool) -> some View {
        Text(s).font(.manr(14, .semibold)).foregroundColor(.white.opacity(0.55)).padding(8).padding(.top, 10).onTapGesture { close(mark) }
    }

    @ViewBuilder private var content: some View {
        let g = repo.settings.grow
        if step == 0 {
            title(t("rt.title")); p(t("rt.sub")); row; later(t("rt.later"), false)
        } else if step == 1 && stars >= 4 {
            title(t("rt.thanks")); row; p(t("rt.ask"))
            let gl = g.s("reviewG").or(Ext.mapURL)
            WBtn(text: "⭐ " + t("rt.google")) { Ext.open(gl); close(true) }
            let y = g.s("reviewY")
            if !y.blank { WBtn(text: t("rt.yandex"), ghost: true) { Ext.open(y); close(true) }.padding(.top, 10) }
            let gis = g.s("review2gis")
            if !gis.blank { WBtn(text: t("rt.gis"), ghost: true) { Ext.open(gis); close(true) }.padding(.top, 10) }
            later(t("rt.close"), true)
        } else if step == 1 {
            title(t("rt.title")); row; p(t("rt.bad"))
            WInput(text: $note, lines: 4)
            WBtn(text: t("rt.send")) { send(note.trimmed); step = 2 }.padding(.top, 12)
            later(t("rt.close"), true)
        } else {
            title(t("rt.thanks")); p(t("rt.sent")); WBtn(text: t("rt.close")) { close(true) }
        }
    }
}
