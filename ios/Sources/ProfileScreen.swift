import SwiftUI
import PhotosUI

/* ======= Profil tab: me (name, phone, photo, birthday), news, UNO Miles, invite a friend, gift certificate, birthday gift (ui/ProfileScreen.kt) ======= */

private func ready(_ n: String, _ p: String) -> Bool { n.trimmed.count >= 2 && p.digits.count >= 9 }
private func pfKey(_ n: String, _ p: String) -> String { n.trimmed + "|" + p.digits }
func ph9(_ p: String) -> String { String(p.digits.suffix(9)) }
private func initials(_ n: String) -> String {
    let s = n.trimmed.split(whereSeparator: { $0 == " " || $0 == "\n" || $0 == "\t" }).prefix(2).compactMap { $0.first.map(String.init) }.joined().uppercased()
    return s.isEmpty ? "?" : s
}
private func isoStr(_ d: Date) -> String { let f = DateFormatter(); f.locale = Locale(identifier: "en_US_POSIX"); f.dateFormat = "yyyy-MM-dd"; return f.string(from: d) }

func decodeDataUrl(_ s: String) -> UIImage? {
    guard !s.blank else { return nil }
    let b64 = s.range(of: ",").map { String(s[$0.upperBound...]) } ?? s
    return Data(base64Encoded: b64, options: .ignoreUnknownCharacters).flatMap { UIImage(data: $0) }
}

/* 360×360 JPEG data URL, like the web's squarePhoto */
func squarePhoto(_ img: UIImage) -> String? {
    let w = img.size.width, h = img.size.height
    guard w > 0, h > 0 else { return nil }
    let fmt = UIGraphicsImageRendererFormat(); fmt.scale = 1; fmt.opaque = true
    let out = UIGraphicsImageRenderer(size: CGSize(width: 360, height: 360), format: fmt).image { _ in
        let k = 360 / min(w, h)
        let dw = w * k, dh = h * k
        img.draw(in: CGRect(x: (360 - dw) / 2, y: (360 - dh) / 2, width: dw, height: dh))
    }
    guard let d = out.jpegData(compressionQuality: 0.72) else { return nil }
    return "data:image/jpeg;base64," + d.base64EncodedString()
}

struct PhotoPicker: UIViewControllerRepresentable {
    let done: (UIImage?) -> Void
    func makeUIViewController(context: Context) -> PHPickerViewController {
        var c = PHPickerConfiguration(); c.filter = .images; c.selectionLimit = 1
        let v = PHPickerViewController(configuration: c); v.delegate = context.coordinator; return v
    }
    func updateUIViewController(_ v: PHPickerViewController, context: Context) {}
    func makeCoordinator() -> Co { Co(done) }
    final class Co: NSObject, PHPickerViewControllerDelegate {
        let done: (UIImage?) -> Void
        init(_ d: @escaping (UIImage?) -> Void) { done = d }
        func picker(_ picker: PHPickerViewController, didFinishPicking results: [PHPickerResult]) {
            guard let it = results.first?.itemProvider, it.canLoadObject(ofClass: UIImage.self) else { done(nil); return }
            it.loadObject(ofClass: UIImage.self) { o, _ in DispatchQueue.main.async { self.done(o as? UIImage) } }
        }
    }
}

struct ProfileScreen: View {
    @ObservedObject private var lang = LangStore.shared
    @ObservedObject private var repo = Repo.shared
    @ObservedObject private var news = NewsStore.shared
    @ObservedObject private var nav = AppNav.shared

    @State private var name = Prefs.name
    @State private var phone = Prefs.phone.or("+998 ")
    @State private var saved = Prefs.savedKey.or(Prefs.custSynced && ready(Prefs.name, Prefs.phone) ? pfKey(Prefs.name, Prefs.phone) : "")
    @State private var bday = Prefs.bdayLocked ? Prefs.bday : ""
    @State private var bdayInput = ""
    @State private var savedMsg = false
    @State private var photo = Prefs.photo
    @State private var bonus: JSON? = nil
    @State private var txOpen = false
    @State private var ref = ""
    @State private var refMsg: (Bool, String)? = nil
    @State private var refSet = Prefs.refSet
    @State private var giftCode = ""
    @State private var giftRes: JSON? = nil
    @State private var bg: JSON? = nil
    @State private var bgOpened = Prefs.giftOpened
    @State private var fireworks = false
    @State private var picking = false
    @State private var syncTick = 0

    private var l: String { lang.lang }
    private func t(_ k: String) -> String { L.tr(l, k) }
    private var grow: JSON { repo.settings.grow }
    private var isReady: Bool { ready(Prefs.name, Prefs.phone) }
    private var dirty: Bool { pfKey(name, phone) != saved || (!bdayInput.blank && bday.blank) }

    @MainActor private func syncCustomer(_ withPhoto: Bool) async -> Bool {
        guard ready(Prefs.name, Prefs.phone) else { return false }
        var a: JSON = ["p_device": Prefs.device, "p_name": Prefs.name, "p_phone": Prefs.phone, "p_platform": "ios", "p_lang": l]
        if withPhoto { a["p_photo"] = Prefs.photo }
        let r = await Net.rpc("uno_customer_save", a)
        if r.ok { Prefs.custSynced = true }
        return r.ok
    }
    @MainActor private func syncBday() async {
        guard ready(Prefs.name, Prefs.phone) else { return }
        let r = await Net.rpc("uno_my_birthday", ["p_device": Prefs.device])
        guard r.ok else { return }
        let raw = r.body.trimmed
        let v = raw.trimmingCharacters(in: CharacterSet(charactersIn: "\""))
        if v.count == 10 { bday = v; Prefs.bday = v; Prefs.bdayLocked = true }
        else if raw == "null" { bday = ""; Prefs.bday = ""; Prefs.bdayLocked = false }
    }
    @MainActor private func loadBonus() async {
        guard grow.b("bonusOn"), ready(Prefs.name, Prefs.phone) else { return }
        let r = await Net.rpc("uno_bonus_me", ["p_device": Prefs.device])
        if r.ok { bonus = r.obj }
    }
    @MainActor private func loadGift() async {
        guard grow.b("bdayOn"), ready(Prefs.name, Prefs.phone) else { bg = nil; return }
        let r = await Net.rpc("uno_bday_gift", ["p_device": Prefs.device, "p_lang": l])
        if r.ok { bg = r.obj }
    }
    @MainActor private func syncAll() async {
        if !Prefs.custSynced { _ = await syncCustomer(true) }
        await syncBday(); await loadBonus(); await loadGift()
    }

    private func save() {
        if savedMsg || !ready(name, phone) { return }
        let n = name.trimmed, p = phone.trimmed
        name = n; phone = p
        Prefs.name = n; Prefs.phone = p; Prefs.savedKey = pfKey(n, p); saved = Prefs.savedKey
        let bd = bday.blank ? bdayInput : ""
        savedMsg = true
        Task { @MainActor in
            if await syncCustomer(true) {
                if !bd.blank {
                    let r = await Net.rpc("uno_customer_extra", ["p_device": Prefs.device, "p_birthday": bd])
                    if let v = r.obj?.s("birthday"), v.count == 10 { bday = v; Prefs.bday = v; Prefs.bdayLocked = true }
                    bdayInput = ""
                }
                bonus = nil; await loadBonus(); await syncBday()
                try? await Task.sleep(nanoseconds: 600_000_000)
                await loadGift()
            }
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 2) { savedMsg = false }
    }

    private func picked(_ img: UIImage?) {
        picking = false
        guard let i = img, let d = squarePhoto(i) else { return }
        Prefs.photo = d; photo = d
        if ready(name, phone) { Prefs.name = name.trimmed; Prefs.phone = phone.trimmed }
        Task { _ = await syncCustomer(true) }
    }

    var body: some View {
        ZStack {
            WPage {
                WH1(text: t("tab.profile"))
                WH2(text: t("pf.me"))
                meCard
                WHint(text: t("pf.hint"))
                HStack(alignment: .center) {
                    WH2(text: t("pf.news"))
                    Spacer()
                    Button {
                        Task { await news.load(l); news.markSeen() }
                    } label: {
                        Text("↻").font(.system(size: 16)).foregroundColor(C.pGold).frame(width: 34, height: 34)
                            .background(Circle().fill(Color(argb: 0x14FFFFFF))).overlay(Circle().strokeBorder(C.wLine, lineWidth: 1))
                    }.buttonStyle(PlainTap()).padding(.top, 10).padding(.trailing, 6)
                }
                if news.items.isEmpty {
                    WCard { Text(news.failed ? t("offline.text") : t("pf.noNews")).font(.manr(15)).foregroundColor(.white.opacity(0.6)).frame(maxWidth: .infinity).multilineTextAlignment(.center) }
                }
                ForEach(news.items) { n in
                    NewsCard(img: n.img, title: n.title, text: n.text, bottom: n.at.map { "📅 " + fmtDate($0, "d MMMM yyyy", l) } ?? "")
                }
                if grow.b("bonusOn") { bonusSection }
                if grow.b("giftOn") { giftSection }
                if grow.b("bdayOn") && (bg?.b("on", true) ?? true) {
                    GiftCard(d: bg, bday: bday, opened: bgOpened, guest: Prefs.name, g: grow, l: l,
                             onBook: { nav.bookMode = 0; nav.bookPreOcc = 1; nav.tab = 1 },
                             onOpen: {
                                guard let d = bg else { return }
                                fireworks = true
                                DispatchQueue.main.asyncAfter(deadline: .now() + 1.1) { let today = d.s("today"); Prefs.giftOpened = today; bgOpened = today }
                                DispatchQueue.main.asyncAfter(deadline: .now() + 4.7) { fireworks = false }
                             })
                        .padding(.bottom, 14)
                }
            }
            if fireworks { Fireworks().allowsHitTesting(false).ignoresSafeArea() }
        }
        .sheet(isPresented: $picking) { PhotoPicker { picked($0) }.ignoresSafeArea() }
        .task(id: l) { await news.load(l); news.markSeen() }
        .task(id: "\(isReady)|\(jsonString(grow))|\(syncTick)") { await syncAll() }
    }

    /* ---- name, phone, photo, birthday ---- */
    private var meCard: some View {
        WCard {
            HStack(spacing: 14) {
                ZStack(alignment: .bottomTrailing) {
                    ZStack {
                        Circle().fill(LinearGradient(colors: [C.pGold.opacity(0.35), C.pGold.opacity(0.12)], startPoint: .topLeading, endPoint: .bottomTrailing))
                        if let img = decodeDataUrl(photo) { Image(uiImage: img).resizable().scaledToFill().clipShape(Circle()) }
                        else { Text(initials(name)).font(.manr(24, .extrabold)).foregroundColor(C.pGold) }
                    }
                    .frame(width: 78, height: 78)
                    .overlay(Circle().strokeBorder(C.pGold.opacity(0.6), lineWidth: 1.5))
                    Text("📷").font(.system(size: 12)).frame(width: 26, height: 26)
                        .background(Circle().fill(C.pGold)).overlay(Circle().strokeBorder(Color(argb: 0x66000000), lineWidth: 1.5))
                        .offset(x: 2, y: 2)
                }
                .frame(width: 78, height: 78)
                .contentShape(Rectangle())
                .onTapGesture { picking = true }
                VStack(spacing: 12) {
                    WInput(text: $name, ph: t("pf.name"))
                    WInput(text: $phone, ph: t("book.phone"), kb: .phonePad)
                }
            }
            Spacer().frame(height: 12)
            WLabel(text: "🎂 " + t("pf.bday"))
            if !bday.blank {
                HStack {
                    Text(longDay(bday, l)).font(.manr(16, .bold)).foregroundColor(.white)
                    Spacer()
                    Text("🔒").opacity(0.6)
                }
                .padding(.horizontal, 14).frame(minHeight: 44)
                .background(RoundedRectangle(cornerRadius: 12).fill(Color(argb: 0x38000000)))
                .overlay(RoundedRectangle(cornerRadius: 12).strokeBorder(Color(argb: 0x1FFFFFFF), lineWidth: 1))
                .padding(.top, 6)
                WHint(text: t("pf.bdayLocked")).padding(.top, 4).offset(x: -6)
            } else {
                let def = Calendar.current.date(byAdding: .year, value: -25, to: Date()) ?? Date()
                WDatePick(text: bdayInput.blank ? "dd.mm.yyyy" : dmy(bdayInput),
                          date: Binding(get: { isoDay(bdayInput) ?? def }, set: { bdayInput = isoStr($0) }),
                          range: (Calendar.current.date(byAdding: .year, value: -100, to: Date()) ?? Date())...Date())
                    .padding(.top, 6)
                WHint(text: (grow.b("bdayOn") ? t("pf.bdayHint") + " " : "") + t("pf.bdayOnce")).padding(.top, 4).offset(x: -6)
            }
            if !photo.blank {
                Text(t("pf.photoDel")).font(.manr(13)).foregroundColor(Color(argb: 0xE6FFA096)).padding(.top, 10)
                    .onTapGesture { Prefs.photo = ""; photo = ""; Task { _ = await syncCustomer(true) } }
            }
            if savedMsg || dirty {
                WBtn(text: savedMsg ? "✓ " + t("pf.saved") : t("pf.save")) { save() }.padding(.top, 12)
            }
        }
    }

    /* ---- UNO Miles, invite a friend ---- */
    @ViewBuilder private var bonusSection: some View {
        WH2(text: "💳 " + t("bn.title"))
        if !isReady {
            WCard { Text(t("bn.need")).font(.manr(15)).foregroundColor(.white.opacity(0.75)).fixedSize(horizontal: false, vertical: true) }
        } else {
            let b = bonus ?? [:]
            MilesPass(d: b, g: grow, name: Prefs.name, phone: Prefs.phone, l: l)
            let pct = b.i("pct") > 0 ? b.i("pct") : grow.i("bonusPct", 5)
            Text(t("bn.how").replacingOccurrences(of: "%@", with: String(pct))).font(.manr(14)).foregroundColor(.white.opacity(0.75)).lineSpacing(4)
                .padding(.horizontal, 2).fixedSize(horizontal: false, vertical: true)
            let tx = b.a("tx") ?? []
            if !tx.isEmpty {
                WCard(pad: 0) {
                    ForEach(Array(tx.prefix(txOpen ? 10 : 1).enumerated()), id: \.offset) { item in
                        let x = item.element
                        let amt = Int64(x.d("amount"))
                        let at = isoDay(x.s("at")).map { fmtDate($0, "d MMM", l) } ?? ""
                        let k = x.s("kind") == "spend" ? "bn.spend" : x.s("kind") == "ref" ? "bn.ref" : "bn.earn"
                        WRow(icon: nil, title: t(k), sub: at, first: item.offset == 0) {
                            Text((amt > 0 ? "+" : "") + fmtL(amt, l)).font(.manr(15, .bold)).foregroundColor(amt < 0 ? Color(argb: 0xFFFF9A8A) : C.green)
                        }
                    }
                    if tx.count > 1 {
                        Rectangle().fill(Color(argb: 0x14FFFFFF)).frame(height: 1)
                        Text(txOpen ? "▴ " + t("bn.less") : "▾ " + t("bn.all") + " (\(tx.count))").font(.manr(14, .bold)).foregroundColor(C.pGold)
                            .frame(maxWidth: .infinity).padding(12).contentShape(Rectangle())
                            .onTapGesture { txOpen.toggle() }
                    }
                }
            }
        }
        let rbB = Int64(bonus?.d("ref") ?? 0)
        let rb = rbB > 0 ? rbB : Int64(grow.d("refBonus"))
        if rb > 0 && isReady {
            WH2(text: "🤝 " + t("rf.title"))
            WCard {
                Text(t("rf.how").replacingOccurrences(of: "%@", with: fmtL(rb, l))).font(.manr(15)).foregroundColor(.white.opacity(0.82)).lineSpacing(5)
                    .padding(.bottom, 10).fixedSize(horizontal: false, vertical: true)
                HStack {
                    Text(t("rf.code")).font(.manr(13)).foregroundColor(.white.opacity(0.65))
                    Spacer()
                    Text(ph9(Prefs.phone)).font(.mono(20, .heavy)).tracking(1.5).foregroundColor(C.miles)
                }
                .padding(.horizontal, 14).padding(.vertical, 12)
                .background(RoundedRectangle(cornerRadius: 12).fill(Color(argb: 0x12FFFFFF)))
                .overlay(RoundedRectangle(cornerRadius: 12).strokeBorder(Color(argb: 0x80FFC94D), style: StrokeStyle(lineWidth: 1, dash: [8, 6])))
                WBtn(text: t("rf.share"), small: true, icon: "square.and.arrow.up") {
                    Ext.share(t("rf.text").replacingOccurrences(of: "%@", with: ph9(Prefs.phone)) + " " + Config.siteURL.absoluteString)
                }.padding(.top, 12)
                if !refSet {
                    VStack(alignment: .leading, spacing: 0) {
                        Rectangle().fill(Color(argb: 0x14FFFFFF)).frame(height: 1)
                        Text(t("rf.enter")).font(.manr(13)).foregroundColor(.white.opacity(0.65)).padding(.top, 12).padding(.bottom, 6)
                        HStack(spacing: 8) {
                            WInput(text: $ref, ph: t("rf.ph"), kb: .numberPad)
                            WBtn(text: t("rf.apply"), small: true) { applyRef() }.fixedSize().frame(minWidth: 90)
                        }
                    }.padding(.top, 14)
                }
                if let m = refMsg { WMsg(ok: m.0, text: m.1).padding(.top, 10) }
            }
        }
    }

    private func applyRef() {
        if ph9(ref).count < 9 { refMsg = (false, t("rf.bad")); return }
        let code = ref, lang0 = l
        Task { @MainActor in
            let r = await Net.rpc("uno_customer_extra", ["p_device": Prefs.device, "p_ref": code])
            if r.ok { Prefs.refSet = true; refSet = true; refMsg = (true, L.tr(lang0, "rf.ok")) }
            else { refMsg = (false, L.tr(lang0, r.message.contains("self_ref") ? "rf.self" : "rf.bad")) }
        }
    }

    /* ---- gift certificate ---- */
    @ViewBuilder private var giftSection: some View {
        WH2(text: "🎁 " + t("gf.title"))
        WCard {
            HStack(spacing: 8) {
                WInput(text: Binding(get: { giftCode }, set: { giftCode = $0.uppercased() }), ph: t("gf.ph"))
                WBtn(text: t("gf.check"), small: true) { checkGift() }.fixedSize().frame(minWidth: 100)
            }
            if let r = giftRes {
                Group {
                    if !r.b("ok") { WMsg(ok: false, text: t("gf.bad")) }
                    else {
                        let c = r.s("code")
                        let code = c.count == 11 ? String(c.prefix(3)) + "-" + String(c.dropFirst(3).prefix(4)) + "-" + String(c.suffix(4)) : c
                        let exp = r.b("expired")
                        let nm = r.s("name").blank ? "" : " · " + r.s("name")
                        let until = r.s("expires").split(separator: "-").reversed().joined(separator: ".")
                        WMsg(ok: !exp, text: code + nm + "\n" + t("gf.left").replacingOccurrences(of: "%@", with: fmtL(Int64(r.d("balance")), l)) + " · " +
                             (exp ? t("gf.exp") : t("gf.until").replacingOccurrences(of: "%@", with: until)))
                    }
                }.padding(.top, 10)
            }
            WHint(text: t("gf.how")).padding(.top, 8).offset(x: -6)
        }
    }

    private func checkGift() {
        if giftCode.filter({ $0.isLetter || $0.isNumber }).count < 6 { giftRes = ["ok": false]; return }
        let code = giftCode.trimmed
        Task { @MainActor in
            let r = await Net.rpc("uno_gift_check", ["p_code": code])
            giftRes = r.ok ? (r.obj ?? ["ok": false]) : ["ok": false]
        }
    }
}

/* ---- UNO Miles boarding pass (milesHTML) ---- */
private struct MilesPass: View {
    let d: JSON, g: JSON, name: String, phone: String, l: String
    private func t(_ k: String) -> String { L.tr(l, k) }
    private func pick(_ a: String, _ b: String, _ def: Int) -> Int { d.i(a) > 0 ? d.i(a) : g.i(b, def) }

    var body: some View {
        let tier = d.s("tier", "economy").or("economy")
        let v = d.i("visits")
        let tB = pick("tierB", "tierB", 5), tF = pick("tierF", "tierF", 15)
        let pE = pick("pctE", "bonusPct", 5), pB = pick("pctB", "pctB", 7), pF = pick("pctF", "pctF", 10)
        let pct = tier == "first" ? pF : tier == "business" ? pB : pE
        let next: (String, Int)? = tier == "economy" ? ("business", tB) : tier == "business" ? ("first", tF) : nil
        let prev = tier == "first" ? tF : tier == "business" ? tB : 0
        let prog: CGFloat = next.map { min(100, max(4, 100 * CGFloat(v - prev) / CGFloat(max(1, $0.1 - prev)))) } ?? 100
        let cols: (Color, Color, Color) = tier == "business" ? (Color(argb: 0xFF3A2A12), Color(argb: 0xFF16120A), Color(argb: 0x73FFC94D))
            : tier == "first" ? (Color(argb: 0xFF2B1640), Color(argb: 0xFF0E0718), Color(argb: 0x73DCB4FF))
            : (Color(argb: 0xFF1B2A5A), Color(argb: 0xFF0D1430), Color(argb: 0x24FFFFFF))
        return VStack(alignment: .leading, spacing: 0) {
            VStack(alignment: .leading, spacing: 0) {
                HStack {
                    Text("✈ " + t("ms.title")).font(.mono(12, .bold)).tracking(2).foregroundColor(.white.opacity(0.7))
                    Spacer()
                    Text(t("ms." + tier).uppercased()).font(.manr(14, .extrabold)).tracking(2).foregroundColor(tier == "first" ? Color(argb: 0xFFE2C7FF) : C.miles)
                }
                HStack(alignment: .top) {
                    VStack(alignment: .leading, spacing: 2) { sm(t("ms.pass")); Text(name.or("—").uppercased()).font(.manr(17, .extrabold)).foregroundColor(.white) }
                    Spacer()
                    VStack(alignment: .trailing, spacing: 2) { sm(t("ms.bonus")); Text(fmtL(Int64(d.d("balance")), l)).font(.manr(22, .extrabold)).foregroundColor(C.miles) }
                }
                .padding(.top, 14).padding(.bottom, 10)
                DashLine().stroke(Color(argb: 0x38FFFFFF), style: StrokeStyle(lineWidth: 1, dash: [6, 5])).frame(height: 1)
                HStack(alignment: .top) {
                    VStack(alignment: .leading, spacing: 2) { sm(t("ms.visits")); big("\(v)") }
                    Spacer()
                    VStack(spacing: 2) { sm(t("ms.cash")); big("\(pct)%") }
                    Spacer()
                    VStack(alignment: .trailing, spacing: 2) { sm(t("ms.class")); big(tier == "first" ? "F" : tier == "business" ? "J" : "Y") }
                }
                .padding(.top, 10)
                GeometryReader { gp in
                    ZStack(alignment: .leading) {
                        Capsule().fill(Color(argb: 0x1FFFFFFF))
                        Capsule().fill(LinearGradient(colors: [C.pGold, C.miles], startPoint: .leading, endPoint: .trailing)).frame(width: gp.size.width * prog / 100)
                    }
                }
                .frame(height: 6).padding(.top, 12)
                Text(next.map { t("ms.next").replacingOccurrences(of: "%1", with: t("ms." + $0.0)).replacingOccurrences(of: "%2", with: String(max(0, $0.1 - v))) } ?? t("ms.top"))
                    .font(.manr(12)).foregroundColor(.white.opacity(0.7)).padding(.top, 6)
                HStack(spacing: 10) {
                    Barcode().frame(height: 26).opacity(0.75)
                    Text(ph9(phone)).font(.mono(12, .bold)).tracking(1.5).foregroundColor(.white.opacity(0.75))
                }
                .padding(.top, 10)
            }
            .padding(.horizontal, 16).padding(.top, 16).padding(.bottom, 12)
            .background(LinearGradient(colors: [cols.0, cols.1], startPoint: .topLeading, endPoint: .bottomTrailing))
            .overlay(GeometryReader { gp in   // the boarding-pass notches
                ZStack {
                    Circle().fill(Color(argb: 0xFF070B18)).frame(width: 22, height: 22).position(x: 0, y: gp.size.height * 0.58 + 11)
                    Circle().fill(Color(argb: 0xFF070B18)).frame(width: 22, height: 22).position(x: gp.size.width, y: gp.size.height * 0.58 + 11)
                }
            })
            .clipShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 20, style: .continuous).strokeBorder(cols.2, lineWidth: 1))
            .shadow(color: .black.opacity(0.35), radius: 12, y: 6)
            WHint(text: t("ms.rules").replacingOccurrences(of: "%1", with: "\(pE)").replacingOccurrences(of: "%2", with: "\(pB)").replacingOccurrences(of: "%3", with: "\(tB)")
                .replacingOccurrences(of: "%4", with: "\(pF)").replacingOccurrences(of: "%5", with: "\(tF)")).padding(.top, 8)
        }
    }
    private func sm(_ s: String) -> some View { Text(s).font(.manr(11, .bold)).tracking(1).foregroundColor(.white.opacity(0.6)) }
    private func big(_ s: String) -> some View { Text(s).font(.manr(18, .extrabold)).foregroundColor(.white) }
}

private struct DashLine: Shape {
    func path(in r: CGRect) -> Path { var p = Path(); p.move(to: CGPoint(x: 0, y: r.midY)); p.addLine(to: CGPoint(x: r.maxX, y: r.midY)); return p }
}

private struct Barcode: View {
    var body: some View {
        Canvas { ctx, size in
            var x: CGFloat = 0; var k = 0
            while x < size.width {
                let w: CGFloat = k % 3 == 0 ? 2 : 1
                ctx.fill(Path(CGRect(x: x, y: 0, width: w, height: size.height)), with: .color(.white.opacity(0.85)))
                x += w + (k % 2 == 0 ? 2 : 3); k += 1
            }
        }
    }
}

/* ---- birthday gift (bgiftInner): shiny box, opens with fireworks only on the birthday ---- */
private struct ShakeFX: GeometryEffect {
    var t: CGFloat
    var animatableData: CGFloat { get { t } set { t = newValue } }
    func effectValue(size: CGSize) -> ProjectionTransform {
        let f = t - floor(t)
        return ProjectionTransform(CGAffineTransform(translationX: sin(f * .pi * 4) * 8 * (1 - f), y: 0))
    }
}

private struct GiftCard: View {
    let d: JSON?, bday: String, opened: String, guest: String, g: JSON, l: String
    let onBook: () -> Void
    let onOpen: () -> Void
    @State private var shake: CGFloat = 0
    @State private var lidAt: Date? = nil
    private func t(_ k: String) -> String { L.tr(l, k) }

    var body: some View {
        let today = d?.s("today") ?? ""
        let isOpen = d?.b("open") ?? false
        let revealed = isOpen && opened == today && !today.isEmpty
        VStack(spacing: 0) {
            if revealed {
                Text("🎉").font(.system(size: 46))
                let first = guest.trimmed.split(separator: " ").first.map(String.init) ?? ""
                Text(t("bg.happy") + (first.isEmpty ? "" : ", " + first) + "!").font(.manr(21, .extrabold)).foregroundColor(.white).multilineTextAlignment(.center).padding(.top, 6)
                Text((d?.s("text") ?? "").or(g.loc("bdayText", l).or(t("bd.def")))).font(.manr(18, .extrabold)).foregroundColor(Color(argb: 0xFFB5124F))
                    .multilineTextAlignment(.center).lineSpacing(4).padding(12).frame(maxWidth: .infinity)
                    .background(RoundedRectangle(cornerRadius: 16).fill(Color(argb: 0xF2FFFFFF))).padding(.top, 10)
                    .fixedSize(horizontal: false, vertical: true)
                chip(t("bg.today") + ": " + dmy(today) + " · 🎂 " + dmy(d?.s("birthday") ?? ""))
                Text(t("bg.show")).font(.manr(14)).foregroundColor(.white.opacity(0.95)).multilineTextAlignment(.center).padding(.top, 4)
                Button(action: onBook) {
                    Text("🥂 " + t("bd.book")).font(.manr(15, .extrabold)).foregroundColor(Color(argb: 0xFFC2185B))
                        .frame(maxWidth: .infinity).frame(height: 44).background(RoundedRectangle(cornerRadius: 15).fill(Color.white))
                }.buttonStyle(PressDim()).padding(.top, 12)
            } else {
                Text(t("bg.title")).font(.manr(21, .extrabold)).foregroundColor(.white).multilineTextAlignment(.center)
                GiftBox(ready: isOpen, lidAt: lidAt)
                    .frame(width: 156, height: 150)
                    .modifier(ShakeFX(t: shake))
                    .contentShape(Rectangle())
                    .onTapGesture {
                        if isOpen { if lidAt == nil { lidAt = Date(); onOpen() } }
                        else { withAnimation(.linear(duration: 0.55)) { shake += 1 } }
                    }
                    .padding(.top, 4).padding(.bottom, 6)
                let has = d.map { $0.b("has") } ?? !bday.blank
                if !has {
                    Text(t("bg.need")).font(.manr(14)).foregroundColor(.white.opacity(0.95)).multilineTextAlignment(.center).lineSpacing(4).fixedSize(horizontal: false, vertical: true)
                } else if isOpen {
                    Text(t("bg.tap")).font(.manr(14, .bold)).foregroundColor(.white).multilineTextAlignment(.center)
                } else {
                    Text(t("bg.lock")).font(.manr(14)).foregroundColor(.white.opacity(0.95)).multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true)
                    let days = d?.i("days") ?? 0
                    if days > 0 { chip("⏳ " + t("bg.days").replacingOccurrences(of: "%@", with: String(days))) }
                }
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity)
        .background(GiftBg())
        .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 22, style: .continuous).strokeBorder(Color(argb: 0x66FFFFFF), lineWidth: 1))
        .shadow(color: Color(argb: 0x59FF466E), radius: 14, y: 6)
    }

    private func chip(_ s: String) -> some View {
        Text(s).font(.manr(14, .extrabold)).foregroundColor(C.wGold1).padding(.horizontal, 14).padding(.vertical, 6)
            .background(Capsule().fill(Color(argb: 0x40000000))).padding(.top, 8)
    }
}

private struct GiftBg: View {
    var body: some View {
        Canvas { ctx, size in
            let r = CGRect(origin: .zero, size: size)
            ctx.fill(Path(r), with: .radialGradient(Gradient(stops: [.init(color: Color(argb: 0xFFFFB03A), location: 0), .init(color: Color(argb: 0xFFFF4F6D), location: 0.48), .init(color: Color(argb: 0xFF7B2FF7), location: 1)]),
                                                    center: CGPoint(x: size.width / 2, y: 0), startRadius: 0, endRadius: max(size.width, size.height) * 1.1))
            let step: CGFloat = 46
            var y: CGFloat = 0
            while y < size.height {
                var x: CGFloat = 0
                while x < size.width {
                    ctx.fill(Path(ellipseIn: CGRect(x: x - 2, y: y - 2, width: 4, height: 4)), with: .color(Color(argb: 0x66FFFFFF)))
                    ctx.fill(Path(ellipseIn: CGRect(x: x + 18, y: y + 28, width: 4, height: 4)), with: .color(Color(argb: 0x8CFFE08A)))
                    x += step
                }
                y += step
            }
        }
    }
}

private struct GiftBox: View {
    let ready: Bool
    let lidAt: Date?
    @State private var start = Date()

    private static func ease(_ x: Double) -> Double { let c = min(1, max(0, x)); return c < 0.5 ? 2 * c * c : 1 - pow(-2 * c + 2, 2) / 2 }
    private static func pingPong(_ t: Double, _ period: Double) -> Double { let p = (t / period).truncatingRemainder(dividingBy: 2); return ease(p < 1 ? p : 2 - p) }

    var body: some View {
        TimelineView(.animation) { tl in
            let tm = tl.date.timeIntervalSince(start)
            let lid = lidAt.map { GiftBox.ease(tl.date.timeIntervalSince($0) / 0.7) } ?? 0
            Canvas { ctx, size in
                draw(&ctx, size, tm, lid)
            }
        }
    }

    private func rotated(_ ctx: GraphicsContext, _ deg: Double, _ p: CGPoint) -> GraphicsContext {
        var c = ctx; c.translateBy(x: p.x, y: p.y); c.rotate(by: .degrees(deg)); c.translateBy(x: -p.x, y: -p.y); return c
    }

    private func draw(_ ctx: inout GraphicsContext, _ size: CGSize, _ tm: Double, _ lid: Double) {
        let u = size.width / 156
        let glow = GiftBox.pingPong(tm, 1.2), bob = GiftBox.pingPong(tm, 1.2)
        let shine = (tm / 3.2).truncatingRemainder(dividingBy: 1), wig = (tm / 1.8).truncatingRemainder(dividingBy: 1)
        let tw = GiftBox.pingPong(tm, 0.9)
        let lidOff = lidAt != nil
        var rot: Double = 0
        if ready {
            if wig < 0.6 { rot = 0 } else if wig < 0.66 { rot = -7 * (wig - 0.6) / 0.06 } else if wig < 0.74 { rot = -7 + 14 * (wig - 0.66) / 0.08 }
            else if wig < 0.82 { rot = 7 - 12 * (wig - 0.74) / 0.08 } else if wig < 0.9 { rot = -5 + 9 * (wig - 0.82) / 0.08 } else { rot = 4 * (1 - (wig - 0.9) / 0.1) }
        }
        let center = CGPoint(x: size.width / 2, y: size.height / 2)
        // glow
        let gs = lidOff ? 1.7 : 0.92 + 0.13 * glow
        let gr = 84 * u * CGFloat(gs)
        var gc = ctx; gc.opacity = lidOff ? 1 : 0.6 + 0.4 * glow
        gc.fill(Path(ellipseIn: CGRect(x: center.x - gr, y: center.y - gr, width: gr * 2, height: gr * 2)),
                with: .radialGradient(Gradient(stops: [.init(color: Color(argb: 0xF2FFF0AA), location: 0), .init(color: Color(argb: 0x59FFD25A), location: 0.42), .init(color: .clear, location: 0.68)]),
                                      center: center, startRadius: 0, endRadius: gr))
        // sparkles
        let sp: [(CGPoint, CGFloat)] = [(CGPoint(x: 14, y: 38), 16), (CGPoint(x: 144, y: 26), 12), (CGPoint(x: 138, y: 112), 16), (CGPoint(x: 24, y: 128), 11)]
        for (i, s) in sp.enumerated() {
            let a = (tw + Double(i) * 0.27).truncatingRemainder(dividingBy: 1)
            let r = s.1 * u * 0.22 * CGFloat(0.6 + 0.55 * a)
            var c = ctx; c.opacity = 0.2 + 0.8 * a
            c.fill(Path(ellipseIn: CGRect(x: s.0.x * u - r, y: s.0.y * u - r, width: r * 2, height: r * 2)), with: .color(Color(argb: 0xFFFFF7C2)))
        }
        let by = -6 * u * CGFloat(bob)
        let rc = rotated(ctx, rot, CGPoint(x: 78 * u, y: 136 * u))
        // base
        let bx = 33 * u, bt = 68 * u + by, bw = 90 * u, bh = 68 * u
        let baseR = CGRect(x: bx, y: bt, width: bw, height: bh)
        rc.fill(Path(roundedRect: baseR, cornerRadius: 10 * u), with: .linearGradient(Gradient(colors: [Color(argb: 0xFFFF3B6B), Color(argb: 0xFFB5124F)]), startPoint: baseR.origin, endPoint: CGPoint(x: baseR.maxX, y: baseR.maxY)))
        // shine
        let sx = bx + CGFloat(-0.7 + 2 * min(1, max(0, shine - 0.55) / 0.3)) * bw
        var shc = rc; shc.clip(to: Path(roundedRect: baseR, cornerRadius: 10 * u))
        shc.fill(Path(CGRect(x: sx, y: bt, width: bw * 0.34, height: bh)), with: .linearGradient(Gradient(colors: [.clear, Color(argb: 0xA6FFFFFF), .clear]), startPoint: CGPoint(x: sx, y: bt), endPoint: CGPoint(x: sx + bw * 0.34, y: bt)))
        let ribbon = Gradient(colors: [Color(argb: 0xFFFFF3B0), Color(argb: 0xFFF5B400)])
        rc.fill(Path(CGRect(x: 78 * u - 9 * u, y: bt, width: 18 * u, height: bh)), with: .linearGradient(ribbon, startPoint: CGPoint(x: 0, y: bt), endPoint: CGPoint(x: 0, y: bt + bh)))
        // lid
        let lx = 28 * u + 34 * u * CGFloat(lid), ly = 52 * u + by - 78 * u * CGFloat(lid)
        var lc = rotated(rc, 38 * lid, CGPoint(x: lx + 15 * u, y: ly + 24 * u))
        lc.opacity = 1 - lid
        let lidR = CGRect(x: lx, y: ly, width: 100 * u, height: 24 * u)
        lc.fill(Path(roundedRect: lidR, cornerRadius: 7 * u), with: .linearGradient(Gradient(colors: [Color(argb: 0xFFFF6A92), Color(argb: 0xFFD81B60)]), startPoint: lidR.origin, endPoint: CGPoint(x: lidR.maxX, y: lidR.maxY)))
        lc.fill(Path(CGRect(x: lx + 50 * u - 9 * u, y: ly, width: 18 * u, height: 24 * u)), with: .linearGradient(ribbon, startPoint: CGPoint(x: 0, y: ly), endPoint: CGPoint(x: 0, y: ly + 24 * u)))
        // bow
        let bowC = Color(argb: 0xFFFFD54A)
        rotated(lc, -24, CGPoint(x: lx + 37 * u, y: ly - 8 * u)).stroke(Path(ellipseIn: CGRect(x: lx + 24 * u, y: ly - 17 * u, width: 26 * u, height: 18 * u)), with: .color(bowC), lineWidth: 6 * u)
        rotated(lc, 24, CGPoint(x: lx + 63 * u, y: ly - 8 * u)).stroke(Path(ellipseIn: CGRect(x: lx + 50 * u, y: ly - 17 * u, width: 26 * u, height: 18 * u)), with: .color(bowC), lineWidth: 6 * u)
    }
}

/* fireworks over the screen (the web's canvas: 9 bursts of 54 sparks) */
struct Fireworks: View {
    @State private var start = Date()
    private let bursts: [(CGFloat, CGFloat, Color)] = {
        let cols = [Color(argb: 0xFFFFD54A), Color(argb: 0xFFFF4F6D), Color(argb: 0xFF7CF5FF), Color(argb: 0xFFB388FF), Color(argb: 0xFF69F0AE), Color(argb: 0xFFFF9A3C)]
        return (0..<9).map { _ in (CGFloat.random(in: 0.15...0.85), CGFloat.random(in: 0.12...0.5), cols.randomElement()!) }
    }()
    var body: some View {
        TimelineView(.animation) { tl in
            let ms = tl.date.timeIntervalSince(start) * 1000
            Canvas { ctx, size in
                for (bi, b) in bursts.enumerated() {
                    let t = (ms - Double(bi) * 320) / 1300
                    if t <= 0 || t >= 1.4 { continue }
                    let life = min(1, max(0, 1 - t / 1.4))
                    var c = ctx; c.opacity = life
                    let ease = 1 - pow(0.982, t * 80)
                    for i in 0..<54 {
                        let a = Double(i) / 54 * 6.2832
                        let sp = (2.2 + Double((i * 37 + bi * 11) % 34) / 10) * 18
                        let px = Double(b.0 * size.width) + cos(a) * sp * ease
                        let py = Double(b.1 * size.height) + sin(a) * sp * ease + t * t * 120
                        c.fill(Path(ellipseIn: CGRect(x: px - 2.3, y: py - 2.3, width: 4.6, height: 4.6)), with: .color(i % 4 == 0 ? .white : b.2))
                    }
                }
            }
        }
    }
}
