import SwiftUI
import UIKit

/* ======= the menu screen, drawn like the web menu's stage: header · 3D coverflow carousel · dots · AI · languages (ui/MenuScreen.kt) ======= */

/* waiter / bill calls, toasts and dish statistics — the same behaviour as the web menu and the Android app */
final class MenuState: ObservableObject {
    @Published var toast: String? = nil
    @Published var calls: [String: Int64] = [:]          // kind -> call id (0 while sending)
    private var toastWork: DispatchWorkItem?
    private var watchers: [String: Task<Void, Never>] = [:]

    func toast(_ text: String) {
        toast = text
        toastWork?.cancel()
        let w = DispatchWorkItem { [weak self] in self?.toast = nil }
        toastWork = w
        DispatchQueue.main.asyncAfter(deadline: .now() + 3.2, execute: w)
    }

    @MainActor func send(_ kind: String, table: String, all: [Dish], service: Int, lang: String) {
        if calls[kind] != nil { toast(L.tr(lang, kind == "bill" ? "billSent" : "waitPlease")); return }
        calls[kind] = 0
        Task { @MainActor in
            var row: JSON = ["table_no": table, "kind": kind]
            if kind == "bill" {
                let ls = Cart.shared.lines(all)
                if !ls.isEmpty {
                    let sub = ls.reduce(Int64(0)) { $0 + $1.dish.price * Int64($1.qty) }
                    row["total"] = sub + Int64((Double(sub) * Double(service) / 100).rounded())
                    row["items"] = ls.map { ["n": $0.dish.name("uz"), "q": $0.qty, "p": $0.dish.price] as JSON }
                }
            }
            let r = await Net.insert("uno_calls", row)
            let id = r.arr?.first?.l("id") ?? 0
            if !r.ok || id == 0 { calls[kind] = nil; toast(L.tr(lang, r.message.contains("too_soon") ? "waitPlease" : "sendFail")); return }
            calls[kind] = id
            Sfx.play("waiter"); toast(L.tr(lang, kind == "bill" ? "billSent" : "waiterSent"))
            watch(kind, id, lang)
        }
    }

    @MainActor private func watch(_ kind: String, _ id: Int64, _ lang: String) {
        watchers[kind]?.cancel()
        watchers[kind] = Task { @MainActor in
            let until = Date().addingTimeInterval(15 * 60)
            while Date() < until {
                try? await Task.sleep(nanoseconds: 6_000_000_000)
                if Task.isCancelled { return }
                let r = await Net.get(Config.supabaseURL + "/rest/v1/uno_calls?select=status,accepted_by&id=eq.\(id)")
                let o = r.arr?.first
                if r.ok && o == nil { calls[kind] = nil; toast(L.tr(lang, "waiterComing")); return }
                if o?.s("status") == "accepted" {
                    calls[kind] = nil; Sfx.play("select")
                    let by = o?.s("accepted_by") ?? ""
                    toast(L.tr(lang, "waiterComing") + (by.blank || by == "null" ? "" : " — " + by)); return
                }
            }
            calls[kind] = nil
        }
    }

    /* statistics for the admin: seen = 2+ s in the middle, opened = details opened */
    private var stat: [String: [Int]] = [:]
    private var statN = 0
    private var centerId: String?
    private var centerAt = Date()
    func center(_ id: String?) {
        if id == centerId { return }
        if let c = centerId, Date().timeIntervalSince(centerAt) >= 2 { bump(c, 0) }
        centerId = id; centerAt = Date()
    }
    func opened(_ id: String) { bump(id, 1) }
    private func bump(_ id: String, _ k: Int) { var v = stat[id] ?? [0, 0]; v[k] += 1; stat[id] = v; statN += 1; if statN >= 25 { flush() } }
    func flush() {
        if statN == 0 { return }
        var c: JSON = [:]; for (id, v) in stat { c[id] = ["v": v[0], "o": v[1]] }
        stat = [:]; statN = 0
        Task { _ = await Net.rpc("uno_stat_add", ["p_counts": c]) }
    }
}

struct MenuScreen: View {
    let table: String
    var bottomInset: CGFloat = 0
    var body: some View {
        GeometryReader { gp in
            MenuStage(table: table, bottomInset: bottomInset, size: gp.size).environment(\.geo, Geo.of(gp.size.width, gp.size.height))
        }
    }
}

private struct MenuStage: View {
    let table: String
    let bottomInset: CGFloat
    let size: CGSize
    @Environment(\.geo) private var g
    @ObservedObject private var repo = Repo.shared
    @ObservedObject private var cart = Cart.shared
    @ObservedObject private var th = Th.shared
    @ObservedObject private var lang = LangStore.shared
    @ObservedObject private var nav = AppNav.shared
    @StateObject private var st = MenuState()
    @State private var pos: CGFloat = 0
    @State private var moving = false
    @State private var moveTok = 0
    @State private var searchOpen = false
    @State private var query = ""
    @State private var detail: Int? = nil
    @State private var cartOpen = false
    @State private var modeOn = ""      // "" food, "alco" = «Alco», "drink" = «Ichimliklar»

    private var cats: [Cat] { repo.settings.cats }
    /* every dish on the menu (the cart, the bill and the calls count all of them) … */
    private var allDishes: [Dish] { let c = cats; return repo.ordered(repo.dishes, c).filter { d in c.contains { $0.id == d.cat } } }
    private var mode: String { let c = cats, all = allDishes; return modeOn.isEmpty ? "" : (all.contains { d in c.first { $0.id == d.cat }?.kind == modeOn } ? modeOn : "") }
    /* … and the ones on screen: the food menu, or the «Ichimliklar» / «Alco» menu (buttons under the categories) */
    private var dishes: [Dish] { let c = cats, m = mode; return allDishes.filter { d in (c.first { $0.id == d.cat }?.kind ?? "") == m } }

    var body: some View {
        /* worked out ONCE per frame (the body runs ~60 times a second while a card slides):
           the sort, the Alco split and the sub-section tabs used to be recomputed for every dish, so the Alco menu stuttered */
        let cs = cats
        let kindOf: [String: String] = Dictionary(cs.map { ($0.id, $0.kind) }, uniquingKeysWith: { x, _ in x })
        let every = repo.ordered(repo.dishes, cs).filter { d in kindOf[d.cat] != nil }
        let showAlco = every.contains { kindOf[$0.cat] == "alco" }
        let showDrink = every.contains { kindOf[$0.cat] == "drink" }
        let m = (modeOn == "alco" && showAlco) || (modeOn == "drink" && showDrink) ? modeOn : ""
        let a = !m.isEmpty
        let list = every.filter { (kindOf[$0.cat] ?? "") == m }
        let used = a ? Self.usedSubs(cs, Set(cs.filter { kindOf[$0.id] == m }.map { $0.id }), list) : [:]
        let anyMode = showAlco || showDrink
        let pick: (String) -> Void = { k in Sfx.play("tick"); detail = nil; modeOn = (m == k ? "" : k); pos = 0 }
        let floatAlco = g.kind == .phoneL
        let n = list.count
        let ci = Int(pos.rounded())
        let center: Dish? = n == 0 ? nil : list[((ci % n) + n) % n]
        let canCall = !table.isEmpty && repo.settings.callsOn
        let l = lang.lang
        let p = th.p
        /* Alco menu: the tabs are the sub-sections themselves (Vinolar, Viskilar…), not «Spirtli ichimliklar» */
        let keyOf: (Dish) -> String = { d in Self.tabKey(d, used) }
        let seq = tabCats(list, used)
        let island = g.kind == .phone && Geo.windowSafe.top >= 54          // Dynamic Island: the header row sits beside it
        let pad = g.phone ? EdgeInsets(top: island ? -(Geo.windowSafe.top - 9.5) : (g.kind == .phone && Geo.windowSafe.top > 30 ? -6 : g.x(12)), leading: g.x(14), bottom: 0, trailing: g.x(14)) : EdgeInsets(top: g.x(22), leading: g.x(32), bottom: 0, trailing: g.x(32))
        let bottomPad = g.x(g.kind == .phoneL ? 26 : (g.phone ? 54 : 66)) + bottomInset   // on its side the card takes the room down to the dots
        ZStack {
            ThemeBackdrop(moving: nav.tab == 0 && detail == nil && !cartOpen)
            VStack(spacing: g.x(g.phone ? 10 : 14)) {
                MenuHeader(settings: repo.settings, seq: seq, curCat: center.map(keyOf), island: island, searchOpen: $searchOpen, query: $query,
                           count: cart.count(every), sum: cart.subtotal(every), canCall: canCall, waiterPending: st.calls["waiter"] != nil,
                           onCat: { k in pickTab(k, list, used) },
                           onWaiter: { st.send("waiter", table: table, all: every, service: repo.settings.service, lang: l) },
                           onCart: { Sfx.play("tick"); cartOpen = true })
                    /* phone on its side: logo in the top-left corner, search and cart in the top-right, the sections get the room between */
                    .padding(.horizontal, g.kind == .phoneL ? -max(0, Geo.windowSafe.left + g.x(14) - 22) : 0)
                /* sub-sections of the current category (Viskilar, Pivalar…): a second row; tapping one jumps to its first dish */
                let curCatObj = cats.first { $0.id == center?.cat }
                let subsNow = (curCatObj?.subs ?? []).filter { s in list.contains { $0.cat == curCatObj?.id && $0.sub == s.id } }
                if !searchOpen && ((!subsNow.isEmpty && !a) || (anyMode && !floatAlco)) {
                    HStack(spacing: g.x(8)) {
                        // «Ichimliklar» on the left, «Alco» stays on the right
                        if showDrink && !floatAlco { ModeBtns(drink: true, alco: false, mode: m, onPick: pick) }
                        ZStack {
                            if !subsNow.isEmpty && !a {
                                SubTabs(subs: subsNow, cur: center?.sub) { sid in
                                    if let i = list.firstIndex(where: { $0.cat == curCatObj?.id && $0.sub == sid }) { Sfx.play("tick"); let cur = Int(pos.rounded()); goTo(cur - mod(cur, n) + i) }
                                }
                            }
                        }.frame(maxWidth: .infinity)
                        if showAlco && !floatAlco { ModeBtns(drink: false, alco: true, mode: m, onPick: pick) }
                    }
                }
                if searchOpen && !query.blank {
                    SearchResults(dishes: list, query: query) { d in
                        Sfx.play("dish"); searchOpen = false; query = ""
                        if let i = list.firstIndex(where: { $0.id == d.id }) { goTo(i, animate: false); openDetail(i, list) }
                    }
                } else if n == 0 {
                    Spacer()
                    Text(L.tr(l, repo.loaded ? "empty" : "loading")).font(.manr(g.x(18), .bold)).foregroundColor(p.text)
                    Spacer()
                } else {
                    Coverflow(dishes: list, pos: $pos, moving: moving, st: st,
                              onCenterTap: { Sfx.play("dish"); openDetail(Int(pos.rounded()), list) },
                              onStep: { d in Sfx.play("swipe"); goTo(Int(pos.rounded()) + d) },
                              onSettle: { goTo($0) },
                              onDragPos: { v in var t = Transaction(); t.disablesAnimations = true; withTransaction(t) { pos = v } })
                }
            }
            /* phone on its side: the screen is low, so «Alco» floats in its place under the header instead of taking a row —
               the card keeps that height and stays as big as it was before the button came */
            .overlay(alignment: .topLeading) {
                if floatAlco && showDrink && !searchOpen {
                    ModeBtns(drink: true, alco: false, mode: m, onPick: pick).padding(.top, g.x(60) + g.x(8))
                }
            }
            .overlay(alignment: .topTrailing) {
                if floatAlco && showAlco && !searchOpen {
                    ModeBtns(drink: false, alco: true, mode: m, onPick: pick).padding(.top, g.x(60) + g.x(8))
                }
            }
            .padding(pad).padding(.bottom, bottomPad)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)

            if n > 0 && !(searchOpen && !query.blank), let c = center {
                let inCat = list.filter { keyOf($0) == keyOf(c) }
                let idx = inCat.firstIndex { $0.id == c.id } ?? 0
                if inCat.count > 1 {
                    Dots(count: inCat.count, cur: idx) { k in
                        if let gi = list.firstIndex(where: { $0.id == inCat[k].id }) { let cur = Int(pos.rounded()); goTo(cur - mod(cur, n) + gi) }
                    }
                    .padding(.bottom, g.x(g.kind == .phoneL ? 4 : (g.phone ? 10 : 18)) + bottomInset)
                    .offset(y: g.kind == .phoneL ? g.x(13) : 0)          // on its side: below the card's gold base line, not on it
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottom)
                }
            }
            let sideOut: CGFloat = g.kind == .phoneL ? max(0, Geo.windowSafe.left + g.x(12) - 22) : 0   // on its side: out to the corners
            AiFab { Sfx.play("tick"); nav.aiOpen = true }
                .padding(.leading, g.x(g.phone ? 12 : 32) - sideOut).padding(.bottom, g.x(g.phone ? 6 : 17) + bottomInset)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomLeading)
            Langs()
                .padding(.trailing, g.x(g.phone ? 12 : 32) - sideOut).padding(.bottom, g.x(g.phone ? 10 : 17) + bottomInset)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomTrailing)

            if let di = detail {
                DishDetail(dishes: list, index: di, settings: repo.settings, sharedDevice: !table.isEmpty,
                           onClose: { detail = nil },
                           onStep: { dir in
                               Sfx.play("select"); let ni = di + dir; detail = ni; goTo(ni, animate: false)
                               if n > 0 { st.opened(list[mod(ni, n)].id) }
                           }, bottomInset: bottomInset)
                    .transition(.opacity).zIndex(450)
            }
            if cartOpen {
                CartDrawer(dishes: every, settings: repo.settings, st: st, table: table, canCall: canCall, bottomInset: bottomInset) { cartOpen = false }
                    .transition(.move(edge: .trailing).combined(with: .opacity)).zIndex(500)
            }
            if let t = st.toast {
                MenuToast(text: t).padding(.top, g.x(100)).frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
                    .transition(.opacity).zIndex(600).allowsHitTesting(false)
            }
        }
        .animation(.easeOut(duration: 0.25), value: cartOpen)
        /* a dish picked in the AI chat: bring it to the middle and open it */
        .onChange(of: nav.goDish) { id in
            guard let id = id else { return }
            nav.goDish = nil
            /* the dish lives in the other menu (a drink while the food is shown, or the other way round): switch first */
            if !dishes.contains(where: { $0.id == id }), let d = allDishes.first(where: { $0.id == id }), let c = cats.first(where: { $0.id == d.cat }), c.kind != mode {
                modeOn = c.kind; pos = 0
            }
            let list = dishes, n = list.count
            guard n > 0, let gi = list.firstIndex(where: { $0.id == id }) else { return }
            searchOpen = false; query = ""; cartOpen = false; detail = nil
            let cur = Int(pos.rounded()); let target = cur - mod(cur, n) + gi
            goTo(target, animate: false)
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.25) { openDetail(target, list) }
        }
        .animation(.easeOut(duration: 0.2), value: detail != nil)
        .animation(.easeOut(duration: 0.2), value: st.toast)
        .onChange(of: center?.id) { id in if detail == nil { st.center(id) } }
        .onChange(of: detail) { d in nav.detailOpen = d != nil }
        .task { await Reviews.shared.loadSums() }
        .onDisappear { st.center(nil); st.flush() }
    }

    private func mod(_ a: Int, _ n: Int) -> Int { n == 0 ? 0 : ((a % n) + n) % n }
    private func goTo(_ i: Int, animate: Bool = true) {
        moveTok += 1; let tok = moveTok
        moving = true
        if animate { withAnimation(.interpolatingSpring(stiffness: 260, damping: 25)) { pos = CGFloat(i) } }
        else { var t = Transaction(); t.disablesAnimations = true; withTransaction(t) { pos = CGFloat(i) } }
        DispatchQueue.main.asyncAfter(deadline: .now() + (animate ? 0.55 : 0.05)) { if tok == moveTok { moving = false } }
    }
    /* "cat::sub" — one sub-section of a drinks category; "cat::" — its drinks with no sub-section; otherwise the category id */
    private static func usedSubs(_ cs: [Cat], _ alcoIds: Set<String>, _ list: [Dish]) -> [String: Set<String>] {
        var used: [String: Set<String>] = [:]
        for c in cs where alcoIds.contains(c.id) {
            let ids = Set(c.subs.map { $0.id }); let u = Set(list.filter { $0.cat == c.id && ids.contains($0.sub) }.map { $0.sub })
            if !u.isEmpty { used[c.id] = u }
        }
        return used
    }
    /* used: drinks category → the sub-sections that have drinks (empty outside the Alco menu) */
    private static func tabKey(_ d: Dish, _ used: [String: Set<String>]) -> String {
        guard let u = used[d.cat] else { return d.cat }
        return u.contains(d.sub) ? d.cat + "::" + d.sub : d.cat + "::"
    }
    private func tabCats(_ list: [Dish], _ used: [String: Set<String>]) -> [Cat] {
        if used.isEmpty { var seen = Set<String>(); for d in list { seen.insert(d.cat) }; return cats.filter { seen.contains($0.id) } }
        var seen = Set<String>(), out: [Cat] = []
        for d in list {
            let k = Self.tabKey(d, used); if seen.contains(k) { continue }; seen.insert(k)
            guard let c = cats.first(where: { $0.id == d.cat }) else { continue }
            let parts = k.components(separatedBy: "::")
            if parts.count == 2, !parts[1].isEmpty, let s = c.subs.first(where: { $0.id == parts[1] }) {
                out.append(Cat(id: k, label: s.label, labelRu: s.labelRu, labelEn: s.labelEn))
            } else { out.append(Cat(id: k, label: c.label, labelRu: c.labelRu, labelEn: c.labelEn)) }
        }
        return out
    }
    private func pickTab(_ k: String, _ list: [Dish], _ used: [String: Set<String>]) {
        guard let i = list.firstIndex(where: { Self.tabKey($0, used) == k }) else { return }
        Sfx.play("tick"); let cur = Int(pos.rounded()); goTo(cur - mod(cur, list.count) + i, animate: false)
    }
    private func pickCat(_ id: String, _ list: [Dish]) {
        guard let i = list.firstIndex(where: { $0.cat == id }) else { return }
        Sfx.play("tick"); let cur = Int(pos.rounded()); goTo(cur - mod(cur, list.count) + i, animate: false)
    }
    private func openDetail(_ i: Int, _ list: [Dish]) {
        detail = i
        if !list.isEmpty { st.opened(list[mod(i, list.count)].id) }
    }
}

/* ---------------- header ---------------- */
private struct MenuHeader: View {
    let settings: Settings
    let seq: [Cat]
    let curCat: String?
    let island: Bool
    @Binding var searchOpen: Bool
    @Binding var query: String
    let count: Int
    let sum: Int64
    let canCall: Bool
    let waiterPending: Bool
    let onCat: (String) -> Void
    let onWaiter: () -> Void
    let onCart: () -> Void
    @Environment(\.geo) private var g

    var body: some View {
        let iconB: CGFloat = g.phone ? 48 : 44
        let gap = g.x(g.phone ? 8 : 14)
        let buttons = HStack(spacing: gap) {
            IconBtn(icon: "magnifyingglass", size: iconB) { searchOpen = true; query = "" }
            if canCall { IconBtn(icon: "bell", size: iconB, gold: waiterPending, action: onWaiter) }
            CartBtn(count: count, sum: sum, action: onCart)
        }
        if g.portrait && island {
            /* logo left of the Dynamic Island, search and cart right of it */
            let side = max(90, (UIScreen.main.bounds.width - 36 - 138) / 2)
            VStack(spacing: g.x(10)) {
                HStack(spacing: 0) {
                    LogoView(settings: settings, compact: true).frame(width: side, alignment: .leading)
                    Spacer(minLength: 0)
                    HStack(spacing: 6) {
                        IconBtn(icon: "magnifyingglass", size: 38) { searchOpen = true; query = "" }
                        if canCall { IconBtn(icon: "bell", size: 38, gold: waiterPending, action: onWaiter) }
                        CartBtn(count: count, sum: sum, compact: true, action: onCart).layoutPriority(-1)
                    }
                    .frame(width: side, alignment: .trailing)
                }
                .frame(height: 40)
                .padding(.horizontal, max(0, 18 - g.x(14)))
                middle
            }
        } else if g.portrait {
            VStack(spacing: g.x(g.phone ? 10 : 12)) {
                HStack(spacing: gap) { LogoView(settings: settings); Spacer(minLength: 0); buttons }
                middle
            }
        } else {
            HStack(spacing: g.x(g.phone ? 12 : 14)) {
                if g.phone { LogoView(settings: settings).fixedSize() }
                else { LogoView(settings: settings).frame(minWidth: g.x(150), maxWidth: g.x(250), alignment: .leading) }
                middle.frame(maxWidth: searchOpen ? g.x(480) : .infinity).frame(maxWidth: .infinity)
                buttons
            }
            .frame(height: g.x(60))
        }
    }
    @ViewBuilder private var middle: some View {
        if searchOpen { SearchBox(query: $query) { searchOpen = false; query = "" } }
        else { CatTabs(seq: seq, cur: curCat, onPick: onCat) }
    }
}

private struct LogoView: View {
    let settings: Settings
    var compact = false
    @Environment(\.geo) private var g
    @ObservedObject private var th = Th.shared
    @ObservedObject private var lang = LangStore.shared
    @State private var taps = 0
    @State private var last = Date.distantPast
    var body: some View {
        let words = settings.name.trimmed.split(whereSeparator: { $0 == " " }).map(String.init)
        let name = (words.first ?? "UNO").uppercased()
        let sub = words.count > 1 ? words.dropFirst().joined(separator: " ") : L.tr(lang.lang, "restaurant")
        HStack(spacing: compact ? 6 : g.x(g.phone ? 7 : 10)) {
            Group {
                if !settings.logoId.isEmpty { RemoteImage(url: Repo.shared.media(settings.logoId), fill: false) }
                else { Image("Logo").resizable().scaledToFit() }
            }
            .frame(width: compact ? 38 : g.x(g.phone ? 60 : 58), height: compact ? 38 : g.x(g.phone ? 60 : 58))
            let ns: CGFloat = compact ? 19 : g.x(g.phone ? 23 : 25)
            VStack(alignment: .leading, spacing: compact ? 1 : g.x(3)) {
                /* the name in a classic serif, like the engraved letters of the emblem */
                Text(name).font(.system(size: ns, weight: .bold, design: .serif)).tracking(ns * 0.14)
                    .foregroundColor(th.p.text).lineLimit(1)
                Text(g.phone ? sub.uppercased().replacingOccurrences(of: " ", with: "\n") : sub.uppercased())
                    .font(.manr(compact ? 6.8 : g.x(g.phone ? 8.6 : 9), .bold)).tracking((compact ? 6.8 : g.x(9)) * (g.phone ? 0.2 : 0.32))
                    .foregroundColor(th.p.gold).lineLimit(g.phone ? 2 : 1).lineSpacing(compact ? 0.5 : g.x(2))
                    .minimumScaleFactor(0.8)
            }
        }
        .contentShape(Rectangle())
        /* hidden admin entry, as on the web: hold the logo or tap it 7 times */
        .onTapGesture {
            let now = Date(); taps = now.timeIntervalSince(last) < 1.5 ? taps + 1 : 1; last = now
            if taps >= 7 { taps = 0; AppNav.shared.web = "admin" }
        }
        .onLongPressGesture(minimumDuration: 0.8) { AppNav.shared.web = "admin" }
    }
}

struct IconBtn: View {
    let icon: String
    let size: CGFloat
    var gold = false
    let action: () -> Void
    @Environment(\.geo) private var g
    @ObservedObject private var th = Th.shared
    @State private var pulse = false
    var body: some View {
        let s = g.x(size)
        Button(action: action) {
            ZStack {
                if gold { Circle().fill(th.p.gold.opacity(pulse ? 0.25 : 0)).frame(width: s + g.x(12), height: s + g.x(12)) }
                Circle().fill(th.p.chip).frame(width: s, height: s)
                    .overlay(Circle().strokeBorder(gold ? th.p.gold : th.p.chipLine, lineWidth: 1))
                Image(systemName: icon).font(.system(size: g.x(size >= 48 ? 19 : 18), weight: .medium)).foregroundColor(gold ? th.p.gold : th.p.text)
            }
            .frame(width: s, height: s)
        }
        .buttonStyle(PressDim())
        .onAppear { if gold { withAnimation(.easeInOut(duration: 0.8).repeatForever()) { pulse = true } } }
        .onChange(of: gold) { v in if v { withAnimation(.easeInOut(duration: 0.8).repeatForever()) { pulse = true } } else { pulse = false } }
    }
}

private struct CartBtn: View {
    let count: Int
    let sum: Int64
    var compact = false
    let action: () -> Void
    @Environment(\.geo) private var g
    @ObservedObject private var th = Th.shared
    @ObservedObject private var lang = LangStore.shared
    var body: some View {
        if compact { small } else { full }
    }
    /* beside the Dynamic Island: the sum, with the number of dishes on the cart icon */
    private var small: some View {
        Button(action: action) {
            HStack(spacing: 6) {
                Image(systemName: "cart").font(.system(size: 16, weight: .medium)).foregroundColor(th.p.text)
                    .overlay(alignment: .topTrailing) {
                        if count > 0 {
                            Text("\(count)").font(.manr(9, .extrabold)).foregroundColor(th.p.dark)
                                .padding(.horizontal, 4).frame(minWidth: 15, minHeight: 15).background(Capsule().fill(th.p.gold)).offset(x: 8, y: -7)
                        }
                    }
                Text(fmtShort(sum, lang.lang)).font(.manr(13, .extrabold)).foregroundColor(th.p.text).lineLimit(1).minimumScaleFactor(0.6)
            }
            .padding(.leading, 11).padding(.trailing, 12)
            .frame(height: 38)
            .background(Capsule().fill(th.p.chip))
            .overlay(Capsule().strokeBorder(th.p.chipLine, lineWidth: 1))
        }
        .buttonStyle(PressDim())
        .accessibilityIdentifier("cart")
    }
    private var full: some View {
        Button(action: action) {
            HStack(spacing: g.x(g.phone ? 9 : 10)) {
                Image(systemName: "cart").font(.system(size: g.x(20), weight: .medium)).foregroundColor(th.p.text)
                VStack(alignment: .leading, spacing: 0) {
                    Text(fmtShort(sum, lang.lang)).font(.manr(g.x(g.phone ? 15.5 : 15), .extrabold)).foregroundColor(th.p.text).lineLimit(1)
                    Text("\(count) " + L.tr(lang.lang, "items")).font(.manr(g.x(g.phone ? 11.5 : 11))).foregroundColor(th.p.muted).lineLimit(1)
                }
            }
            .padding(.leading, g.x(12)).padding(.trailing, g.x(g.phone ? 15 : 16))
            .frame(height: g.x(48))
            .background(Capsule().fill(th.p.chip))
            .overlay(Capsule().strokeBorder(th.p.chipLine, lineWidth: 1))
        }
        .buttonStyle(PressDim())
        .accessibilityIdentifier("cart")
    }
}

private struct CatTabs: View {
    let seq: [Cat]
    let cur: String?
    let onPick: (String) -> Void
    @Environment(\.geo) private var g
    @ObservedObject private var th = Th.shared
    @ObservedObject private var lang = LangStore.shared
    var body: some View {
        let p = th.p
        ScrollViewReader { sp in
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: g.x(4)) {
                    ForEach(Array(seq.enumerated()), id: \.element.id) { i, c in
                        let on = c.id == cur
                        Button { onPick(c.id) } label: {
                            Text(c.name(lang.lang).uppercased())
                                .font(.name(g.x(g.phone ? 11 : 12), .bold, mono: p.mono)).tracking(g.x(0.7))
                                .foregroundColor(on ? p.onText : p.tabText).lineLimit(1)
                                .padding(.horizontal, g.x(g.phone ? 12 : 13))
                                .frame(height: g.x(g.phone ? 36 : 40))
                                .background(Capsule().fill(on ? AnyShapeStyle(LinearGradient(colors: [p.onTop, p.onBot], startPoint: .top, endPoint: .bottom)) : AnyShapeStyle(Color.clear)))
                                .shadow(color: on && !Repo.shared.tabletMode ? p.onBot.opacity(0.35) : .clear, radius: g.x(5))
                        }
                        .buttonStyle(PlainTap())
                        .id(c.id)
                        .accessibilityIdentifier("cat_\(i)")
                    }
                }
                .padding(g.x(4))
            }
            .background(RoundedRectangle(cornerRadius: g.x(26)).fill(p.chip))
            .overlay(RoundedRectangle(cornerRadius: g.x(26)).strokeBorder(p.chipLine, lineWidth: 1))
            .clipShape(RoundedRectangle(cornerRadius: g.x(26)))
            /* the active tab sits in the middle */
            .onChange(of: cur) { c in if let c = c { withAnimation(.easeOut(duration: 0.3)) { sp.scrollTo(c, anchor: .center) } } }
            .onAppear { if let c = cur { sp.scrollTo(c, anchor: .center) } }
        }
    }
}

/* «Ichimliklar» and «Alco» side by side; each switches the guest menu to its drinks and back */
private struct ModeBtns: View {
    let drink: Bool, alco: Bool, mode: String
    let onPick: (String) -> Void
    @Environment(\.geo) private var g
    @ObservedObject private var lang = LangStore.shared
    var body: some View {
        let l = lang.lang
        HStack(spacing: g.x(8)) {
            if drink { AlcoBtn(on: mode == "drink", icon: "🥤", label: l == "ru" ? "Напитки" : (l == "en" ? "Drinks" : "Ichimliklar")) { onPick("drink") } }
            if alco { AlcoBtn(on: mode == "alco") { onPick("alco") } }
        }
    }
}

/* «Alco» (or «Ichimliklar»): switches the guest menu between food and those drinks; lit (with ✕) while that menu is open */
private struct AlcoBtn: View {
    let on: Bool
    var icon = "🍷"
    var label = "Alco"
    let onTap: () -> Void
    @Environment(\.geo) private var g
    @ObservedObject private var th = Th.shared
    var body: some View {
        let p = th.p
        Button(action: onTap) {
            HStack(spacing: g.x(6)) {
                Text(icon).font(.system(size: g.x(g.phone ? 13 : 14)))
                Text(label).font(.manr(g.x(g.phone ? 13 : 14), .extrabold)).foregroundColor(on ? p.onText : p.gold).lineLimit(1).fixedSize()
                if on { Text("✕").font(.system(size: g.x(g.phone ? 11 : 12), weight: .bold)).foregroundColor(p.onText.opacity(0.75)) }
            }
            .padding(.horizontal, g.x(g.phone ? 14 : 16)).frame(height: g.x(g.phone ? 32 : 34))
            .background(Capsule().fill(on ? AnyShapeStyle(LinearGradient(colors: [p.onTop, p.onBot], startPoint: .top, endPoint: .bottom)) : AnyShapeStyle(p.chip)))
            .overlay(Capsule().strokeBorder(on ? Color.clear : p.gold.opacity(0.55), lineWidth: 1))
        }
        .buttonStyle(PlainTap())
    }
}

private struct SubTabs: View {
    let subs: [Sub]
    let cur: String?
    let onPick: (String) -> Void
    @Environment(\.geo) private var g
    @ObservedObject private var th = Th.shared
    @ObservedObject private var lang = LangStore.shared
    var body: some View {
        let p = th.p
        ScrollViewReader { sp in
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: g.x(6)) {
                    ForEach(subs) { s in
                        let on = s.id == cur
                        Button { onPick(s.id) } label: {
                            Text(s.name(lang.lang)).font(.manr(g.x(g.phone ? 12.5 : 13), .bold))
                                .foregroundColor(on ? p.onText : p.text).lineLimit(1)
                                .padding(.horizontal, g.x(g.phone ? 14 : 16)).frame(height: g.x(g.phone ? 32 : 34))
                                .background(Capsule().fill(on ? AnyShapeStyle(LinearGradient(colors: [p.onTop, p.onBot], startPoint: .top, endPoint: .bottom)) : AnyShapeStyle(p.chip)))
                                .overlay(Capsule().strokeBorder(on ? Color.clear : p.chipLine, lineWidth: 1))
                        }
                        .buttonStyle(PlainTap()).id(s.id)
                    }
                }
                .padding(.horizontal, 2).frame(minWidth: UIScreen.main.bounds.width - g.x(g.phone ? 28 : 64))
            }
            .onChange(of: cur) { c in if let c = c { withAnimation(.easeOut(duration: 0.3)) { sp.scrollTo(c, anchor: .center) } } }
        }
        .frame(height: g.x(g.phone ? 32 : 34))
    }
}

private struct SearchBox: View {
    @Binding var query: String
    let onClose: () -> Void
    @Environment(\.geo) private var g
    @ObservedObject private var th = Th.shared
    @ObservedObject private var lang = LangStore.shared
    @FocusState private var focus: Bool
    var body: some View {
        HStack {
            ZStack(alignment: .leading) {
                if query.isEmpty { Text(L.tr(lang.lang, "searchPh")).font(.manr(g.x(15))).foregroundColor(th.p.muted).lineLimit(1) }
                TextField("", text: $query).font(.manr(g.x(15))).foregroundColor(th.p.text).accentColor(th.p.gold)
                    .focused($focus).disableAutocorrection(true).submitLabel(.search)
            }
            Button(action: onClose) {
                Image(systemName: "xmark").font(.system(size: g.x(13), weight: .bold)).foregroundColor(th.p.text)
                    .frame(width: g.x(36), height: g.x(36)).background(Circle().fill(Color(argb: 0xFF26282F)))
            }.buttonStyle(PressDim())
        }
        .padding(.leading, g.x(18)).padding(.trailing, g.x(6))
        .frame(height: g.x(48))
        .background(RoundedRectangle(cornerRadius: g.x(24)).fill(th.p.chip))
        .overlay(RoundedRectangle(cornerRadius: g.x(24)).strokeBorder(th.p.gold, lineWidth: 1))
        .onAppear { DispatchQueue.main.asyncAfter(deadline: .now() + 0.12) { focus = true } }
    }
}

private struct SearchResults: View {
    let dishes: [Dish]
    let query: String
    let onOpen: (Dish) -> Void
    @Environment(\.geo) private var g
    @ObservedObject private var th = Th.shared
    @ObservedObject private var lang = LangStore.shared
    var body: some View {
        let l = lang.lang
        let s = query.trimmed.lowercased()
        let res = dishes.filter { d in [d.name(l), d.ingr(l), d.desc(l), d.name("uz")].contains { $0.lowercased().contains(s) } }
        VStack(alignment: .leading, spacing: g.x(10)) {
            Text(L.tr(l, "results") + ": \(res.count)").font(.manr(g.x(15), .bold)).foregroundColor(th.p.text)
            if res.isEmpty {
                Text(L.tr(l, "none")).font(.manr(g.x(14))).foregroundColor(th.p.muted)
                Spacer()
            } else {
                ScrollView {
                    LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: g.x(20)), count: g.portrait ? 2 : 4), spacing: g.x(20)) {
                        ForEach(res) { d in ResultCard(d: d) { onOpen(d) } }
                    }
                    .padding(.bottom, g.x(20))
                }
            }
        }
    }
}

private struct ResultCard: View {
    let d: Dish
    let onOpen: () -> Void
    @Environment(\.geo) private var g
    @ObservedObject private var th = Th.shared
    @ObservedObject private var lang = LangStore.shared
    var body: some View {
        let p = th.p, l = lang.lang
        VStack(alignment: .leading, spacing: g.x(8)) {
            Button(action: onOpen) {
                RoundedRectangle(cornerRadius: g.x(16)).fill(p.cardTop)
                    .overlay(RemoteImage(url: Repo.shared.media(d.imgId), fill: false).padding(g.x(10)))
            }.buttonStyle(PlainTap())
            HStack(alignment: .top, spacing: g.x(8)) {
                Text(d.name(l).uppercased()).font(.name(g.x(14), .extrabold, mono: p.mono)).foregroundColor(p.text).lineLimit(2)
                Spacer(minLength: 0)
                Text(fmtL(d.price, l)).font(.manr(g.x(13), .extrabold)).foregroundColor(p.gold).lineLimit(1)
            }.padding(.horizontal, g.x(4))
            if !d.desc(l).blank { Text(d.desc(l)).font(.manr(g.x(12))).foregroundColor(p.muted).lineLimit(2).padding(.horizontal, g.x(4)) }
            HStack { Spacer(); StepView(d: d); Spacer() }
        }
        .padding(g.x(10))
        .frame(height: g.x(290))
        .background(RoundedRectangle(cornerRadius: g.x(22)).fill(LinearGradient(colors: [p.cardTop, p.cardBot], startPoint: .top, endPoint: .bottom)))
        .overlay(RoundedRectangle(cornerRadius: g.x(22)).strokeBorder(Color(argb: 0x14FFFFFF), lineWidth: 1))
    }
}

/* ---------------- carousel: the web's 3D coverflow (same offsets, scales, turn and dimming) ---------------- */
private struct CoverFX: AnimatableModifier {
    var p: CGFloat          // card index - carousel position
    let xs: [CGFloat], sc: [CGFloat], u: CGFloat, r: CGFloat
    var animatableData: CGFloat { get { p } set { p = newValue } }
    func body(content: Content) -> some View {
        let a = abs(p), sign: CGFloat = p < 0 ? -1 : 1
        let s = Geo.lerpA(sc, a), br = Geo.lerpA(Geo.BR, a)
        return content
            .overlay(RoundedRectangle(cornerRadius: r).fill(Color.black.opacity(Double(max(0, 1 - br)))).allowsHitTesting(false))
            .rotation3DEffect(.degrees(Double(-sign * Geo.lerpA(Geo.RY, a))), axis: (x: 0, y: 1, z: 0), perspective: 0.4)
            .scaleEffect(s)
            .offset(x: sign * Geo.lerpA(xs, a) * u)
            .opacity(a >= 3 ? 0 : Double(Geo.lerpA(Geo.OP, a)))
    }
}

private struct Coverflow: View {
    let dishes: [Dish]
    @Binding var pos: CGFloat
    let moving: Bool
    @ObservedObject var st: MenuState
    let onCenterTap: () -> Void
    let onStep: (Int) -> Void
    let onSettle: (Int) -> Void
    let onDragPos: (CGFloat) -> Void
    @Environment(\.geo) private var g
    @ObservedObject private var nav = AppNav.shared
    @ObservedObject private var th = Th.shared
    @StateObject private var lp = LoopPlayer()
    @State private var dragging = false
    @State private var dragStart: CGFloat = 0
    @State private var dragBase = 0
    @State private var lastDrag = Date.distantPast
    @State private var vidFor: String? = nil
    @Environment(\.scenePhase) private var phase

    /* a swipe that starts on the photo must not open the dish: the photo button fires when the finger lifts,
       so a tap only counts if no drag moved the finger in the last moment */
    private func tapOK() -> Bool { !dragging && Date().timeIntervalSince(lastDrag) > 0.35 }

    var body: some View {
        GeometryReader { gp in
            let n = dishes.count
            let th0 = gp.size.height / g.u, tw = gp.size.width / g.u
            let wide = g.kind == .phoneL
            let cw: CGFloat = wide ? max(200, th0 - 4) - 28 + 28 + 10 + 300 : min(min(max(th0 - g.extra - 6, 260), g.maxW), tw - 20)
            let ch: CGFloat = wide ? max(200, th0 - 4) : cw + g.extra
            let k0 = cw / g.baseW
            let xs: [CGFloat] = wide ? [0, 0.72, 1, 1.18, 1.3].map { $0 * cw } : g.xs.map { $0 * k0 }
            let sc: [CGFloat] = wide ? [1, 0.62, 0.51, 0.43, 0.38] : g.sc
            let slotW = wide ? 0.72 * cw : g.slot * k0
            let top = max((th0 - ch) / 2, 0)
            let ci = Int(pos.rounded())
            let cd = dishes[((ci % n) + n) % n]
            let settled = !moving && !dragging
            let r = g.x(g.phone ? 24 : 28)
            let padC: CGFloat = wide ? 14 : (g.phone ? 11 : 14)
            let ms: CGFloat = wide ? ch - 28 : cw - 2 * padC
            let cx = gp.size.width / 2, cy = g.x(top + ch / 2)
            ZStack(alignment: .topLeading) {
                ForEach(Array((ci - 3)...(ci + 3)), id: \.self) { i in
                    let d = dishes[((i % n) + n) % n]
                    let di = abs(i - ci)
                    DishCard(d: d, center: i == ci, cw: cw, ch: ch, wide: wide) {
                        guard tapOK() else { return }
                        if i == ci { onCenterTap() } else { Sfx.play("select"); onSettle(i) }
                    }
                    .frame(width: g.x(cw), height: g.x(ch))
                    .overlay(Group {
                        /* a tap on a side card brings it to the middle; only the visible neighbours take taps */
                        if di >= 1 && di <= 2 { Color.clear.contentShape(Rectangle()).onTapGesture { guard tapOK() else { return }; Sfx.play("select"); onSettle(i) } }
                    })
                    .allowsHitTesting(di <= 2)
                    .modifier(CoverFX(p: CGFloat(i) - pos, xs: xs, sc: sc, u: g.u, r: r))
                    .position(x: cx, y: cy)
                    .zIndex(Double(100 - di * 10) + (i < ci ? 0.5 : 0))
                }
                /* ONE video surface for the whole menu, over the middle card's photo */
                let showVid = settled && !cd.videoId.isEmpty && vidFor == cd.id && lp.url != nil && lp.shownFor == lp.url && !nav.detailOpen
                ZStack(alignment: .topLeading) {
                    VideoSurface(lp: lp)
                    VideoBadges(d: cd, wide: wide)
                }
                .frame(width: g.x(ms), height: g.x(ms))
                .clipShape(RoundedRectangle(cornerRadius: g.x(g.phone ? 17 : 20)))
                .contentShape(Rectangle())
                .onTapGesture { if tapOK() { onCenterTap() } }
                .opacity(showVid ? 1 : 0)
                .animation(showVid ? .easeIn(duration: 0.5) : nil, value: showVid)
                .allowsHitTesting(showVid)
                .position(x: cx - g.x(cw / 2) + g.x(padC) + g.x(ms / 2), y: g.x(top + padC + ms / 2))
                .zIndex(120)
                /* New Year bow: the video surface sits above the card, so the bow is drawn again on top of it while a video plays */
                if th.p.id == "yangiyil" {
                    Bow().frame(width: g.x(80), height: g.x(70))
                        .position(x: cx - g.x(cw / 2) - g.x(22) + g.x(40), y: g.x(top) - g.x(30) + g.x(35))
                        .opacity(showVid ? 1 : 0)
                        .zIndex(125).allowsHitTesting(false)
                }
                if !dragging {
                    Capsule().fill(th.p.gold).frame(width: g.x(150), height: g.x(3)).shadow(color: th.p.gold, radius: g.x(5))
                        .position(x: cx, y: g.x(top + ch))
                        .zIndex(150).allowsHitTesting(false)
                }
                let ab: CGFloat = g.phone ? 38 : 48
                ArrowBtn(left: true, size: ab) { onStep(-1) }.position(x: g.x(ab / 2), y: gp.size.height / 2).zIndex(200)
                ArrowBtn(left: false, size: ab) { onStep(1) }.position(x: gp.size.width - g.x(ab / 2), y: gp.size.height / 2).zIndex(200)
            }
            .frame(width: gp.size.width, height: gp.size.height)
            .contentShape(Rectangle())
            /* high priority: once the finger has moved 12 pt this is a swipe — it wins over the photo / add buttons under the finger
               (as a plain .gesture the button took the touch and lifting the finger opened the dish) */
            .highPriorityGesture(DragGesture(minimumDistance: 12, coordinateSpace: .local)
                .onChanged { v in
                    lastDrag = Date()   // the finger moved: when it lifts, this was a swipe, not a tap on the photo
                    if !dragging {
                        guard abs(v.translation.width) > abs(v.translation.height) else { return }
                        dragging = true; dragStart = pos; dragBase = Int(pos.rounded())
                    }
                    let slotPx = g.x(slotW)
                    onDragPos(min(max(dragStart - v.translation.width / slotPx, CGFloat(dragBase) - 1), CGFloat(dragBase) + 1))
                }
                .onEnded { v in
                    lastDrag = Date()
                    guard dragging else { return }
                    dragging = false
                    /* one card per swipe, like flipping pages: a short flick or a quarter-card drag moves exactly one */
                    let slotPx = g.x(slotW)
                    let moved = min(max(dragStart - v.translation.width / slotPx, CGFloat(dragBase) - 1), CGFloat(dragBase) + 1) - dragStart
                    let flick = v.predictedEndTranslation.width - v.translation.width
                    var step = 0
                    if moved > 0.22 || (flick < -110 && moved > 0.02) { step = 1 }
                    else if moved < -0.22 || (flick > 110 && moved < -0.02) { step = -1 }
                    if step != 0 { Sfx.play("swipe") }
                    onSettle(dragBase + step)
                })
            .onChange(of: cd.id) { _ in if vidFor != cd.id { lp.stop(); vidFor = nil } }
            .task(id: "\(cd.id)|\(settled)|\(nav.tab)|\(nav.detailOpen)|\(nav.aiOpen)|\(phase == .active)") {
                /* a page or the dish detail (it has its own player) covers the menu: this one stops */
                if nav.tab != 0 || nav.detailOpen || nav.aiOpen || phase != .active { lp.pause(); return }
                if settled && !cd.videoId.isEmpty {
                    if vidFor == cd.id { lp.resume(); return }
                    try? await Task.sleep(nanoseconds: 350_000_000)
                    if Task.isCancelled { return }
                    if let u = Repo.shared.media(cd.videoId, video: true) { lp.play(u); vidFor = cd.id }
                } else if !settled { lp.pause() }
            }
        }
    }
}

private struct VideoBadges: View {
    let d: Dish
    let wide: Bool
    @Environment(\.geo) private var g
    @ObservedObject private var lang = LangStore.shared
    @ObservedObject private var th = Th.shared
    @ObservedObject private var rv = Reviews.shared
    var body: some View {
        let bp = g.x(wide ? 8 : 14)
        ZStack {
            if !wide, let c = Repo.shared.settings.cats.first(where: { $0.id == d.cat }) {
                BadgeView(text: (th.p.mono ? "✈ " : "") + (c.subs.first { $0.id == d.sub }?.name(lang.lang) ?? c.name(lang.lang)).uppercased(), gold: true).padding(bp).frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            }
            BadgeView(text: "VIDEO", dot: true).padding(bp).frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topTrailing)
            if let s = rv.sums[d.id], s.cnt > 0 { RatingBadge(s: s).padding(bp).frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomLeading) }
        }
    }
}

struct ArrowBtn: View {
    let left: Bool
    let size: CGFloat
    let action: () -> Void
    @Environment(\.geo) private var g
    @ObservedObject private var th = Th.shared
    var body: some View {
        Button(action: action) {
            Image(systemName: left ? "chevron.left" : "chevron.right").font(.system(size: g.x(16), weight: .semibold)).foregroundColor(th.p.text)
                .frame(width: g.x(size), height: g.x(size))
                .background(Circle().fill(th.p.chip.opacity(0.85)))
                .overlay(Circle().strokeBorder(Color(argb: 0x24FFFFFF), lineWidth: 1))
                .shadow(color: .black.opacity(0.45), radius: g.x(6))
        }.buttonStyle(PressDim())
    }
}

private struct DishCard: View {
    let d: Dish
    let center: Bool
    let cw: CGFloat, ch: CGFloat
    let wide: Bool
    let onMedia: () -> Void
    @Environment(\.geo) private var g
    @ObservedObject private var th = Th.shared
    @ObservedObject private var lang = LangStore.shared
    @ObservedObject private var rv = Reviews.shared
    var body: some View {
        let p = th.p, l = lang.lang
        let pad = g.x(wide ? 14 : (g.phone ? 11 : 14))
        let r = g.x(g.phone ? 24 : 28)
        let shape = RoundedRectangle(cornerRadius: r, style: .continuous)
        Group {
            if wide {
                HStack(alignment: .top, spacing: g.x(10)) {
                    media.frame(width: g.x(ch - 28), height: g.x(ch - 28))
                    VStack(alignment: .leading, spacing: g.x(4)) {
                        Text(d.name(l).uppercased()).font(.name(g.x(19), .extrabold, mono: p.mono)).foregroundColor(p.text).lineLimit(2)
                        Text(fmtL(d.price, l)).font(p.mono ? .mono(g.x(18), .heavy) : .manr(g.x(18), .extrabold)).foregroundColor(p.price).lineLimit(1)
                        Text(d.desc(l)).font(.manr(g.x(13.5))).foregroundColor(p.desc).lineLimit(4).padding(.top, g.x(2))
                        Spacer(minLength: 0)
                        HStack { MoreBtn(d: d) { if center { Sfx.play("dish") }; onMedia() }; Spacer(minLength: 4); StepView(d: d) }
                    }.padding(.top, g.x(6))
                }
            } else {
                VStack(spacing: g.x(g.phone ? 8 : 10)) {
                    media.frame(height: g.x(cw) - 2 * pad)
                    HStack(spacing: g.x(12)) {
                        Text(d.name(l).uppercased()).font(.name(g.x(g.phone ? 19 : (g.portrait ? 24 : 22)), .extrabold, mono: p.mono)).foregroundColor(p.text).lineLimit(1).minimumScaleFactor(0.72)
                        Spacer(minLength: 0)
                        Text(fmtL(d.price, l)).font(p.mono ? .mono(g.x(g.phone ? 17 : 20), .heavy) : .manr(g.x(g.phone ? 17 : 20), .extrabold)).foregroundColor(p.price).lineLimit(1).fixedSize()
                    }
                    .frame(minHeight: g.x(30)).padding(.horizontal, g.x(6))
                    Text(d.desc(l)).font(.manr(g.x(g.phone ? 13.5 : 14))).foregroundColor(p.desc).lineLimit(g.phone ? 3 : 2).lineSpacing(g.x(5))
                        .frame(maxWidth: .infinity, minHeight: g.x(g.phone ? 60 : 42), maxHeight: g.x(g.phone ? 60 : 42), alignment: .topLeading).padding(.horizontal, g.x(6))
                    HStack { MoreBtn(d: d) { if center { Sfx.play("dish") }; onMedia() }; Spacer(minLength: 4); StepView(d: d) }
                        .frame(height: g.x(g.phone ? 42 : 44)).padding(.horizontal, g.x(4))
                }
            }
        }
        .padding(pad)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .background(shape.fill(LinearGradient(colors: [p.cardTop, p.cardBot], startPoint: .top, endPoint: .bottom)))
        .overlay(shape.strokeBorder(center ? p.cardLineOn : p.cardLine, lineWidth: p.id == "classic" ? 1 : (p.id == "yangiyil" ? 2 : 1.5)))
        .overlay(alignment: .topLeading) { if p.id == "yangiyil" && center { Bow().frame(width: g.x(80), height: g.x(70)).offset(x: -g.x(22), y: -g.x(30)).allowsHitTesting(false) } }
        .shadow(color: center && !Repo.shared.tabletMode ? p.glow.opacity(0.22) : .clear, radius: g.x(20))
    }

    private var media: some View {
        let p = th.p, l = lang.lang
        let bp = g.x(wide ? 8 : 14)
        return Button(action: onMedia) {
            ZStack {
                RadialGradient(colors: [p.media1, p.media2], center: .center, startRadius: 0, endRadius: g.x(cw) * 0.6)
                if !d.imgId.isEmpty { RemoteImage(url: Repo.shared.media(d.imgId)) }
            }
            .overlay(alignment: .topLeading) {
                if !wide, let c = Repo.shared.settings.cats.first(where: { $0.id == d.cat }) {
                    BadgeView(text: (p.mono ? "✈ " : "") + (c.subs.first { $0.id == d.sub }?.name(l) ?? c.name(l)).uppercased(), gold: true).padding(g.x(14))
                }
            }
            .overlay(alignment: .topTrailing) { if center && !d.videoId.isEmpty { BadgeView(text: "VIDEO", dot: true).padding(bp) } }
            .overlay(alignment: .bottomLeading) { if let s = rv.sums[d.id], s.cnt > 0 { RatingBadge(s: s).padding(bp) } }
            .clipShape(RoundedRectangle(cornerRadius: g.x(g.phone ? 17 : 20), style: .continuous))
        }
        .buttonStyle(PlainTap())
    }
}

struct BadgeView: View {
    let text: String
    var gold = false
    var dot = false
    @Environment(\.geo) private var g
    @ObservedObject private var th = Th.shared
    var body: some View {
        let p = th.p
        HStack(spacing: g.x(6)) {
            if dot { Circle().fill(Color(argb: 0xFFE5484D)).frame(width: g.x(7), height: g.x(7)) }
            Text(text).font(.manr(g.x(11), .bold)).tracking(g.x(0.9)).foregroundColor(gold ? p.gold : p.text).lineLimit(1)
        }
        .padding(.horizontal, g.x(12)).frame(height: g.x(26))
        .background(RoundedRectangle(cornerRadius: g.x(p.mono ? 7 : 13)).fill(p.badgeBg))
    }
}

struct RatingBadge: View {
    let s: Reviews.Sum
    @Environment(\.geo) private var g
    @ObservedObject private var th = Th.shared
    var body: some View {
        let p = th.p
        HStack(spacing: g.x(5)) {
            Image(systemName: "star.fill").font(.system(size: g.x(11))).foregroundColor(p.gold)
            Text(String(format: "%.1f", s.avg)).font(.manr(g.x(11), .bold)).foregroundColor(p.text)
            Text("(\(s.cnt))").font(.manr(g.x(11), .semibold)).foregroundColor(p.muted)
        }
        .padding(.horizontal, g.x(12)).frame(height: g.x(26))
        .background(RoundedRectangle(cornerRadius: g.x(p.mono ? 7 : 13)).fill(p.badgeBg))
    }
}

private struct MoreBtn: View {
    let d: Dish
    let action: () -> Void
    @Environment(\.geo) private var g
    @ObservedObject private var th = Th.shared
    @ObservedObject private var lang = LangStore.shared
    var body: some View {
        let p = th.p, kc = d.kcal > 0, xmas = p.id == "yangiyil"
        Button(action: action) {
            HStack(spacing: g.x(7)) {
                Image(systemName: kc ? "flame" : "info.circle").font(.system(size: g.x(kc ? 12 : 15), weight: .semibold)).foregroundColor(xmas ? Color(argb: 0xFFFF6B74) : (kc ? p.gold : p.text))
                Text(kc ? (d.kcalEst ? "≈ " : "") + num(Int64(d.kcal)) + " " + L.tr(lang.lang, "kcal") : L.tr(lang.lang, "more"))
                    .font(.manr(g.x(13), .bold)).foregroundColor(xmas ? p.text : .white).lineLimit(1)
            }
            .padding(.horizontal, g.x(16)).frame(height: g.x(g.phone ? 42 : 44))
            .background(Capsule().fill(xmas ? Color(argb: 0xB3082016) : Color(argb: 0xFF23252B)))
            .overlay(Capsule().strokeBorder(xmas ? Color(argb: 0x59F6E9D0) : (kc ? p.gold.opacity(0.45) : Color(argb: 0x29FFFFFF)), lineWidth: 1))
        }
        .buttonStyle(PressDim())
    }
}

/* "+ Savatchaga qo'shish" or the − n + stepper */
struct StepView: View {
    let d: Dish
    var big = false
    @Environment(\.geo) private var g
    @ObservedObject private var th = Th.shared
    @ObservedObject private var cart = Cart.shared
    @ObservedObject private var lang = LangStore.shared
    var body: some View {
        let p = th.p
        let q = cart.qty(d.id)
        if q == 0 {
            let h: CGFloat = big ? 54 : (g.phone ? 42 : 44)
            Button { cart.change(d, 1) } label: {
                HStack(spacing: g.x(8)) {
                    Image(systemName: "plus").font(.system(size: g.x(13), weight: .bold)).foregroundColor(p.addText)
                    Text(L.tr(lang.lang, UIScreen.main.bounds.width < 360 && !big ? "addS" : "add")).font(.manr(g.x(big ? 16 : (g.phone ? 13 : 14)), .extrabold)).foregroundColor(p.addText).lineLimit(1).minimumScaleFactor(0.7).allowsTightening(true)
                }
                .padding(.horizontal, g.x(big ? 26 : (g.phone ? 16 : 20))).frame(height: g.x(h))
                .background(Capsule().fill(LinearGradient(colors: [p.addTop, p.addBot], startPoint: .top, endPoint: .bottom)))
            }
            .buttonStyle(PressDim())
            .accessibilityIdentifier("add_\(d.id)")
        } else {
            StepperView(q: q, btn: 38, onMinus: { cart.change(d, -1) }, onPlus: { cart.change(d, 1) })
        }
    }
}

struct StepperView: View {
    let q: Int
    let btn: CGFloat
    let onMinus: () -> Void
    let onPlus: () -> Void
    @Environment(\.geo) private var g
    @ObservedObject private var th = Th.shared
    var body: some View {
        let p = th.p
        HStack(spacing: g.x(6)) {
            Button(action: onMinus) {
                Image(systemName: "minus").font(.system(size: g.x(13), weight: .bold)).foregroundColor(p.text)
                    .frame(width: g.x(btn), height: g.x(btn)).background(Circle().fill(Color(argb: 0xFF3A3C44)))
            }.buttonStyle(PressDim())
            Text("\(q)").font(.manr(g.x(16), .extrabold)).foregroundColor(p.text).frame(minWidth: g.x(28))
            Button(action: onPlus) {
                Image(systemName: "plus").font(.system(size: g.x(13), weight: .bold)).foregroundColor(p.dark)
                    .frame(width: g.x(btn), height: g.x(btn)).background(Circle().fill(p.gold))
            }.buttonStyle(PressDim())
        }
        .padding(g.x(3))
        .background(Capsule().fill(p.cardTop))
        .overlay(Capsule().strokeBorder(p.line, lineWidth: 1))
    }
}

private struct Dots: View {
    let count: Int
    let cur: Int
    let onPick: (Int) -> Void
    @Environment(\.geo) private var g
    @ObservedObject private var th = Th.shared
    var body: some View {
        HStack(spacing: g.x(2)) {
            ForEach(0..<count, id: \.self) { i in
                let on = i == cur
                Button { onPick(i) } label: {
                    Capsule().fill(on ? (th.p.id == "yangiyil" ? Color(argb: 0xFFE8414C) : th.p.gold) : Color(argb: 0x3DFFFFFF))
                        .frame(width: g.x(on ? (g.phone ? 20 : 24) : (g.phone ? 7 : 8)), height: g.x(g.phone ? 7 : 8))
                        .padding(.horizontal, g.x(g.phone ? 3 : 4)).frame(height: g.x(28))
                }.buttonStyle(PlainTap())
            }
        }
        .frame(height: g.x(40))
        .animation(.easeOut(duration: 0.5), value: cur)
    }
}

private struct AiFab: View {
    let action: () -> Void
    @Environment(\.geo) private var g
    @ObservedObject private var th = Th.shared
    @State private var ring = false
    var body: some View {
        let sz: CGFloat = g.phone ? 48 : 54
        let xmas = th.p.id == "yangiyil"
        Button(action: action) {
            ZStack {
                Circle().strokeBorder(Color(argb: 0x29FFC94D), lineWidth: g.x(4)).frame(width: g.x(sz + 10), height: g.x(sz + 10))
                    .scaleEffect(ring ? 1.13 : 1).opacity(ring ? 0.35 : 1)
                VStack(spacing: 0) {
                    Image(systemName: "sparkles").font(.system(size: g.x(19), weight: .bold))
                    Text("AI").font(.manr(g.x(10), .extrabold)).tracking(g.x(0.8))
                }
                .foregroundColor(xmas ? Color(argb: 0xFFFFF6E6) : C.wDark)
                .frame(width: g.x(sz), height: g.x(sz))
                .background(Circle().fill(xmas
                    ? RadialGradient(colors: [Color(argb: 0xFFFF7A80), Color(argb: 0xFFC8202F), Color(argb: 0xFF8E1019)], center: UnitPoint(x: 0.35, y: 0.3), startRadius: 0, endRadius: g.x(sz * 0.7))
                    : RadialGradient(stops: [.init(color: Color(argb: 0xFFFFF1C2), location: 0), .init(color: Color(argb: 0xFFFFC94D), location: 0.55), .init(color: Color(argb: 0xFFD99A22), location: 1)], center: UnitPoint(x: 0.35, y: 0.3), startRadius: 0, endRadius: g.x(sz * 0.7))))
                .overlay(Circle().strokeBorder(Color(argb: 0x8CFFD678), lineWidth: 1))
                .shadow(color: .black.opacity(0.45), radius: g.x(7))
            }
        }
        .buttonStyle(PressDim())
        .accessibilityIdentifier("ai")
        .onAppear { withAnimation(.easeInOut(duration: 1.6).repeatForever(autoreverses: true)) { ring = true } }
    }
}

private struct Langs: View {
    @Environment(\.geo) private var g
    @ObservedObject private var th = Th.shared
    @ObservedObject private var lang = LangStore.shared
    var body: some View {
        let p = th.p
        HStack(spacing: g.x(2)) {
            ForEach(["uz", "ru", "en"], id: \.self) { code in
                let on = lang.lang == code
                Button { lang.set(code) } label: {
                    Text(code.uppercased()).font(.manr(g.x(g.phone ? 11 : 12), .extrabold)).tracking(g.x(0.5))
                        .foregroundColor(on ? p.onText : p.tabText)
                        .padding(.horizontal, g.x(8)).frame(minWidth: g.x(g.phone ? 36 : 42)).frame(height: g.x(g.phone ? 32 : 36))
                        .background(Capsule().fill(on ? AnyShapeStyle(LinearGradient(colors: [p.onTop, p.onBot], startPoint: .top, endPoint: .bottom)) : AnyShapeStyle(Color.clear)))
                }
                .buttonStyle(PlainTap())
                .accessibilityIdentifier("lang_\(code)")
            }
        }
        .padding(g.x(3))
        .background(Capsule().fill(p.chip.opacity(p.id == "classic" ? 0.92 : 1)))
        .overlay(Capsule().strokeBorder(p.chipLine, lineWidth: 1))
        .shadow(color: .black.opacity(0.45), radius: g.x(6))
    }
}

private struct MenuToast: View {
    let text: String
    @Environment(\.geo) private var g
    @ObservedObject private var th = Th.shared
    var body: some View {
        HStack(spacing: g.x(10)) {
            Image(systemName: "checkmark").font(.system(size: g.x(16), weight: .bold)).foregroundColor(th.p.dark)
            Text(text).font(.manr(g.x(14), .bold)).foregroundColor(th.p.dark).lineLimit(2)
        }
        .padding(.horizontal, g.x(18)).padding(.vertical, g.x(8))
        .frame(minWidth: g.x(260), maxWidth: g.x(360), minHeight: g.x(48))
        .background(RoundedRectangle(cornerRadius: g.x(24)).fill(th.p.text))
        .shadow(color: .black.opacity(0.5), radius: g.x(10))
    }
}

/* New Year theme: the snow cap on cards and buttons, and the ribbon bow (web html.th-yangiyil) */
struct SnowCap: View {
    var body: some View {
        GeometryReader { gp in
            let w = gp.size.width, h = gp.size.height
            let sx = w / 400, sy = h / 40
            Path { p in
                func pt(_ x: CGFloat, _ y: CGFloat) -> CGPoint { CGPoint(x: x * sx, y: y * sy) }
                p.move(to: pt(0, 16))
                p.addCurve(to: pt(66, 9), control1: pt(18, 2), control2: pt(46, 4))
                p.addCurve(to: pt(140, 8), control1: pt(92, 0), control2: pt(118, 2))
                p.addCurve(to: pt(212, 7), control1: pt(164, 0), control2: pt(190, 3))
                p.addCurve(to: pt(284, 8), control1: pt(236, 0), control2: pt(262, 2))
                p.addCurve(to: pt(354, 7), control1: pt(308, 0), control2: pt(334, 3))
                p.addCurve(to: pt(400, 12), control1: pt(374, 2), control2: pt(392, 5))
                p.addLine(to: pt(400, 24))
                p.addCurve(to: pt(372, 26), control1: pt(392, 30), control2: pt(380, 34))
                p.addCurve(to: pt(313, 27), control1: pt(352, 26), control2: pt(322, 40))
                p.addCurve(to: pt(252, 24), control1: pt(300, 28), control2: pt(272, 27))
                p.addCurve(to: pt(187, 26), control1: pt(232, 28), control2: pt(196, 36))
                p.addCurve(to: pt(104, 26), control1: pt(170, 28), control2: pt(114, 38))
                p.addCurve(to: pt(27, 25), control1: pt(90, 28), control2: pt(36, 32))
                p.addCurve(to: pt(0, 22), control1: pt(16, 27), control2: pt(6, 26))
                p.closeSubpath()
            }
            .fill(LinearGradient(colors: [.white, Color(argb: 0xFFDDE9F7)], startPoint: .top, endPoint: .bottom))
            .shadow(color: .black.opacity(0.28), radius: 2, y: 3)
        }
    }
}

struct Bow: View {
    var body: some View {
        GeometryReader { gp in
            let k = min(gp.size.width / 120, gp.size.height / 104)
            let red = LinearGradient(colors: [Color(argb: 0xFFF24B58), Color(argb: 0xFFA3101B)], startPoint: .top, endPoint: .bottom)
            ZStack {
                Path { p in p.move(to: CGPoint(x: 58 * k, y: 52 * k)); p.addLine(to: CGPoint(x: 36 * k, y: 96 * k)); p.addLine(to: CGPoint(x: 48 * k, y: 93 * k)); p.addLine(to: CGPoint(x: 54 * k, y: 104 * k)); p.addLine(to: CGPoint(x: 63 * k, y: 58 * k)); p.closeSubpath() }.fill(red)
                Path { p in p.move(to: CGPoint(x: 62 * k, y: 52 * k)); p.addLine(to: CGPoint(x: 84 * k, y: 96 * k)); p.addLine(to: CGPoint(x: 72 * k, y: 93 * k)); p.addLine(to: CGPoint(x: 66 * k, y: 104 * k)); p.addLine(to: CGPoint(x: 57 * k, y: 58 * k)); p.closeSubpath() }.fill(red)
                Path { p in p.move(to: CGPoint(x: 60 * k, y: 50 * k)); p.addCurve(to: CGPoint(x: 8 * k, y: 42 * k), control1: CGPoint(x: 40 * k, y: 18 * k), control2: CGPoint(x: 6 * k, y: 20 * k)); p.addCurve(to: CGPoint(x: 60 * k, y: 54 * k), control1: CGPoint(x: 10 * k, y: 64 * k), control2: CGPoint(x: 44 * k, y: 64 * k)); p.closeSubpath() }.fill(red)
                Path { p in p.move(to: CGPoint(x: 60 * k, y: 50 * k)); p.addCurve(to: CGPoint(x: 112 * k, y: 42 * k), control1: CGPoint(x: 80 * k, y: 18 * k), control2: CGPoint(x: 114 * k, y: 20 * k)); p.addCurve(to: CGPoint(x: 60 * k, y: 54 * k), control1: CGPoint(x: 110 * k, y: 64 * k), control2: CGPoint(x: 76 * k, y: 64 * k)); p.closeSubpath() }.fill(red)
                Ellipse().fill(Color(argb: 0xFFC8202F)).frame(width: 22 * k, height: 20 * k).position(x: 60 * k, y: 52 * k)
                Circle().fill(Color(argb: 0xFFF3C55B)).frame(width: 15 * k, height: 15 * k).position(x: 60 * k, y: 70 * k)
            }
            .shadow(color: .black.opacity(0.35), radius: 4, y: 4)
        }
    }
}
