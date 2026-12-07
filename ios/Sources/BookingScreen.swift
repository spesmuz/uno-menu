import SwiftUI
import UserNotifications

/* ======= Bron tab: table booking or a wedding / banquet request (ui/BookingScreen.kt) ======= */

let ZONES = ["z.any", "z.family", "z.comfort", "z.business", "z.terrace", "z.vip", "z.conf"]
let OCCASIONS = ["o.visit", "o.bday", "o.wedding", "o.conf", "o.meeting"]
private let BQ_T = ["bq.t.wed", "bq.t.bday", "bq.t.corp", "bq.t.conf", "bq.t.other"]
let SOURCE = "iOS ilovasi"

/* local reminders (Android: RemindReceiver) */
enum Remind {
    static func ask(_ done: @escaping (Bool) -> Void = { _ in }) {
        UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound, .badge]) { ok, _ in done(ok) }
    }
    static func schedule(_ id: String, _ at: Date, _ title: String, _ body: String, kind: String = "remind") {
        ask { ok in
            guard ok else { return }
            let n = UNMutableNotificationContent()
            n.title = title; n.body = body; n.sound = .default
            n.userInfo = ["kind": kind]
            let comps = Calendar.current.dateComponents([.year, .month, .day, .hour, .minute, .second], from: at)
            let trig = UNCalendarNotificationTrigger(dateMatching: comps, repeats: false)
            UNUserNotificationCenter.current().add(UNNotificationRequest(identifier: "uno." + id, content: n, trigger: trig))
        }
    }
    static func cancel(_ id: String) { UNUserNotificationCenter.current().removePendingNotificationRequests(withIdentifiers: ["uno." + id]) }
}

func isoUTC(_ d: Date) -> String {
    let f = ISO8601DateFormatter(); f.formatOptions = [.withInternetDateTime, .withFractionalSeconds]; f.timeZone = TimeZone(identifier: "UTC")
    return f.string(from: d)
}

/* next round half hour, at least an hour from now */
private func defDate() -> Date {
    let cal = Calendar.current
    var d = Date().addingTimeInterval(3600)
    let m = cal.component(.minute, from: d)
    if m >= 1 && m <= 30 { d = cal.date(bySetting: .minute, value: 30, of: d) ?? d }
    else if m > 30 { d = d.addingTimeInterval(3600); d = cal.date(bySetting: .minute, value: 0, of: d) ?? d }
    var c = cal.dateComponents([.year, .month, .day, .hour, .minute], from: d); c.second = 0
    return cal.date(from: c) ?? d
}

struct BookingScreen: View {
    @ObservedObject private var lang = LangStore.shared
    @ObservedObject private var nav = AppNav.shared
    @ObservedObject private var cart = Cart.shared
    @ObservedObject private var repo = Repo.shared
    @ObservedObject private var extra = Extra.shared

    @State private var name = Prefs.name
    @State private var phone = Prefs.phone.or("+998 ")
    @State private var at = defDate()
    @State private var guests = 2
    @State private var zone = 0
    @State private var occ = 0
    @State private var note = ""
    @State private var rem = Prefs.remind
    @State private var pre = true
    @State private var busy = false
    @State private var msg: (Bool, String)? = nil
    @State private var mine = Prefs.bookings
    @State private var bqDate = Calendar.current.date(byAdding: .day, value: 1, to: Date()) ?? Date()
    @State private var bqGuests = "50"
    @State private var bqType = 0
    @State private var bqHall = 0
    @State private var bqNote = ""

    private var l: String { lang.lang }
    private func t(_ k: String) -> String { L.tr(l, k) }
    private var lines: [CartLine] { cart.lines(repo.dishes) }

    private func errKey(_ m: String) -> String {
        if m.contains("bad_phone") { return "book.err.phone" }
        if m.contains("bad_name") { return "book.err.name" }
        if m.contains("bad_time") { return "book.err.time" }
        if m.contains("too_many") { return "book.err.many" }
        return "book.err"
    }

    private func applyPre() {
        if let a = nav.bookPreAt { at = a; nav.bookPreAt = nil }
        if let o = nav.bookPreOcc { occ = o; nav.bookPreOcc = nil }
    }

    private func sendTable() {
        let nm = name.trimmed, ph = phone.trimmed
        var err: String? = nil
        if nm.count < 2 { err = "book.err.name" } else if ph.digits.count < 9 { err = "book.err.phone" } else if at <= Date() { err = "book.err.time" }
        if let e = err { msg = (false, t(e)); return }
        busy = true; msg = nil
        Prefs.name = nm; Prefs.phone = ph; Prefs.remind = rem
        var n2 = note.trimmed
        let ls = lines
        let usePre = pre && !ls.isEmpty
        if usePre {
            let total = ls.reduce(Int64(0)) { $0 + $1.dish.price * Int64($1.qty) }
            n2 = (n2 + "\n🍽 Oldindan buyurtma: " + ls.map { $0.dish.name("uz") + " ×" + String($0.qty) }.joined(separator: ", ") + " — jami " + num(total) + " so'm").trimmed
        }
        let body: JSON = ["p_name": nm, "p_phone": ph, "p_at": isoUTC(at), "p_guests": guests,
                          "p_zone": zone == 0 ? (NSNull() as Any) : (L.tr("uz", ZONES[zone]) as Any), "p_occasion": L.tr("uz", OCCASIONS[occ]),
                          "p_note": String(n2.prefix(1400)), "p_source": SOURCE]
        let when0 = at, g0 = guests, z0 = ZONES[zone], o0 = OCCASIONS[occ], lang0 = l
        Task { @MainActor in
            let r = await Net.rpc("uno_booking_create", body)
            busy = false
            guard r.ok else { msg = (false, L.tr(lang0, errKey(r.message))); return }
            var id = r.obj?.l("id") ?? 0
            if id <= 0, let a = r.json as? NSNumber { id = a.int64Value }
            if id <= 0 { id = Int64(Date().timeIntervalSince1970 * 1000) }
            if rem {
                let fire = when0.addingTimeInterval(-2 * 3600)
                if fire > Date().addingTimeInterval(60) {
                    Remind.schedule("b\(id)", fire, L.tr(lang0, "remind.title"), L.tr(lang0, "remind.body").replacingOccurrences(of: "%@", with: fmtDate(when0, "HH:mm", "en")))
                }
            }
            // ask how the visit went: the next day at 12:00 (at least 3 h after the booking)
            if repo.settings.grow.b("rateOn", true) {
                let cal = Calendar.current
                var c = cal.dateComponents([.year, .month, .day], from: cal.date(byAdding: .day, value: 1, to: when0) ?? when0)
                c.hour = 12; c.minute = 0
                let rd = cal.date(from: c) ?? when0
                let at2 = max(rd, when0.addingTimeInterval(3 * 3600))
                if at2 > Date().addingTimeInterval(60) { Remind.schedule("r\(id)", at2, L.tr(lang0, "rt.push.t"), L.tr(lang0, "rt.push.b"), kind: "rate") }
            }
            if usePre { cart.clear() }
            var list = Prefs.bookings
            list.append(["id": id, "at": Int64(when0.timeIntervalSince1970 * 1000), "guests": g0, "zone": z0, "occasion": o0])
            if list.count > 30 { list = Array(list.suffix(30)) }
            Prefs.bookings = list; mine = list
            note = ""
            msg = (true, L.tr(lang0, "book.ok.t") + " " + L.tr(lang0, "book.ok"))
        }
    }

    private func sendBanq() {
        let nm = name.trimmed, ph = phone.trimmed, gN = Int(bqGuests) ?? 0
        let cal = Calendar.current
        var c = cal.dateComponents([.year, .month, .day], from: bqDate); c.hour = 18; c.minute = 0; c.second = 0
        let atB = cal.date(from: c) ?? bqDate
        var err: String? = nil
        if nm.count < 2 { err = "book.err.name" } else if ph.digits.count < 9 { err = "book.err.phone" } else if atB <= Date() { err = "book.err.time" }
        if err == nil && (gN < 1 || gN > 350) { err = "book.err" }
        if let e = err { msg = (false, t(e)); return }
        busy = true; msg = nil; Prefs.name = nm; Prefs.phone = ph
        let hall: Extra.Hall? = bqHall >= 1 && bqHall - 1 < extra.halls.count ? extra.halls[bqHall - 1] : nil
        let ds = fmtDate(bqDate, "yyyy-MM-dd", "en")
        let extraNote = bqNote.blank ? "" : ". " + bqNote.trimmed
        let body: JSON = ["p_name": nm, "p_phone": ph, "p_at": isoUTC(atB), "p_guests": gN,
                          "p_zone": hall.map { String($0.name("uz").prefix(40)) } ?? "Banket",
                          "p_occasion": L.tr("uz", BQ_T[bqType]),
                          "p_note": String(("💍 BANKET ARIZASI (sana: \(ds))" + extraNote).prefix(500)), "p_source": SOURCE]
        let lang0 = l
        Task { @MainActor in
            let r = await Net.rpc("uno_booking_create", body)
            busy = false
            msg = r.ok ? (true, L.tr(lang0, "bq.ok")) : (false, L.tr(lang0, errKey(r.message)))
        }
    }

    private func removeBooking(_ id: Int64) {
        Remind.cancel("b\(id)"); Remind.cancel("r\(id)")
        let keep = mine.filter { $0.l("id") != id }
        Prefs.bookings = keep; mine = keep
    }

    var body: some View {
        WPage {
            WH1(text: t("book.title"))
            WSeg(items: [t("seg.table"), "💍 " + t("seg.banq")], sel: Binding(get: { nav.bookMode }, set: { nav.bookMode = $0; msg = nil }))
            WH2(text: t("book.guest"))
            WCard {
                VStack(alignment: .leading, spacing: 12) {
                    WField(label: t("book.name"), text: $name)
                    WField(label: t("book.phone"), text: $phone, kb: .phonePad)
                }
            }
            if nav.bookMode == 0 { tableForm } else { banqForm }
        }
        .onAppear {
            applyPre()
            mine = Prefs.bookings
            if nav.bookMode == 1 && !extra.loaded { Task { await extra.load() } }
        }
        .onChange(of: nav.bookPreAt) { _ in applyPre() }
        .onChange(of: nav.bookPreOcc) { _ in applyPre() }
        .onChange(of: nav.bookMode) { m in if m == 1 && !extra.loaded { Task { await extra.load() } } }
    }

    @ViewBuilder private var tableForm: some View {
        WH2(text: t("book.when"))
        WCard {
            VStack(alignment: .leading, spacing: 12) {
                VStack(alignment: .leading, spacing: 6) {
                    WLabel(text: t("book.date"))
                    WDatePick(text: fmtDate(at, "dd.MM.yyyy, HH:mm", l), date: $at, range: Date()...Date().addingTimeInterval(400 * 86400), time: true)
                }
                VStack(alignment: .leading, spacing: 6) {
                    WLabel(text: t("book.guests"))
                    HStack(spacing: 8) {
                        StepBtn(s: "−") { guests = max(1, guests - 1) }
                        Text("\(guests)").font(.manr(20, .extrabold)).foregroundColor(C.pGold)
                            .frame(maxWidth: .infinity).frame(height: 46)
                            .background(RoundedRectangle(cornerRadius: 13).fill(C.wField))
                            .overlay(RoundedRectangle(cornerRadius: 13).strokeBorder(C.wLine, lineWidth: 1))
                        StepBtn(s: "+") { guests = min(350, guests + 1) }
                    }
                }
                HStack(alignment: .top, spacing: 10) {
                    WSelect(label: t("book.zone"), options: ZONES.map { t($0) }, sel: $zone)
                    WSelect(label: t("book.occasion"), options: OCCASIONS.map { t($0) }, sel: $occ)
                }
                WField(label: t("book.note"), text: $note, lines: 2)
                let ls = lines
                if ls.isEmpty {
                    WBtn(text: t("pre.pick"), ghost: true, small: true) { nav.tab = 0 }.padding(.top, 4)
                    WHint(text: t("pre.hint"))
                } else {
                    VStack(alignment: .leading, spacing: 0) {
                        HStack(alignment: .bottom) {
                            Text("🍽 " + t("pre.title")).font(.manr(15, .bold)).foregroundColor(.white)
                            Spacer(minLength: 6)
                            Text(t("pre.n").replacingOccurrences(of: "%@", with: String(ls.reduce(0) { $0 + $1.qty })) + " · " + fmtL(ls.reduce(Int64(0)) { $0 + $1.dish.price * Int64($1.qty) }, l))
                                .font(.manr(13)).foregroundColor(.white.opacity(0.7))
                        }
                        Text(ls.map { $0.dish.name(l) + " × " + String($0.qty) }.joined(separator: ", "))
                            .font(.manr(14)).foregroundColor(.white.opacity(0.88)).lineSpacing(5).padding(.top, 6)
                            .fixedSize(horizontal: false, vertical: true)
                        WToggle(label: t("pre.add"), on: $pre)
                    }
                    .padding(12)
                    .background(RoundedRectangle(cornerRadius: 14).fill(Color(argb: 0x14FFC94D)))
                    .overlay(RoundedRectangle(cornerRadius: 14).strokeBorder(Color(argb: 0x47FFC94D), lineWidth: 1))
                    .padding(.top, 4)
                }
                WToggle(label: "🔔 " + t("book.remind"), on: Binding(get: { rem }, set: { rem = $0; Prefs.remind = $0 }))
            }
        }
        if let m = msg { WMsg(ok: m.0, text: m.1) }
        WBtn(text: busy ? "…" : "✓ " + t("book.send"), enabled: !busy) { sendTable() }
        WH2(text: t("book.call"))
        WBtn(text: Config.phonePretty, ghost: true, icon: "phone.fill") { Ext.call() }
        WHint(text: t("book.call24"))
        let nowMs = Int64(Date().timeIntervalSince1970 * 1000)
        let up = mine.filter { $0.l("at") > nowMs - 3 * 3600_000 }.sorted { $0.l("at") < $1.l("at") }
        if !up.isEmpty {
            WH2(text: t("book.mine"))
            WCard(pad: 0) {
                ForEach(Array(up.enumerated()), id: \.offset) { item in
                    let b = item.element
                    let d = Date(timeIntervalSince1970: TimeInterval(b.l("at")) / 1000)
                    WRow(icon: nil, title: fmtDate(d, "d MMM, HH:mm", l),
                         sub: "\(b.i("guests")) \(t("book.people")) · \(t(b.s("zone"))) · \(t(b.s("occasion")))", first: item.offset == 0) {
                        Button { removeBooking(b.l("id")) } label: {
                            Text("×").font(.system(size: 18)).foregroundColor(.white.opacity(0.7))
                                .frame(width: 34, height: 34).background(Circle().fill(Color(argb: 0x12FFFFFF)))
                        }.buttonStyle(PlainTap())
                    }
                }
            }
        }
    }

    @ViewBuilder private var banqForm: some View {
        let tomorrow = Calendar.current.startOfDay(for: Date().addingTimeInterval(86400))
        WH2(text: t("bq.title"))
        WCard {
            VStack(alignment: .leading, spacing: 12) {
                HStack(alignment: .top, spacing: 10) {
                    VStack(alignment: .leading, spacing: 6) {
                        WLabel(text: t("bq.date"))
                        WDatePick(text: fmtDate(bqDate, "dd.MM.yyyy", l), date: $bqDate, range: tomorrow...tomorrow.addingTimeInterval(800 * 86400))
                    }
                    VStack(alignment: .leading, spacing: 6) {
                        WLabel(text: t("bq.guests"))
                        WInput(text: Binding(get: { bqGuests }, set: { bqGuests = String($0.digits.prefix(3)) }), kb: .numberPad)
                    }
                }
                HStack(alignment: .top, spacing: 10) {
                    WSelect(label: t("bq.type"), options: BQ_T.map { t($0) }, sel: $bqType)
                    WSelect(label: t("bq.hall"), options: [t("bq.any")] + extra.halls.map { $0.name(l) + ($0.cap > 0 ? " · \($0.cap)" : "") }, sel: $bqHall)
                }
                WField(label: t("book.note"), text: $bqNote, lines: 3)
            }
        }
        WHint(text: t("bq.hint")).offset(y: -4)
        if let m = msg { WMsg(ok: m.0, text: m.1) }
        WBtn(text: busy ? "…" : "💍 " + t("bq.send"), enabled: !busy) { sendBanq() }
    }
}

private struct StepBtn: View {
    let s: String
    let action: () -> Void
    var body: some View {
        Button(action: action) {
            Text(s).font(.manr(22, .extrabold)).foregroundColor(C.pGold)
                .frame(width: 46, height: 46)
                .background(RoundedRectangle(cornerRadius: 13).fill(Color(argb: 0x12FFFFFF)))
                .overlay(RoundedRectangle(cornerRadius: 13).strokeBorder(C.wLine, lineWidth: 1))
        }.buttonStyle(PressDim())
    }
}
