import SwiftUI

/* ======= dish detail: big photo/video with arrows to the neighbouring dishes, facts, add button and reviews (ui/Detail.kt) ======= */
struct DishDetail: View {
    let dishes: [Dish]
    let index: Int
    let settings: Settings
    let sharedDevice: Bool
    let onClose: () -> Void
    let onStep: (Int) -> Void
    var bottomInset: CGFloat = 0           // room for the floating tab bar, which stays visible
    @Environment(\.geo) private var g
    @ObservedObject private var th = Th.shared
    @ObservedObject private var lang = LangStore.shared
    @StateObject private var lp = LoopPlayer()
    @State private var sound = false
    @State private var dragX: CGFloat = 0      // the page follows the finger when swiping to the next dish
    @State private var lock = 0                // 0 undecided, 1 sideways swipe, -1 vertical scroll
    @State private var busy = false
    private var W: CGFloat { UIScreen.main.bounds.width }

    var body: some View {
        let n = dishes.count
        let d = dishes[((index % n) + n) % n]
        let p = th.p
        let pad = g.x(g.phone ? 16 : (g.portrait ? 26 : 30))
        ZStack(alignment: .topTrailing) {
            /* solid: nothing of the menu shows through. New Year: the same winter sky as the menu, dimmed a little so the text reads */
            ZStack { Color.black; if p.id == "yangiyil" { ThemeBackdrop(moving: true); Color.black.opacity(0.30) } else { p.detailBg } }.ignoresSafeArea()
            /* as on the web: a square photo / video, and under it (beside it on a wide screen) the details in a glass card that scrolls */
            Group {
                if !g.portrait {
                    HStack(alignment: .top, spacing: g.x(18)) {
                        media(d).aspectRatio(1, contentMode: .fit).frame(maxHeight: .infinity, alignment: .top)
                        infoCard(d).frame(maxWidth: .infinity)
                    }
                } else {
                    VStack(spacing: g.x(g.phone ? 14 : 20)) {
                        media(d).aspectRatio(1, contentMode: .fit).frame(maxWidth: .infinity)
                        infoCard(d)
                    }
                }
            }
            .padding(.bottom, bottomInset)
            .padding(.horizontal, g.phone || g.portrait ? pad : g.x(34)).padding(.vertical, pad)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .id(d.id)                                  // a fresh page per dish: scrolled to the top, no text blending into the next
            .offset(x: dragX)
            .opacity(1 - Double(min(0.45, abs(dragX) / max(W, 1) * 0.6)))
            Button(action: close) {
                Image(systemName: "xmark").font(.system(size: g.x(15), weight: .bold)).foregroundColor(p.text)
                    .frame(width: g.x(48), height: g.x(48)).background(Circle().fill(p.chip)).overlay(Circle().strokeBorder(p.line, lineWidth: 1))
            }
            .buttonStyle(PressDim())
            .padding(.top, g.x(g.phone ? 8 : (g.portrait ? 12 : 8)) + pad).padding(.trailing, g.x(g.phone ? 8 : (g.portrait ? 14 : 8)) + pad)
        }
        /* swipe left / right anywhere to go to the next / previous dish */
        .simultaneousGesture(DragGesture(minimumDistance: 12)
            .onChanged { v in
                if busy || dishes.count < 2 { return }
                if lock == 0 { lock = abs(v.translation.width) > abs(v.translation.height) * 1.2 ? 1 : -1 }
                if lock == 1 { var t = Transaction(); t.disablesAnimations = true; withTransaction(t) { dragX = v.translation.width } }
            }
            .onEnded { v in
                let wasSide = lock == 1
                lock = 0
                guard wasSide, !busy else { return }
                let dx = v.translation.width, pdx = v.predictedEndTranslation.width
                if abs(dx) > W * 0.22 || abs(pdx) > W * 0.5 { slide(dx < 0 ? 1 : -1) }
                else { withAnimation(.spring(response: 0.3, dampingFraction: 0.85)) { dragX = 0 } }
            })
        .task(id: d.id) {
            lp.stop(); sound = false
            guard !d.videoId.isEmpty, let u = Repo.shared.media(d.videoId, video: true) else { return }
            try? await Task.sleep(nanoseconds: 250_000_000)
            if Task.isCancelled { return }
            lp.play(u)
        }
        .onChange(of: sound) { s in lp.muted = !s }
        .onDisappear { lp.stop() }
    }

    private func close() { lp.stop(); onClose() }

    private func infoCard(_ d: Dish) -> some View {
        let p = th.p
        let shape = RoundedRectangle(cornerRadius: g.x(20), style: .continuous)
        return ScrollView(showsIndicators: false) {
            VStack(alignment: .leading, spacing: g.x(12)) {
                if p.id == "boarding" {
                    Text("UNO AIRWAYS · BOARDING PASS · GATE F-30").font(.mono(g.x(10.5), .bold)).tracking(g.x(1.2))
                        .foregroundColor(.white.opacity(0.6)).lineLimit(1)
                        .padding(.bottom, g.x(10))
                        .overlay(alignment: .bottom) {
                            Line().stroke(Color.white.opacity(0.35), style: StrokeStyle(lineWidth: 1.5, dash: [5, 4])).frame(height: 1.5)
                        }
                }
                DetailInfo(d: d, settings: settings, shared: sharedDevice)
            }
            .padding(.horizontal, g.x(20)).padding(.top, g.x(20)).padding(.bottom, g.x(18))
        }
        .background(
            shape.fill(Color(argb: 0x4D0C183A))
                .overlay(shape.fill(LinearGradient(stops: [.init(color: .white.opacity(0.16), location: 0), .init(color: .white.opacity(0.04), location: 0.4), .init(color: .white.opacity(0.09), location: 1)],
                                                   startPoint: .topLeading, endPoint: .bottomTrailing)))
        )
        .overlay(shape.strokeBorder(Color.white.opacity(0.35), lineWidth: 1))
        .clipShape(shape)
        .shadow(color: .black.opacity(0.4), radius: g.x(20), y: g.x(12))
    }

    /* the page leaves to one side and the next dish comes in from the other */
    private func slide(_ dir: Int) {
        guard !busy, dishes.count > 1 else { return }
        busy = true
        withAnimation(.easeIn(duration: 0.16)) { dragX = -CGFloat(dir) * W }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.17) {
            var t = Transaction(); t.disablesAnimations = true
            withTransaction(t) { lp.stop(); sound = false; onStep(dir); dragX = CGFloat(dir) * W * 0.6 }
            DispatchQueue.main.async {
                withAnimation(.spring(response: 0.34, dampingFraction: 0.88)) { dragX = 0 }
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.2) { busy = false }
            }
        }
    }

    private func media(_ d: Dish) -> some View {
        let p = th.p
        let shown = lp.url != nil && lp.shownFor == lp.url
        return ZStack {
            RadialGradient(stops: [.init(color: Color(argb: 0xFF4A311A), location: 0), .init(color: Color(argb: 0xFF1B130D), location: 0.55), .init(color: Color(argb: 0xFF0B0908), location: 0.85)],
                           center: .center, startRadius: 0, endRadius: g.x(420))
            if !d.imgId.isEmpty { RemoteImage(url: Repo.shared.media(d.imgId)) }
            if !d.videoId.isEmpty { VideoSurface(lp: lp).opacity(shown ? 1 : 0).animation(shown ? .easeIn(duration: 0.6) : nil, value: shown) }
        }
        .overlay(alignment: .leading) { if dishes.count > 1 { ArrowBtn(left: true, size: g.phone ? 38 : 48) { slide(-1) }.padding(.leading, g.x(16)) } }
        .overlay(alignment: .trailing) { if dishes.count > 1 { ArrowBtn(left: false, size: g.phone ? 38 : 48) { slide(1) }.padding(.trailing, g.x(16)) } }
        .overlay(alignment: .bottomLeading) {
            if !d.videoId.isEmpty && !Repo.shared.videoSilent(d.videoId) && shown {
                Button { sound.toggle() } label: {
                    HStack(spacing: g.x(8)) {
                        Image(systemName: sound ? "speaker.wave.2.fill" : "speaker.slash.fill").font(.system(size: g.x(15)))
                        Text(L.tr(lang.lang, "sound")).font(.manr(g.x(13), .bold))
                    }
                    .foregroundColor(sound ? p.dark : p.text)
                    .padding(.horizontal, g.x(14)).frame(height: g.x(40))
                    .background(Capsule().fill(sound ? p.gold : Color(argb: 0xB30E0F12)))
                    .overlay(Capsule().strokeBorder(sound ? p.gold : Color(argb: 0x33FFFFFF), lineWidth: 1))
                }
                .buttonStyle(PressDim()).padding(g.x(18))
            }
        }
        .clipShape(RoundedRectangle(cornerRadius: g.x(20), style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: g.x(20), style: .continuous).strokeBorder(p.id == "classic" ? p.gold.opacity(0.4) : Color.white.opacity(0.4), lineWidth: 1))
        .shadow(color: .black.opacity(Repo.shared.tabletMode ? 0 : 0.5), radius: g.x(24), y: g.x(16))
    }
}

private struct DetailInfo: View {
    let d: Dish
    let settings: Settings
    let shared: Bool
    @Environment(\.geo) private var g
    @ObservedObject private var th = Th.shared
    @ObservedObject private var lang = LangStore.shared
    var body: some View {
        let p = th.p, l = lang.lang
        VStack(alignment: .leading, spacing: g.x(14)) {
            if let c = settings.cats.first(where: { $0.id == d.cat }) {
                Text(c.name(l).uppercased()).font(.manr(g.x(12), .extrabold)).tracking(g.x(1.7)).foregroundColor(p.gold)
            }
            Text(d.name(l).uppercased()).font(.mont(g.x(g.phone ? 26 : (g.portrait ? 30 : 34)), .extrabold)).foregroundColor(p.text).fixedSize(horizontal: false, vertical: true)
            Text(fmtL(d.price, l)).font(p.mono ? .mono(g.x(28), .heavy) : .manr(g.x(28), .extrabold)).foregroundColor(p.price)
            if !d.desc(l).blank { Text(d.desc(l)).font(.manr(g.x(16))).foregroundColor(Color(argb: 0xFFD6D0C6)).lineSpacing(g.x(8)).fixedSize(horizontal: false, vertical: true) }
            if !d.ingr(l).blank {
                VStack(alignment: .leading, spacing: 0) {
                    SmallCap(text: L.tr(l, "ingr"))
                    Text(d.ingr(l)).font(.manr(g.x(14))).foregroundColor(Color(argb: 0xFFE6E0D6)).lineSpacing(g.x(7)).fixedSize(horizontal: false, vertical: true)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, g.x(16)).padding(.vertical, g.x(14))
                .background(RoundedRectangle(cornerRadius: g.x(16)).fill(p.chip))
                .overlay(RoundedRectangle(cornerRadius: g.x(16)).strokeBorder(p.line, lineWidth: 1))
            }
            facts(l)
            StepView(d: d, big: true).padding(.top, g.x(4))
            ReviewsSection(d: d, shared: shared)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    @ViewBuilder private func facts(_ l: String) -> some View {
        let mac = [("prot", d.prot), ("fat", d.fat), ("carb", d.carb)].filter { $0.1 > 0 }
        let cols = [GridItem(.adaptive(minimum: g.x(130)), spacing: g.x(10), alignment: .leading)]
        LazyVGrid(columns: cols, alignment: .leading, spacing: g.x(10)) {
            if d.kcal > 0 { Fact(label: L.tr(l, "cal") + (d.kcalEst ? " · " + L.tr(l, "approx") : ""), value: (d.kcalEst ? "≈ " : "") + num(Int64(d.kcal)) + " " + L.tr(l, "kcal"), gold: true) }
            if !d.weight.blank { Fact(label: L.tr(l, "weight"), value: d.weight) }
            if d.time > 0 { Fact(label: L.tr(l, "time"), value: "\(d.time) " + L.tr(l, "min")) }
        }
        if !mac.isEmpty {
            HStack(spacing: g.x(18)) {
                ForEach(mac, id: \.0) { m in
                    VStack(alignment: .leading, spacing: 0) {
                        SmallCap(text: L.tr(l, m.0), bottom: 4)
                        Text("\(m.1) " + L.tr(l, "g")).font(.manr(g.x(17), .bold)).foregroundColor(th.p.text)
                    }
                }
            }
            .padding(.horizontal, g.x(16)).padding(.vertical, g.x(12))
            .background(RoundedRectangle(cornerRadius: g.x(14)).fill(th.p.chip))
            .overlay(RoundedRectangle(cornerRadius: g.x(14)).strokeBorder(th.p.line, lineWidth: 1))
        }
    }
}

private struct SmallCap: View {
    let text: String
    var bottom: CGFloat = 6
    @Environment(\.geo) private var g
    @ObservedObject private var th = Th.shared
    var body: some View { Text(text.uppercased()).font(.manr(g.x(11), .extrabold)).tracking(g.x(1.1)).foregroundColor(th.p.muted).padding(.bottom, g.x(bottom)) }
}

private struct Fact: View {
    let label: String
    let value: String
    var gold = false
    @Environment(\.geo) private var g
    @ObservedObject private var th = Th.shared
    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            SmallCap(text: label)
            Text(value).font(.manr(g.x(17), .bold)).foregroundColor(gold ? th.p.gold : th.p.text)
        }
        .frame(minWidth: g.x(130), alignment: .leading)
        .padding(.horizontal, g.x(16)).padding(.vertical, g.x(12))
        .background(RoundedRectangle(cornerRadius: g.x(14)).fill(th.p.chip))
        .overlay(RoundedRectangle(cornerRadius: g.x(14)).strokeBorder(gold ? th.p.gold.opacity(0.45) : th.p.line, lineWidth: 1))
    }
}

/* ---- ratings and reviews (rvSectionHTML) ---- */
private struct ReviewsSection: View {
    let d: Dish
    let shared: Bool
    @Environment(\.geo) private var g
    @ObservedObject private var th = Th.shared
    @ObservedObject private var lang = LangStore.shared
    @ObservedObject private var rv = Reviews.shared
    @State private var pick = 0
    @State private var name = ""
    @State private var text = ""
    @State private var msg: (String, Bool)? = nil
    @State private var busy = false
    @State private var menu: Int64? = nil
    @State private var blocked = Prefs.rvBlocked
    @State private var reported = Prefs.rvReported
    @State private var filledFor = ""

    var body: some View {
        let p = th.p, l = lang.lang
        let sum = rv.sums[d.id]
        let list = rv.lists[d.id]
        let mine = list?.mine
        let stars = pick > 0 ? pick : (mine?.stars ?? 0)
        VStack(alignment: .leading, spacing: g.x(12)) {
            Rectangle().fill(p.line).frame(height: 1).padding(.top, g.x(4))
            VStack(alignment: .leading, spacing: g.x(6)) {
                SmallCap(text: L.tr(l, "rvTitle"), bottom: 0)
                if let s = sum, s.cnt > 0 {
                    HStack(spacing: g.x(10)) {
                        Text(String(format: "%.1f", s.avg)).font(.manr(g.x(30), .extrabold)).foregroundColor(p.text)
                        StarsView(v: s.avg, size: 17)
                        Text("\(s.cnt) " + L.tr(l, "rvCount")).font(.manr(g.x(13))).foregroundColor(p.muted)
                    }
                } else { Text(L.tr(l, "rvNone")).font(.manr(g.x(14))).foregroundColor(p.muted) }
            }
            HStack {
                SmallCap(text: L.tr(l, mine != nil ? "rvMine" : "rvRate"), bottom: 0)
                Spacer()
                HStack(spacing: g.x(6)) {
                    ForEach(1...5, id: \.self) { i in
                        let on = i <= stars
                        Button { Sfx.play("select"); pick = i } label: {
                            Image(systemName: "star.fill").font(.system(size: g.x(20))).foregroundColor(on ? p.gold : Color(argb: 0x38FFFFFF))
                                .frame(width: g.x(42), height: g.x(42))
                                .background(RoundedRectangle(cornerRadius: g.x(13)).fill(on ? p.gold.opacity(0.12) : Color(argb: 0x0AFFFFFF)))
                                .overlay(RoundedRectangle(cornerRadius: g.x(13)).strokeBorder(on ? p.gold.opacity(0.55) : p.line, lineWidth: 1))
                        }.buttonStyle(PlainTap())
                    }
                }
            }
            if stars > 0 {
                VStack(spacing: g.x(8)) {
                    RvInput(text: $name, ph: L.tr(l, "rvName"), lines: 1, maxLen: 40)
                    RvInput(text: $text, ph: L.tr(l, "rvText"), lines: 3, maxLen: 500)
                    HStack {
                        Spacer()
                        Button {
                            busy = true
                            Task { @MainActor in
                                let e = await rv.send(d.id, stars: stars, name: name, text: text, lang: l, tablet: shared)
                                busy = false
                                if e.isEmpty { pick = 0; msg = (L.tr(l, "rvThanks"), false); await rv.load(d.id, tablet: shared) } else { msg = (L.tr(l, e), true) }
                            }
                        } label: {
                            Text(L.tr(l, mine != nil ? "rvUpd" : "rvSend")).font(.manr(g.x(14), .extrabold)).foregroundColor(p.dark)
                                .padding(.horizontal, g.x(22)).frame(height: g.x(44)).background(Capsule().fill(p.gold.opacity(busy ? 0.55 : 1)))
                        }.buttonStyle(PressDim()).disabled(busy)
                    }
                }
            }
            if let m = msg { Text(m.0).font(.manr(g.x(13))).foregroundColor(m.1 ? Color(argb: 0xFFFF8F8F) : p.gold2) }
            if list == nil { Text(L.tr(l, "rvLoading")).font(.manr(g.x(13))).foregroundColor(p.muted) }
            else if let list = list {
                let items = (mine.flatMap { $0.comment.blank ? nil : [$0] } ?? []) + list.items.filter { !blocked.contains($0.author) && !reported.contains(String($0.id)) }
                ForEach(items) { r in reviewRow(r, l) }
                if list.more {
                    HStack {
                        Spacer()
                        Button { Task { await rv.load(d.id, tablet: shared, more: true) } } label: {
                            Text(L.tr(l, "rvMore")).font(.manr(g.x(13), .bold)).foregroundColor(p.text)
                                .padding(.horizontal, g.x(18)).frame(height: g.x(38)).overlay(Capsule().strokeBorder(p.line, lineWidth: 1))
                        }.buttonStyle(PressDim())
                        Spacer()
                    }
                }
            }
        }
        .task(id: d.id) { await rv.load(d.id, tablet: shared) }
        .onAppear { fill(mine: rv.lists[d.id]?.mine) }
        .onChange(of: rv.lists[d.id]?.mine?.id) { _ in fill(mine: rv.lists[d.id]?.mine) }
        .onChange(of: d.id) { _ in pick = 0; msg = nil; filledFor = ""; fill(mine: rv.lists[d.id]?.mine) }
    }

    private func fill(mine: Reviews.Item?) {
        let key = d.id + "|" + String(mine?.id ?? 0)
        if filledFor == key { return }
        filledFor = key
        name = mine?.name ?? (shared ? "" : Prefs.name.or(Prefs.rvName))
        text = mine?.comment ?? ""
    }

    private func reviewRow(_ r: Reviews.Item, _ l: String) -> some View {
        let p = th.p
        return VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: g.x(8)) {
                Text(r.mine ? L.tr(l, "rvMine") : r.name.or(L.tr(l, "rvGuest"))).font(.manr(g.x(14), .bold)).foregroundColor(p.text)
                StarsView(v: Double(r.stars), size: 12)
                Spacer()
                Text(dmy(r.at)).font(.manr(g.x(12))).foregroundColor(p.muted)
                if !r.mine && !shared {
                    Button { menu = menu == r.id ? nil : r.id } label: {
                        Text("⋯").font(.system(size: g.x(16))).foregroundColor(p.muted).frame(width: g.x(30), height: g.x(26))
                            .overlay(RoundedRectangle(cornerRadius: g.x(9)).strokeBorder(p.line, lineWidth: 1))
                    }.buttonStyle(PlainTap())
                }
            }
            if !r.comment.blank { Text(r.comment).font(.manr(g.x(14))).foregroundColor(p.text.opacity(0.9)).lineSpacing(g.x(6)).padding(.top, g.x(6)).fixedSize(horizontal: false, vertical: true) }
            if menu == r.id {
                HStack(spacing: g.x(6)) {
                    RvAct(text: "⚑ " + L.tr(l, "rvReport")) {
                        reported.insert(String(r.id)); Prefs.rvReported = reported; menu = nil
                        Task { await rv.report(r.id) }; msg = (L.tr(l, "rvReported"), false)
                    }
                    if !r.author.blank { RvAct(text: "⛔ " + L.tr(l, "rvBlock")) { blocked.insert(r.author); Prefs.rvBlocked = blocked; menu = nil; msg = (L.tr(l, "rvBlocked"), false) } }
                    RvAct(text: L.tr(l, "rvCancel")) { menu = nil }
                }.padding(.top, g.x(9))
            }
        }
        .padding(.horizontal, g.x(13)).padding(.vertical, g.x(11))
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: g.x(15)).fill(Color(argb: 0x0AFFFFFF)))
        .overlay(RoundedRectangle(cornerRadius: g.x(15)).strokeBorder(r.mine ? p.gold.opacity(0.35) : p.line, lineWidth: 1))
    }
}

struct StarsView: View {
    let v: Double
    let size: CGFloat
    @Environment(\.geo) private var g
    @ObservedObject private var th = Th.shared
    var body: some View {
        let row = HStack(spacing: 0) { ForEach(0..<5, id: \.self) { _ in Image(systemName: "star.fill").font(.system(size: g.x(size) * 0.92)).frame(width: g.x(size), height: g.x(size)) } }
        row.foregroundColor(Color(argb: 0x29FFFFFF))
            .overlay(alignment: .leading) {
                row.foregroundColor(th.p.gold).mask(alignment: .leading) { Rectangle().frame(width: g.x(size) * 5 * CGFloat(min(max(v / 5, 0), 1))) }
            }
    }
}

private struct RvInput: View {
    @Binding var text: String
    let ph: String
    let lines: Int
    let maxLen: Int
    @Environment(\.geo) private var g
    @ObservedObject private var th = Th.shared
    var body: some View {
        let p = th.p
        ZStack(alignment: .topLeading) {
            if text.isEmpty { Text(ph).font(.manr(g.x(16))).foregroundColor(p.muted).padding(.top, lines > 1 ? 8 : 0).padding(.leading, lines > 1 ? 4 : 0) }
            if lines == 1 {
                TextField("", text: $text).font(.manr(g.x(16))).foregroundColor(p.text).accentColor(p.gold)
            } else {
                TextEditor(text: $text).font(.manr(g.x(16))).foregroundColor(p.text).frame(minHeight: g.x(70)).clearEditorBackground()
            }
        }
        .onChange(of: text) { v in if v.count > maxLen { text = String(v.prefix(maxLen)) } }
        .padding(.horizontal, g.x(13)).padding(.vertical, g.x(11))
        .background(RoundedRectangle(cornerRadius: g.x(13)).fill(Color(argb: 0x0DFFFFFF)))
        .overlay(RoundedRectangle(cornerRadius: g.x(13)).strokeBorder(p.line, lineWidth: 1))
    }
}

private struct RvAct: View {
    let text: String
    let action: () -> Void
    @Environment(\.geo) private var g
    @ObservedObject private var th = Th.shared
    var body: some View {
        Button(action: action) {
            Text(text).font(.manr(g.x(13))).foregroundColor(th.p.text).padding(.horizontal, g.x(11)).padding(.vertical, g.x(7))
                .background(RoundedRectangle(cornerRadius: g.x(10)).fill(Color(argb: 0x0FFFFFFF)))
                .overlay(RoundedRectangle(cornerRadius: g.x(10)).strokeBorder(th.p.line, lineWidth: 1))
        }.buttonStyle(PressDim())
    }
}

extension View {
    /* TextEditor draws a white box by default on iOS 15: make it transparent */
    @ViewBuilder func clearEditorBackground() -> some View {
        if #available(iOS 16.0, *) { self.scrollContentBackground(.hidden) }
        else { self.onAppear { UITextView.appearance().backgroundColor = .clear } }
    }
}

private struct Line: Shape {
    func path(in r: CGRect) -> Path { var p = Path(); p.move(to: CGPoint(x: 0, y: r.midY)); p.addLine(to: CGPoint(x: r.maxX, y: r.midY)); return p }
}
