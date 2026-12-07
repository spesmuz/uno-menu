import SwiftUI
import CoreLocation

/* ======= the order drawer from the right (renderCart): items, totals, bill / delivery (ui/CartDrawer.kt) ======= */
struct CartDrawer: View {
    let dishes: [Dish]
    let settings: Settings
    @ObservedObject var st: MenuState
    let table: String
    let canCall: Bool
    let bottomInset: CGFloat
    let onClose: () -> Void
    @Environment(\.geo) private var g
    @ObservedObject private var th = Th.shared
    @ObservedObject private var cart = Cart.shared
    @ObservedObject private var lang = LangStore.shared
    @State private var dlvForm = false
    @State private var done: JSON? = nil

    var body: some View {
        let p = th.p, l = lang.lang
        let lines = cart.lines(dishes)
        let sub = lines.reduce(Int64(0)) { $0 + $1.dish.price * Int64($1.qty) }
        let pct = settings.service
        let svc = Int64((Double(sub) * Double(pct) / 100).rounded())
        let dlvAvail = settings.deliveryOn && table.isEmpty
        let w: CGFloat = g.phone ? 400 : (g.portrait ? 460 : 420)
        ZStack(alignment: .trailing) {
            Color(argb: 0x8C000000).ignoresSafeArea().onTapGesture(perform: onClose)
            VStack(alignment: .leading, spacing: g.x(g.phone ? 12 : 18)) {
                if let d = done {
                    DoneView(o: d) { done = nil; onClose() }
                } else if dlvForm && !lines.isEmpty && dlvAvail {
                    DeliveryForm(lines: lines, settings: settings, sub: sub, onBack: { dlvForm = false }, onClose: onClose) { res in cart.clear(); dlvForm = false; done = res }
                } else {
                    HStack {
                        Text(L.tr(l, "order").uppercased()).font(.mont(g.x(22), .extrabold)).foregroundColor(p.text)
                        Spacer()
                        IconBtn(icon: "xmark", size: 44, action: onClose)
                    }
                    if !lines.isEmpty {
                        HStack {
                            Spacer()
                            Button { cart.clear() } label: {
                                HStack(spacing: g.x(7)) {
                                    Image(systemName: "trash").font(.system(size: g.x(13), weight: .semibold))
                                    Text(L.tr(l, "clearAll")).font(.manr(g.x(13), .bold))
                                }
                                .foregroundColor(C.red).padding(.horizontal, g.x(14)).frame(height: g.x(38))
                                .overlay(Capsule().strokeBorder(Color(argb: 0x59FF7878), lineWidth: 1))
                            }.buttonStyle(PressDim())
                        }.offset(y: -g.x(6))
                    }
                    if lines.isEmpty {
                        Text(L.tr(l, "cartEmpty")).font(.manr(g.x(15))).foregroundColor(p.muted).frame(maxWidth: .infinity).padding(.vertical, g.x(40))
                    }
                    ScrollView {
                        VStack(spacing: 0) {
                            ForEach(lines) { ln in
                                HStack(spacing: g.x(12)) {
                                    RemoteImage(url: Repo.shared.media(ln.dish.imgId)).frame(width: g.x(44), height: g.x(44)).background(p.cardTop).clipShape(Circle())
                                    VStack(alignment: .leading, spacing: g.x(2)) {
                                        Text(ln.dish.name(l)).font(.manr(g.x(14), .bold)).foregroundColor(p.text)
                                        Text(fmtL(ln.dish.price * Int64(ln.qty), l) + (ln.dish.kcal > 0 ? " · " + num(Int64(ln.dish.kcal * ln.qty)) + " " + L.tr(l, "kcal") : ""))
                                            .font(.manr(g.x(12))).foregroundColor(p.muted)
                                    }
                                    Spacer(minLength: 0)
                                    StepperView(q: ln.qty, btn: 30, onMinus: { cart.change(ln.dish, -1) }, onPlus: { cart.change(ln.dish, 1) })
                                }
                                .padding(.vertical, g.x(14))
                                .overlay(Rectangle().fill(Color(argb: 0x14FFFFFF)).frame(height: 1), alignment: .bottom)
                            }
                        }
                    }
                    .frame(maxHeight: .infinity)
                    if !lines.isEmpty {
                        let kc = lines.reduce(Int64(0)) { $0 + Int64($1.dish.kcal * $1.qty) }
                        let miss = lines.contains { $0.dish.kcal <= 0 }
                        if kc > 0 {
                            HStack(alignment: .lastTextBaseline) {
                                Image(systemName: "flame").font(.system(size: g.x(12))).foregroundColor(p.muted)
                                Text(L.tr(l, "totalKcal") + (miss ? " (" + L.tr(l, "partKcal") + ")" : "")).font(.manr(g.x(14))).foregroundColor(p.muted)
                                Spacer()
                                Text(num(kc) + " " + L.tr(l, "kcal")).font(.manr(g.x(18), .bold)).foregroundColor(p.text)
                            }
                        }
                        if pct > 0 { SumRow(k: L.tr(l, "subtotal"), v: fmtL(sub, l)); SumRow(k: L.tr(l, "service") + " \(pct)%", v: fmtL(svc, l)) }
                        HStack(alignment: .lastTextBaseline) {
                            Text(L.tr(l, "total")).font(.manr(g.x(15))).foregroundColor(p.muted)
                            Spacer()
                            Text(fmtL(sub + svc, l)).font(.manr(g.x(26), .bold)).foregroundColor(p.gold)
                        }
                    }
                    if !lines.isEmpty && dlvAvail {
                        GoldBtn(icon: "scooter", text: L.tr(l, "dlvBtn")) { dlvForm = true }
                    } else if canCall {
                        let pend = st.calls["bill"] != nil
                        GoldBtn(icon: "doc.text", text: L.tr(l, pend ? "billSent" : "askBill"), enabled: !pend) {
                            st.send("bill", table: table, all: dishes, service: settings.service, lang: l)
                        }
                    } else if !lines.isEmpty {
                        HStack(spacing: g.x(10)) {
                            Image(systemName: "checkmark").font(.system(size: g.x(18), weight: .bold)).foregroundColor(p.gold)
                            Text(L.tr(l, "askWaiter")).font(.manr(g.x(15), .semibold)).foregroundColor(p.gold).multilineTextAlignment(.center)
                        }
                        .frame(maxWidth: .infinity, minHeight: g.x(56))
                        .padding(.horizontal, g.x(16)).padding(.vertical, g.x(12))
                        .background(RoundedRectangle(cornerRadius: g.x(16)).fill(p.gold.opacity(0.08)))
                        .overlay(RoundedRectangle(cornerRadius: g.x(16)).strokeBorder(p.gold.opacity(0.35), lineWidth: 1))
                    }
                }
            }
            .padding(.horizontal, g.x(g.phone ? 18 : 28)).padding(.top, g.x(g.phone ? 20 : 28)).padding(.bottom, g.x(g.phone ? 18 : 24) + bottomInset)
            .frame(maxWidth: g.x(w), maxHeight: .infinity, alignment: .top)
            .background(p.panel.ignoresSafeArea())
            .overlay(Rectangle().fill(p.line).frame(width: 1), alignment: .leading)
            .contentShape(Rectangle())
            .onTapGesture { }
        }
    }
}

private struct SumRow: View {
    let k: String, v: String
    @Environment(\.geo) private var g
    @ObservedObject private var th = Th.shared
    var body: some View {
        HStack(alignment: .lastTextBaseline) {
            Text(k).font(.manr(g.x(14))).foregroundColor(th.p.muted)
            Spacer()
            Text(v).font(.manr(g.x(14), .semibold)).foregroundColor(th.p.text)
        }
    }
}

struct GoldBtn: View {
    let icon: String?
    let text: String
    var enabled = true
    let action: () -> Void
    @Environment(\.geo) private var g
    @ObservedObject private var th = Th.shared
    var body: some View {
        Button(action: action) {
            HStack(spacing: g.x(10)) {
                if let i = icon { Image(systemName: i).font(.system(size: g.x(18), weight: .semibold)) }
                Text(text).font(.manr(g.x(16), .extrabold))
            }
            .foregroundColor(th.p.dark)
            .frame(maxWidth: .infinity).frame(height: g.x(56))
            .background(Capsule().fill(th.p.gold.opacity(enabled ? 1 : 0.5)))
        }
        .buttonStyle(PressDim()).disabled(!enabled)
    }
}

private struct DoneView: View {
    let o: JSON
    let onOk: () -> Void
    @Environment(\.geo) private var g
    @ObservedObject private var th = Th.shared
    @ObservedObject private var lang = LangStore.shared
    var body: some View {
        let p = th.p, l = lang.lang
        let id = o.l("id"), tot = o.l("total")
        VStack(spacing: g.x(14)) {
            Spacer()
            Image(systemName: "checkmark").font(.system(size: g.x(26), weight: .bold)).foregroundColor(p.gold)
                .frame(width: g.x(84), height: g.x(84)).overlay(Circle().strokeBorder(p.gold, lineWidth: 2))
            Text(L.tr(l, "dlvOkT") + (id > 0 ? " #\(id)" : "")).font(.mont(g.x(22), .extrabold)).foregroundColor(p.text)
            Text(L.tr(l, "dlvOk")).font(.manr(g.x(15))).foregroundColor(p.muted).multilineTextAlignment(.center).frame(maxWidth: g.x(300))
            if tot > 0 { Text(fmtL(tot, l)).font(.manr(g.x(22), .bold)).foregroundColor(p.gold) }
            GoldBtn(icon: nil, text: L.tr(l, "ok"), action: onOk).frame(width: g.x(220))
            Spacer()
        }
        .frame(maxWidth: .infinity)
    }
}

/* one GPS fix (25 s limit), like the web's getCurrentPosition */
final class OneFix: NSObject, CLLocationManagerDelegate {
    private let m = CLLocationManager()
    private var done: ((CLLocation?, Bool) -> Void)?
    private var timer: Timer?
    func start(_ cb: @escaping (CLLocation?, Bool) -> Void) {
        done = cb
        m.delegate = self
        m.desiredAccuracy = kCLLocationAccuracyNearestTenMeters
        let st = m.authorizationStatus
        if st == .denied || st == .restricted { finish(nil, denied: true); return }
        if st == .notDetermined { m.requestWhenInUseAuthorization() } else { m.requestLocation() }
        timer = Timer.scheduledTimer(withTimeInterval: 25, repeats: false) { [weak self] _ in self?.finish(self?.m.location, denied: false) }
    }
    func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) {
        let st = manager.authorizationStatus
        if st == .authorizedWhenInUse || st == .authorizedAlways { manager.requestLocation() }
        else if st == .denied || st == .restricted { finish(nil, denied: true) }
    }
    func locationManager(_ manager: CLLocationManager, didUpdateLocations locations: [CLLocation]) { finish(locations.last, denied: false) }
    func locationManager(_ manager: CLLocationManager, didFailWithError error: Error) { finish(manager.location, denied: false) }
    private func finish(_ l: CLLocation?, denied: Bool) {
        timer?.invalidate(); timer = nil
        let cb = done; done = nil
        DispatchQueue.main.async { cb?(l, denied) }
    }
}

private struct DeliveryForm: View {
    let lines: [CartLine]
    let settings: Settings
    let sub: Int64
    let onBack: () -> Void
    let onClose: () -> Void
    let onDone: (JSON) -> Void
    @Environment(\.geo) private var g
    @ObservedObject private var th = Th.shared
    @ObservedObject private var lang = LangStore.shared
    @State private var editMe = !(Prefs.name.trimmed.count >= 2 && Prefs.phone.digits.count >= 9)
    @State private var name = Prefs.name
    @State private var phone = Prefs.phone.or("+998 ")
    @State private var addr = Prefs.dlvAddr
    @State private var note = ""
    @State private var pay = "cash"
    @State private var lat: Double? = nil
    @State private var lng: Double? = nil
    @State private var locMsg = ""
    @State private var locWait = false
    @State private var busy = false
    @State private var err = ""
    @State private var fix: OneFix? = nil

    var body: some View {
        let p = th.p, l = lang.lang
        let fee = settings.deliveryFee
        let low = sub < settings.deliveryMin
        VStack(alignment: .leading, spacing: g.x(g.phone ? 12 : 18)) {
            HStack(spacing: g.x(10)) {
                IconBtn(icon: "chevron.left", size: 44, action: onBack)
                Text(L.tr(l, "dlvTitle").uppercased()).font(.mont(g.x(20), .extrabold)).foregroundColor(p.text)
                Spacer()
                IconBtn(icon: "xmark", size: 44, action: onClose)
            }
            ScrollView {
                VStack(alignment: .leading, spacing: g.x(10)) {
                    let dn = settings.delivery.s("note")
                    if !dn.blank { Text(dn).font(.manr(g.x(13))).foregroundColor(p.muted) }
                    if !editMe {
                        HStack {
                            VStack(alignment: .leading) {
                                Text(name).font(.manr(g.x(16), .bold)).foregroundColor(p.text)
                                Text(phone).font(.manr(g.x(13))).foregroundColor(p.muted)
                            }
                            Spacer()
                            Button { editMe = true } label: { Text(L.tr(l, "dlvChange")).font(.manr(g.x(13), .extrabold)).foregroundColor(p.gold) }.buttonStyle(PressDim())
                        }
                        .padding(.horizontal, g.x(14)).padding(.vertical, g.x(12))
                        .background(RoundedRectangle(cornerRadius: g.x(14)).fill(Color(argb: 0x0AFFFFFF)))
                        .overlay(RoundedRectangle(cornerRadius: g.x(14)).strokeBorder(p.line, lineWidth: 1))
                    } else {
                        DlvField(label: L.tr(l, "dlvName"), text: $name, maxLen: 60)
                        DlvField(label: L.tr(l, "dlvPhone"), text: $phone, maxLen: 20, phone: true)
                    }
                    DlvField(label: L.tr(l, "dlvAddr"), text: $addr, ph: L.tr(l, "dlvAddrPh"), maxLen: 300, lines: 2)
                    let on = lat != nil
                    Button(action: locate) {
                        HStack(spacing: g.x(8)) {
                            Image(systemName: "mappin.and.ellipse").font(.system(size: g.x(16)))
                            Text(L.tr(l, locWait ? "dlvLocWait" : (on ? "dlvLocOk" : "dlvLoc"))).font(.manr(g.x(14), .bold))
                        }
                        .foregroundColor(on ? p.gold : p.text)
                        .frame(maxWidth: .infinity).frame(height: g.x(44))
                        .overlay(RoundedRectangle(cornerRadius: g.x(14)).stroke(on ? p.gold : p.line, style: StrokeStyle(lineWidth: 1.5, dash: on ? [] : [5, 4])))
                    }.buttonStyle(PressDim())
                    if !locMsg.isEmpty { Text(locMsg).font(.manr(g.x(13))).foregroundColor(Color(argb: 0xFFFF9A9A)) }
                    DlvField(label: L.tr(l, "dlvNote"), text: $note, ph: L.tr(l, "dlvNotePh"), maxLen: 200)
                    Text(L.tr(l, "dlvPay").uppercased()).font(.manr(g.x(12), .bold)).tracking(g.x(0.7)).foregroundColor(p.muted)
                    HStack(spacing: g.x(8)) {
                        ForEach([("cash", "dlvCash"), ("card", "dlvCard")], id: \.0) { item in
                            let v = item.0, k = item.1
                            let sel = pay == v
                            Button { pay = v } label: {
                                Text(L.tr(l, k)).font(.manr(g.x(14), .bold)).foregroundColor(sel ? p.gold : p.text)
                                    .frame(maxWidth: .infinity).frame(height: g.x(44))
                                    .background(RoundedRectangle(cornerRadius: g.x(14)).fill(sel ? p.gold.opacity(0.14) : Color(argb: 0x0AFFFFFF)))
                                    .overlay(RoundedRectangle(cornerRadius: g.x(14)).strokeBorder(sel ? p.gold : p.line, lineWidth: 1))
                            }.buttonStyle(PressDim())
                        }
                    }
                }
                .padding(.bottom, g.x(6))
            }
            SumRow(k: L.tr(l, "subtotal"), v: fmtL(sub, l))
            SumRow(k: L.tr(l, "dlvFee"), v: fee > 0 ? fmtL(fee, l) : L.tr(l, "dlvFree"))
            HStack(alignment: .lastTextBaseline) {
                Text(L.tr(l, "total")).font(.manr(g.x(15))).foregroundColor(p.muted)
                Spacer()
                Text(fmtL(sub + fee, l)).font(.manr(g.x(24), .bold)).foregroundColor(p.gold)
            }
            if low { Text(L.tr(l, "dlvMin").replacingOccurrences(of: "%s", with: fmtL(settings.deliveryMin, l))).font(.manr(g.x(13))).foregroundColor(Color(argb: 0xFFFF9A9A)) }
            if !err.isEmpty { Text(err).font(.manr(g.x(13))).foregroundColor(Color(argb: 0xFFFF9A9A)) }
            GoldBtn(icon: nil, text: L.tr(l, busy ? "dlvSending" : "dlvSend"), enabled: !low && !busy) { send(l) }
        }
    }

    private func locate() {
        locWait = true; locMsg = ""
        let f = OneFix(); fix = f
        f.start { loc, denied in
            locWait = false; fix = nil
            if let c = loc?.coordinate { lat = (c.latitude * 1e6).rounded() / 1e6; lng = (c.longitude * 1e6).rounded() / 1e6 }
            else { locMsg = L.t(denied ? "dlvLocDenied" : "dlvLocNo") }
        }
    }

    private func send(_ l: String) {
        let digits = phone.digits.count
        err = name.trimmed.count < 2 ? L.tr(l, "dlvErrName") : digits < 9 ? L.tr(l, "dlvErrPhone") : (addr.trimmed.count < 5 && lat == nil) ? L.tr(l, "dlvErrAddr") : ""
        if !err.isEmpty { return }
        busy = true; Prefs.dlvAddr = addr.trimmed
        let items: [JSON] = lines.map { ["id": $0.dish.id, "qty": $0.qty] }
        let args: JSON = ["p_name": name.trimmed, "p_phone": phone.trimmed, "p_address": addr.trimmed, "p_items": items,
                          "p_lat": lat.map { $0 as Any } ?? NSNull(), "p_lng": lng.map { $0 as Any } ?? NSNull(),
                          "p_note": note, "p_pay": pay, "p_lang": l, "p_source": "ios"]
        Task { @MainActor in
            let r = await Net.rpc("uno_order_create", args)
            busy = false
            if r.ok { Sfx.play("select"); onDone(r.obj ?? [:]) }
            else {
                let m = r.message
                err = m.contains("delivery_off") ? L.tr(l, "dlvOff")
                    : m.contains("min_sum") ? L.tr(l, "dlvMin").replacingOccurrences(of: "%s", with: fmtL(settings.deliveryMin, l))
                    : m.contains("too_many") ? L.tr(l, "rvMany")
                    : (m.contains("PGRST202") || m.contains("does not exist")) ? L.tr(l, "dlvSetup")
                    : L.tr(l, "sendFail")
            }
        }
    }
}

private struct DlvField: View {
    let label: String
    @Binding var text: String
    var ph = ""
    var maxLen = 300
    var lines = 1
    var phone = false
    @Environment(\.geo) private var g
    @ObservedObject private var th = Th.shared
    var body: some View {
        let p = th.p
        VStack(alignment: .leading, spacing: g.x(6)) {
            Text(label.uppercased()).font(.manr(g.x(12), .bold)).tracking(g.x(0.7)).foregroundColor(p.muted)
            ZStack(alignment: .topLeading) {
                if text.isEmpty && !ph.isEmpty { Text(ph).font(.manr(g.x(16))).foregroundColor(p.muted).padding(.top, lines > 1 ? 8 : 0).padding(.leading, lines > 1 ? 4 : 0) }
                if lines > 1 {
                    TextEditor(text: $text).font(.manr(g.x(16), .medium)).foregroundColor(p.text).frame(minHeight: g.x(54)).clearEditorBackground()
                } else {
                    TextField("", text: $text).font(.manr(g.x(16), .medium)).foregroundColor(p.text).accentColor(p.gold)
                        .keyboardType(phone ? .phonePad : .default)
                }
            }
            .onChange(of: text) { v in if v.count > maxLen { text = String(v.prefix(maxLen)) } }
            .padding(.horizontal, g.x(14)).padding(.vertical, g.x(12))
            .background(RoundedRectangle(cornerRadius: g.x(14)).fill(Color(argb: 0x0DFFFFFF)))
            .overlay(RoundedRectangle(cornerRadius: g.x(14)).strokeBorder(p.line, lineWidth: 1))
        }
    }
}
