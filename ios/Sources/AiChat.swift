import SwiftUI

/* ======= UNO AI for guests, native: tells about the menu and suggests dishes (the same Supabase calls as the web: uno_guest_ai_ask / uno_guest_ai_reply).
   The conversation is kept while the app is open, so closing and reopening the chat continues it. ======= */

struct AiMsg: Identifiable {
    let id = UUID()
    let user: Bool
    let text: String
    var err = false
    var local = false          // the greeting and error lines are not sent back to the model
}

private let AI_T: [String: [String: Any]] = [
    "uz": ["sub": "Menyu bo'yicha yordamchingiz",
           "hi": "Bortga xush kelibsiz%@! ✈️ Men UNO AI — menyumiz bo'yicha yordamchingizman. Bugun qanday kayfiyatdasiz: to'yimli go'shtli taommi, yengil salatmi yoki shirinlik? Ayting, sizga mosini topib beraman.",
           "ph": "Savolingizni yozing…", "chips": ["Nima tavsiya qilasiz?", "Go'shtli taom", "Yengil taom", "Bolalar uchun", "Shirinlik"], "see": "Menyuda ko'rish",
           "err": "Hozir javob bera olmayapman. Birozdan keyin yana urinib ko'ring yoki +998 91 881 69 79 ga qo'ng'iroq qiling.",
           "busy": "Juda ko'p savol bo'ldi — bir daqiqadan keyin davom etamiz 🙂", "new": "Yangi suhbat"],
    "ru": ["sub": "Ваш помощник по меню",
           "hi": "Добро пожаловать на борт%@! ✈️ Я UNO AI — помогу с выбором из нашего меню. Какое сегодня настроение: что-нибудь сытное мясное, лёгкий салат или десерт? Расскажите — подберу подходящее.",
           "ph": "Напишите вопрос…", "chips": ["Что посоветуете?", "Мясное", "Что-то лёгкое", "Для детей", "Десерт"], "see": "Показать в меню",
           "err": "Сейчас не получается ответить. Попробуйте чуть позже или позвоните +998 91 881 69 79.",
           "busy": "Слишком много вопросов — продолжим через минуту 🙂", "new": "Новый диалог"],
    "en": ["sub": "Your menu assistant",
           "hi": "Welcome aboard%@! ✈️ I'm UNO AI, here to help you choose from our menu. What are you in the mood for: something hearty with meat, a light salad or a dessert? Tell me and I'll find the right dish.",
           "ph": "Type your question…", "chips": ["What do you recommend?", "Something with meat", "Something light", "For kids", "Dessert"], "see": "Show in menu",
           "err": "I can't answer right now. Please try again shortly or call +998 91 881 69 79.",
           "busy": "Lots of questions at once — let's continue in a minute 🙂", "new": "New chat"],
]
func aiT(_ k: String) -> String { ((AI_T[L.lang] ?? AI_T["uz"]!)[k] as? String) ?? "" }
func aiChips() -> [String] { ((AI_T[L.lang] ?? AI_T["uz"]!)["chips"] as? [String]) ?? [] }

final class AiChat: ObservableObject {
    static let shared = AiChat()
    @Published var msgs: [AiMsg] = []
    @Published var busy = false
    private var model: String? = nil
    private let models = ["gemini-flash-lite-latest", "gemini-flash-latest", "gemini-2.5-flash"]
    private var dev: String {
        var v = UserDefaults.standard.string(forKey: "uno.gdev") ?? ""
        if v.isEmpty { v = "g-" + String(Int(Date().timeIntervalSince1970 * 1000), radix: 36) + "-" + String(UUID().uuidString.prefix(8)).lowercased(); UserDefaults.standard.set(v, forKey: "uno.gdev") }
        return v
    }

    func greet() {
        guard msgs.isEmpty else { return }
        let first = Prefs.name.trimmed.split(separator: " ").first.map(String.init) ?? ""
        msgs.append(AiMsg(user: false, text: aiT("hi").replacingOccurrences(of: "%@", with: first.isEmpty ? "" : ", " + first), local: true))
    }
    func reset() { msgs = []; busy = false; greet() }

    @MainActor func send(_ raw: String) async {
        let text = raw.trimmed
        guard !text.isEmpty, !busy else { return }
        msgs.append(AiMsg(user: true, text: text)); busy = true
        var hist: [JSON] = []; var seen = false
        for m in msgs where !m.local && !m.err { if m.user { seen = true }; if seen { hist.append(["role": m.user ? "user" : "model", "text": m.text]) } }
        do {
            let ans = try await ask(Array(hist.suffix(14)))
            msgs.append(AiMsg(user: false, text: ans))
        } catch let e as String {
            msgs.append(AiMsg(user: false, text: aiT(e == "busy" ? "busy" : "err"), err: true, local: true))
        } catch {
            msgs.append(AiMsg(user: false, text: aiT("err"), err: true, local: true))
        }
        busy = false
    }

    private func ask(_ hist: [JSON]) async throws -> String {
        let list = model.map { m in [m] + models.filter { $0 != m } } ?? models
        for (mi, m) in list.enumerated() {
            let r = await Net.rpc("uno_guest_ai_ask", ["p_device": dev, "p_msgs": hist, "p_lang": L.lang, "p_model": m])
            if !r.ok { throw r.message.contains("rate_limited") ? "busy" : "err" }
            guard let id = r.json else { throw "err" }
            let t0 = Date()
            var next = false
            while Date().timeIntervalSince(t0) < 45 {
                try? await Task.sleep(nanoseconds: 900_000_000)
                let q = await Net.rpc("uno_guest_ai_reply", ["p_id": id, "p_device": dev])
                guard q.ok, let v = q.obj else { continue }
                if v.b("pending") { continue }
                if v.b("ok") { model = m; return v.s("text") }
                if v.i("status") == 429 && mi == list.count - 1 { throw "busy" }
                next = true; break          // this model is gone or busy: try the next one
            }
            if !next { throw "err" }
        }
        throw "err"
    }
}
extension String: Error {}

/* the answer's text without the [[dish-id]] markers, and the dishes they name */
func aiParse(_ t: String) -> (String, [String]) {
    var ids: [String] = []
    let re = try? NSRegularExpression(pattern: "\\[\\[([^\\]\\s]{1,64})\\]\\]")
    let ns = t as NSString
    re?.matches(in: t, range: NSRange(location: 0, length: ns.length)).forEach { m in
        let id = ns.substring(with: m.range(at: 1)); if !ids.contains(id) { ids.append(id) }
    }
    var s = re?.stringByReplacingMatches(in: t, range: NSRange(location: 0, length: ns.length), withTemplate: "") ?? t
    s = s.replacingOccurrences(of: "**", with: "")
    s = s.replacingOccurrences(of: "(?m)^#+\\s*", with: "", options: .regularExpression)
    s = s.replacingOccurrences(of: "[ \\t]+([.,!?])", with: "$1", options: .regularExpression)
    s = s.replacingOccurrences(of: " {2,}", with: " ", options: .regularExpression)
    return (s.trimmed, ids)
}

/* the chat follows the menu theme: on the New Year theme it is a snowy pine night with red accents */
private struct AiLook {
    let xmas: Bool
    var bgTop: Color { xmas ? Color(argb: 0xFF04110C) : Color(argb: 0xFF101A3A) }
    var bgBot: Color { xmas ? Color(argb: 0xFF0D3020) : Color(argb: 0xFF070B1C) }
    var accent: [Color] { xmas ? [Color(argb: 0xFFFF6B74), Color(argb: 0xFFC8202F)] : [Color(argb: 0xFFFFE08A), Color(argb: 0xFFFFC94D)] }
    var onAccent: Color { xmas ? Color(argb: 0xFFFFF8EC) : Color(argb: 0xFF1A1306) }
    var ava: [Color] { xmas ? [Color(argb: 0xFFFF9AA0), Color(argb: 0xFFE8414C), Color(argb: 0xFF8E1019)] : [Color(argb: 0xFFFFF1C2), Color(argb: 0xFFFFC94D), Color(argb: 0xFFD99A22)] }
    var sub: Color { xmas ? Color(argb: 0xFFD8C9A8) : Color(argb: 0xFFA9B8D6) }
    var bubble: Color { xmas ? Color(argb: 0x8C0B2A1C) : Color.white.opacity(0.08) }
    var bubbleLine: Color { xmas ? Color(argb: 0x4DF6E9D0) : Color.white.opacity(0.12) }
    var chip: Color { xmas ? Color(argb: 0x8C0B2A1C) : Color(argb: 0x14FFC94D) }
    var chipLine: Color { xmas ? Color(argb: 0x80F3C55B) : Color(argb: 0x59FFC94D) }
    var gold: Color { xmas ? Color(argb: 0xFFF3C55B) : Color(argb: 0xFFFFD67A) }
}

struct AiChatScreen: View {
    let onClose: () -> Void
    @ObservedObject private var chat = AiChat.shared
    @ObservedObject private var lang = LangStore.shared
    @ObservedObject private var repo = Repo.shared
    @ObservedObject private var th = Th.shared
    @State private var input = ""
    @FocusState private var focused: Bool

    var body: some View {
        let p = th.p
        let k = AiLook(xmas: p.id == "yangiyil")
        VStack(spacing: 0) {
            /* header */
            HStack(spacing: 12) {
                ZStack {
                    Circle().fill(RadialGradient(colors: k.ava, center: UnitPoint(x: 0.35, y: 0.3), startRadius: 0, endRadius: 30))
                    Image(systemName: "sparkles").font(.system(size: 19, weight: .semibold)).foregroundColor(k.onAccent)
                }
                .frame(width: 42, height: 42)
                VStack(alignment: .leading, spacing: 2) {
                    Text("UNO AI").font(.manr(18, .extrabold)).foregroundColor(.white)
                    Text(aiT("sub")).font(.manr(12.5)).foregroundColor(k.sub)
                }
                Spacer(minLength: 6)
                if chat.msgs.contains(where: { $0.user }) {
                    Button { chat.reset() } label: {
                        Image(systemName: "arrow.counterclockwise").font(.system(size: 15, weight: .semibold)).foregroundColor(.white.opacity(0.85))
                            .frame(width: 40, height: 40).background(Circle().fill(Color.white.opacity(0.07))).overlay(Circle().strokeBorder(Color.white.opacity(0.18), lineWidth: 1))
                    }.buttonStyle(PressDim()).accessibilityLabel(aiT("new"))
                }
                Button { focused = false; onClose() } label: {
                    Image(systemName: "xmark").font(.system(size: 15, weight: .bold)).foregroundColor(.white)
                        .frame(width: 40, height: 40).background(Circle().fill(Color.white.opacity(0.07))).overlay(Circle().strokeBorder(Color.white.opacity(0.18), lineWidth: 1))
                }.buttonStyle(PressDim())
            }
            .padding(.horizontal, 16).padding(.top, 8).padding(.bottom, 12)
            Rectangle().fill(Color.white.opacity(0.1)).frame(height: 1)

            /* conversation */
            ScrollViewReader { sp in
                ScrollView(showsIndicators: false) {
                    VStack(alignment: .leading, spacing: 10) {
                        ForEach(chat.msgs) { m in bubble(m, k).id(m.id) }
                        if chat.busy { Typing().id("typing") }
                        Color.clear.frame(height: 4).id("end")
                    }
                    .padding(.horizontal, 14).padding(.top, 14).padding(.bottom, 6)
                }
                .onChange(of: chat.msgs.count) { _ in withAnimation(.easeOut(duration: 0.25)) { sp.scrollTo("end", anchor: .bottom) } }
                .onChange(of: chat.busy) { _ in withAnimation(.easeOut(duration: 0.25)) { sp.scrollTo("end", anchor: .bottom) } }
                .onChange(of: focused) { f in if f { DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) { withAnimation { sp.scrollTo("end", anchor: .bottom) } } } }
                .onAppear { sp.scrollTo("end", anchor: .bottom) }
                .simultaneousGesture(TapGesture().onEnded { focused = false })
            }

            /* quick questions while the talk is young */
            if chat.msgs.filter({ $0.user }).count < 2 && !chat.busy {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        ForEach(aiChips(), id: \.self) { c in
                            Button { Task { await chat.send(c) } } label: {
                                Text(c).font(.manr(13.5, .semibold)).foregroundColor(k.gold)
                                    .padding(.horizontal, 14).frame(height: 36)
                                    .background(Capsule().fill(k.chip)).overlay(Capsule().strokeBorder(k.chipLine, lineWidth: 1))
                            }.buttonStyle(PressDim())
                        }
                    }
                    .padding(.horizontal, 14)
                }
                .padding(.vertical, 8)
            }

            /* input */
            HStack(alignment: .bottom, spacing: 10) {
                ZStack(alignment: .topLeading) {
                    if input.isEmpty { Text(aiT("ph")).font(.manr(16)).foregroundColor(.white.opacity(0.45)).padding(.top, 12).padding(.leading, 16).allowsHitTesting(false) }
                    TextEditor(text: $input).font(.manr(16)).foregroundColor(.white).accentColor(C.wGold)
                        .clearEditorBackground().focused($focused)
                        .padding(.horizontal, 11).padding(.vertical, 4)
                        .frame(minHeight: 46, maxHeight: 110).fixedSize(horizontal: false, vertical: true)
                }
                .background(RoundedRectangle(cornerRadius: 23).fill(Color.white.opacity(0.07)))
                .overlay(RoundedRectangle(cornerRadius: 23).strokeBorder(Color.white.opacity(0.16), lineWidth: 1))
                Button {
                    let t = input; input = ""
                    Task { await chat.send(t) }
                } label: {
                    Image(systemName: "arrow.up").font(.system(size: 18, weight: .bold)).foregroundColor(k.onAccent)
                        .frame(width: 46, height: 46)
                        .background(Circle().fill(LinearGradient(colors: k.accent, startPoint: .top, endPoint: .bottom)))
                        .opacity(input.trimmed.isEmpty || chat.busy ? 0.45 : 1)
                }
                .buttonStyle(PressDim())
                .disabled(input.trimmed.isEmpty || chat.busy)
            }
            .padding(.horizontal, 14).padding(.top, 6).padding(.bottom, 10)
        }
        .background(
            ZStack {
                LinearGradient(colors: [k.bgTop, k.bgBot], startPoint: .top, endPoint: .bottom)
                if k.xmas {
                    RadialGradient(colors: [Color(argb: 0x30E8414C), .clear], center: UnitPoint(x: 0.15, y: 0.1), startRadius: 0, endRadius: 360)
                    RadialGradient(colors: [Color(argb: 0x26F3C55B), .clear], center: UnitPoint(x: 0.9, y: 0.25), startRadius: 0, endRadius: 320)
                    PageSnow()
                } else { p.glow.opacity(0.06) }
            }
            .ignoresSafeArea()
        )
        .onAppear { chat.greet() }
    }

    @ViewBuilder private func bubble(_ m: AiMsg, _ k: AiLook) -> some View {
        if m.user {
            HStack {
                Spacer(minLength: 50)
                Text(m.text).font(.manr(15)).foregroundColor(k.onAccent).lineSpacing(3)
                    .padding(.horizontal, 13).padding(.vertical, 10)
                    .background(BubbleShape(user: true).fill(LinearGradient(colors: k.accent, startPoint: .top, endPoint: .bottom)))
            }
        } else {
            let parsed = aiParse(m.text)
            HStack {
                VStack(alignment: .leading, spacing: 8) {
                    if !parsed.0.isEmpty {
                        Text(parsed.0).font(.manr(15)).foregroundColor(m.err ? Color(argb: 0xFFFFC2C2) : .white).lineSpacing(3)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    ForEach(parsed.1, id: \.self) { id in
                        if let d = repo.dishes.first(where: { $0.id == id }) { DishRow(d: d) }
                    }
                }
                .padding(.horizontal, 13).padding(.vertical, 10)
                .background(BubbleShape(user: false).fill(k.bubble))
                .overlay(BubbleShape(user: false).stroke(m.err ? Color(argb: 0x73FF7878) : k.bubbleLine, lineWidth: 1))
                Spacer(minLength: 30)
            }
        }
    }
}

/* a dish the AI suggests: tap → the chat closes and the dish opens in the menu */
private struct DishRow: View {
    let d: Dish
    @ObservedObject private var lang = LangStore.shared
    var body: some View {
        Button {
            Sfx.play("dish")
            AppNav.shared.aiOpen = false
            AppNav.shared.tab = 0
            AppNav.shared.goDish = d.id
        } label: {
            HStack(spacing: 10) {
                Color.white.opacity(0.08).frame(width: 54, height: 54)
                    .overlay(RemoteImage(url: d.imgId.isEmpty ? nil : Repo.shared.media(d.imgId)))
                    .clipShape(RoundedRectangle(cornerRadius: 11))
                VStack(alignment: .leading, spacing: 3) {
                    Text(d.name(lang.lang)).font(.manr(14.5, .bold)).foregroundColor(.white).lineLimit(2).multilineTextAlignment(.leading)
                    Text(fmtL(d.price, lang.lang)).font(.manr(13.5, .bold)).foregroundColor(Color(argb: 0xFFFFD67A))
                }
                Spacer(minLength: 4)
                Text(aiT("see") + " ›").font(.manr(12, .semibold)).foregroundColor(Color(argb: 0xFFA9B8D6)).lineLimit(1)
            }
            .padding(7)
            .background(RoundedRectangle(cornerRadius: 14).fill(Color(argb: 0x73030714)))
            .overlay(RoundedRectangle(cornerRadius: 14).strokeBorder(Color(argb: 0x59FFD678), lineWidth: 1))
        }
        .buttonStyle(PressDim())
    }
}

private struct BubbleShape: Shape {
    let user: Bool
    func path(in r: CGRect) -> Path {
        let big: CGFloat = 18, small: CGFloat = 6
        let tl = big, tr = big, bl = user ? big : small, br = user ? small : big
        var p = Path()
        p.move(to: CGPoint(x: r.minX + tl, y: r.minY))
        p.addLine(to: CGPoint(x: r.maxX - tr, y: r.minY))
        p.addArc(center: CGPoint(x: r.maxX - tr, y: r.minY + tr), radius: tr, startAngle: .degrees(-90), endAngle: .degrees(0), clockwise: false)
        p.addLine(to: CGPoint(x: r.maxX, y: r.maxY - br))
        p.addArc(center: CGPoint(x: r.maxX - br, y: r.maxY - br), radius: br, startAngle: .degrees(0), endAngle: .degrees(90), clockwise: false)
        p.addLine(to: CGPoint(x: r.minX + bl, y: r.maxY))
        p.addArc(center: CGPoint(x: r.minX + bl, y: r.maxY - bl), radius: bl, startAngle: .degrees(90), endAngle: .degrees(180), clockwise: false)
        p.addLine(to: CGPoint(x: r.minX, y: r.minY + tl))
        p.addArc(center: CGPoint(x: r.minX + tl, y: r.minY + tl), radius: tl, startAngle: .degrees(180), endAngle: .degrees(270), clockwise: false)
        p.closeSubpath()
        return p
    }
}

private struct Typing: View {
    @State private var start = Date()
    static func lift(_ t: Double, _ i: Int) -> CGFloat {
        let phase: Double = t * 2.0 * Double.pi / 1.1 - Double(i) * 0.6
        return CGFloat(-4.0 * max(0.0, sin(phase)))
    }
    var body: some View {
        TimelineView(.animation) { tl in
            let t = tl.date.timeIntervalSince(start)
            HStack(spacing: 5) {
                ForEach(0..<3, id: \.self) { i in
                    Circle().fill(Color.white.opacity(0.75)).frame(width: 7, height: 7)
                        .offset(y: Typing.lift(t, i))
                }
            }
            .padding(.horizontal, 14).padding(.vertical, 13)
            .background(RoundedRectangle(cornerRadius: 18).fill(Color.white.opacity(0.08)))
        }
    }
}
