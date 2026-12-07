import SwiftUI
import UIKit

/* ======= menu themes, colours, fonts and the scaled "stage" — the same values as the Android app (ui/Theme.kt, ui/Stage.kt) ======= */

extension Color {
    /* 0xAARRGGBB, as in the Android code */
    init(argb: UInt32) {
        self.init(.sRGB, red: Double((argb >> 16) & 0xFF) / 255, green: Double((argb >> 8) & 0xFF) / 255,
                  blue: Double(argb & 0xFF) / 255, opacity: Double((argb >> 24) & 0xFF) / 255)
    }
}

/* one menu theme (admin → Restoran → Menyu mavzusi; settings/main.theme) */
struct Pal {
    let id: String
    let ink, panel, chip, chipLine, cardTop, cardBot, cardLine, cardLineOn, media1, media2, line, gold, gold2, text, muted, tabText, desc, dark: Color
    let onTop, onBot, onText, addTop, addBot, addText, price, badgeBg, detailBg, glow: Color
    var mono: Bool = false
}

enum Pals {
    static let classic = Pal(id: "classic", ink: Color(argb: 0xFF0E0F12), panel: Color(argb: 0xFF17181C), chip: Color(argb: 0xFF1A1C21), chipLine: Color(argb: 0x1AFFFFFF),
        cardTop: Color(argb: 0xFF2A2C33), cardBot: Color(argb: 0xFF1B1D22), cardLine: Color(argb: 0x14FFFFFF), cardLineOn: Color(argb: 0x80E8B04B), media1: Color(argb: 0xFF34363E), media2: Color(argb: 0xFF1F2126),
        line: Color(argb: 0x1AFFFFFF), gold: Color(argb: 0xFFE8B04B), gold2: Color(argb: 0xFFF3C873), text: Color(argb: 0xFFF3EFE7), muted: Color(argb: 0xFFA39E94), tabText: Color(argb: 0xFFC9C3B8),
        desc: Color(argb: 0xFFBDB7AC), dark: Color(argb: 0xFF17130A), onTop: Color(argb: 0xFFE8B04B), onBot: Color(argb: 0xFFE8B04B), onText: Color(argb: 0xFF17130A),
        addTop: Color(argb: 0xFFE8B04B), addBot: Color(argb: 0xFFE8B04B), addText: Color(argb: 0xFF17130A), price: Color(argb: 0xFFE8B04B), badgeBg: Color(argb: 0xB80E0F12),
        detailBg: Color(argb: 0xFF0A0908), glow: Color(argb: 0xFFE8B04B))
    /* Aurora: glass over a night sea with the northern lights */
    static let aurora = Pal(id: "aurora", ink: Color(argb: 0xFF010208), panel: Color(argb: 0xF0141A3C), chip: Color(argb: 0x29FFFFFF), chipLine: Color(argb: 0x80FFFFFF),
        cardTop: Color(argb: 0x3DFFFFFF), cardBot: Color(argb: 0x1F121646), cardLine: Color(argb: 0x9EFFFFFF), cardLineOn: Color(argb: 0xCCFFFFFF), media1: Color(argb: 0x38FFFFFF), media2: Color(argb: 0x08FFFFFF),
        line: Color(argb: 0x6BFFFFFF), gold: Color(argb: 0xFFFFE3D6), gold2: Color(argb: 0xFFFFFFFF), text: Color(argb: 0xFFFFFFFF), muted: Color(argb: 0xD1FFFFFF), tabText: Color(argb: 0xEBFFFFFF),
        desc: Color(argb: 0xFFFFFFFF), dark: Color(argb: 0xFF22183A), onTop: Color(argb: 0xF2FFFFFF), onBot: Color(argb: 0xA6FFFFFF), onText: Color(argb: 0xFF22183A),
        addTop: Color(argb: 0xE6FFB49B), addBot: Color(argb: 0xCCF46C4A), addText: Color(argb: 0xFFFFFFFF), price: Color(argb: 0xFFFFFFFF), badgeBg: Color(argb: 0x8C0E1030),
        detailBg: Color(argb: 0xF20B1030), glow: Color(argb: 0xFFFF8C6E))
    /* Boarding pass: glass tickets above the night earth, departures-board tabs */
    static let boarding = Pal(id: "boarding", ink: Color(argb: 0xFF050B1E), panel: Color(argb: 0xF2081028), chip: Color(argb: 0x24FFFFFF), chipLine: Color(argb: 0x47FFFFFF),
        cardTop: Color(argb: 0x592A3C70), cardBot: Color(argb: 0x4D0C183A), cardLine: Color(argb: 0x6BFFFFFF), cardLineOn: Color(argb: 0x9EFFFFFF), media1: Color(argb: 0x29FFFFFF), media2: Color(argb: 0x08FFFFFF),
        line: Color(argb: 0x2EFFFFFF), gold: Color(argb: 0xFFFFC94D), gold2: Color(argb: 0xFFFFE08A), text: Color(argb: 0xFFF2F6FF), muted: Color(argb: 0xFFA9B8D6), tabText: Color(argb: 0xFFFFD872),
        desc: Color(argb: 0xD9EBF2FF), dark: Color(argb: 0xFF120C00), onTop: Color(argb: 0xFFFFDB5C), onBot: Color(argb: 0xFFFFC530), onText: Color(argb: 0xFF120C00),
        addTop: Color(argb: 0xFFFFD866), addBot: Color(argb: 0xFFFFBE2E), addText: Color(argb: 0xFF140D00), price: Color(argb: 0xFFFFC94D), badgeBg: Color(argb: 0x8C030816),
        detailBg: Color(argb: 0xF5030714), glow: Color(argb: 0xFF5A96FF), mono: true)
    /* Liquid glass: black & white flowing chrome */
    static let liquid = Pal(id: "liquid", ink: Color(argb: 0xFF060606), panel: Color(argb: 0xF0101216), chip: Color(argb: 0x1FFFFFFF), chipLine: Color(argb: 0x80FFFFFF),
        cardTop: Color(argb: 0x38FFFFFF), cardBot: Color(argb: 0x7308090C), cardLine: Color(argb: 0x73FFFFFF), cardLineOn: Color(argb: 0xB3FFFFFF), media1: Color(argb: 0x38FFFFFF), media2: Color(argb: 0x08FFFFFF),
        line: Color(argb: 0x4DFFFFFF), gold: Color(argb: 0xFF9BDCFF), gold2: Color(argb: 0xFFE6F6FF), text: Color(argb: 0xFFFFFFFF), muted: Color(argb: 0xC7FFFFFF), tabText: Color(argb: 0xEBFFFFFF),
        desc: Color(argb: 0xFFFFFFFF), dark: Color(argb: 0xFF0A0C10), onTop: Color(argb: 0xF2FFFFFF), onBot: Color(argb: 0xA6FFFFFF), onText: Color(argb: 0xFF0A0C10),
        addTop: Color(argb: 0xFFE6F6FF), addBot: Color(argb: 0xFF6FC3F5), addText: Color(argb: 0xFF06121C), price: Color(argb: 0xFF9BDCFF), badgeBg: Color(argb: 0x99000000),
        detailBg: Color(argb: 0xF2060708), glow: Color(argb: 0xFF96D2FF))
    /* New Year: a snowy night in a pine forest — emerald velvet cards with gold edges, red buttons, frosted glass chips, a garland of lights */
    static let yangiyil = Pal(id: "yangiyil", ink: Color(argb: 0xFF04110C), panel: Color(argb: 0xF20B2A1C), chip: Color(argb: 0xB3082016), chipLine: Color(argb: 0x66F6E9D0),
        cardTop: Color(argb: 0xFF1D5A3A), cardBot: Color(argb: 0xFF0C3020), cardLine: Color(argb: 0x99F3C55B), cardLineOn: Color(argb: 0xFFF3C55B), media1: Color(argb: 0xFF0E2B1D), media2: Color(argb: 0xFF061710),
        line: Color(argb: 0x33FFF6E6), gold: Color(argb: 0xFFF3C55B), gold2: Color(argb: 0xFFFFE19A), text: Color(argb: 0xFFFFF8EC), muted: Color(argb: 0xFFD8C9A8), tabText: Color(argb: 0xFFF6E9D0),
        desc: Color(argb: 0xE0FFF6E6), dark: Color(argb: 0xFF1E0B08), onTop: Color(argb: 0xFFE8414C), onBot: Color(argb: 0xFFB71C29), onText: Color(argb: 0xFFFFF8EC),
        addTop: Color(argb: 0xFFE8414C), addBot: Color(argb: 0xFFA3141F), addText: Color(argb: 0xFFFFF8EC), price: Color(argb: 0xFFF3C55B), badgeBg: Color(argb: 0xB3061710),
        detailBg: Color(argb: 0xFF07180F), glow: Color(argb: 0xFFFFB347))
    static let all: [String: Pal] = ["classic": classic, "aurora": aurora, "boarding": boarding, "liquid": liquid, "yangiyil": yangiyil]
}

final class Th: ObservableObject {
    static let shared = Th()
    @Published private(set) var p: Pal = Pals.all[Prefs.theme] ?? Pals.classic
    func set(_ id: String) {
        let n = Pals.all[id] ?? Pals.classic
        if n.id != p.id { p = n; Prefs.theme = n.id }
    }
}

/* colours of the pages (Bron / UNO / Profil): their own navy look, as on the web's .wpage */
enum C {
    private static var xmas: Bool { Th.shared.p.id == "yangiyil" }
    static var pGold: Color { xmas ? Color(argb: 0xFFF3C55B) : Color(argb: 0xFFE8B04B) }
    static let red = Color(argb: 0xFFFF9C9C)
    static let green = Color(argb: 0xFF7CE0A6)
    /* New Year: the pages turn into a snowy pine night too */
    static var pageTop: Color { xmas ? Color(argb: 0xFF030C09) : Color(argb: 0xFF02040C) }
    static var pageMid: Color { xmas ? Color(argb: 0xFF0A2618) : Color(argb: 0xFF06102A) }
    static var pageBot: Color { xmas ? Color(argb: 0xFF0E3322) : Color(argb: 0xFF081634) }
    static var glowA: Color { xmas ? Color(argb: 0x38E8414C) : Color(argb: 0x2E4F6EFF) }
    static var glowB: Color { xmas ? Color(argb: 0x2EF3C55B) : Color(argb: 0x1AFFAA5A) }
    static var barTop: Color { xmas ? Color(argb: 0xF7123A26) : Color(argb: 0xF7181E34) }
    static var barBot: Color { xmas ? Color(argb: 0xFA071A10) : Color(argb: 0xFA090C1A) }
    static let wGold = Color(argb: 0xFFFFC94D)
    static let wGold1 = Color(argb: 0xFFFFE08A)
    static let wDark = Color(argb: 0xFF1A1306)
    static var wField: Color { xmas ? Color(argb: 0x8C02100A) : Color(argb: 0x8C020814) }
    static var wLine: Color { xmas ? Color(argb: 0x38F6E9D0) : Color(argb: 0x29FFFFFF) }
    static let miles = Color(argb: 0xFFFFD27A)
}

/* the web menu's fonts: Montserrat for names/headings, Manrope for everything else (static weights, unique names) */
enum FW: Int { case regular = 400, medium = 500, semibold = 600, bold = 700, extrabold = 800, black = 900 }
extension Font {
    static func manr(_ size: CGFloat, _ w: FW = .regular) -> Font {
        let k = min(max(w.rawValue, 400), 800)
        return .custom("UNOManrope-W\(k)", fixedSize: size)
    }
    static func mont(_ size: CGFloat, _ w: FW = .bold) -> Font {
        let k = min(max(w.rawValue, 500), 900)
        return .custom("UNOMontserrat-W\(k)", fixedSize: size)
    }
    /* names, tabs and prices: monospace on the boarding-pass theme */
    static func name(_ size: CGFloat, _ w: FW, mono: Bool) -> Font {
        mono ? .system(size: size, weight: w.rawValue >= 800 ? .heavy : .bold, design: .monospaced) : .mont(size, w)
    }
    static func mono(_ size: CGFloat, _ w: Font.Weight = .bold) -> Font { .system(size: size, weight: w, design: .monospaced) }
}

/* The web menu draws everything on a fixed "stage" (430 px wide on phones, 1180 on landscape tablets, 820 on portrait tablets)
   and scales it to the screen. Every size in the menu is in stage px multiplied by u (points per px). */
struct Geo {
    enum Kind { case phone, phoneL, port, land }
    let kind: Kind, u: CGFloat
    let baseW: CGFloat, maxW: CGFloat, extra: CGFloat
    let xs: [CGFloat], sc: [CGFloat], slot: CGFloat
    var phone: Bool { kind == .phone || kind == .phoneL }
    var portrait: Bool { kind == .phone || kind == .port }
    func x(_ v: CGFloat) -> CGFloat { v * u }
    /* the screen's own safe area (Dynamic Island / notch, rounded corners), whatever the view sits in */
    static var windowSafe: UIEdgeInsets {
        UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.flatMap { $0.windows }.first { $0.isKeyWindow }?.safeAreaInsets ?? .zero
    }

    static let OP: [CGFloat] = [1, 1, 0.8, 0, 0]
    static let BR: [CGFloat] = [1, 0.55, 0.36, 0.3, 0.3]
    static let RY: [CGFloat] = [0, 38, 52, 60, 60]

    /* same rules as fit() in index.html */
    static func of(_ w: CGFloat, _ h: CGFloat) -> Geo {
        let portrait = h > w * 1.05
        let phone = min(w, h) < 560
        let kind: Kind; let W: CGFloat
        if phone && portrait { kind = .phone; W = 430 }
        else if phone { kind = .phoneL; W = max(700, min(1180, 430 * w / max(h, 1))) }
        else if portrait { kind = .port; W = 820 }
        else { kind = .land; W = 1180 }
        let mm: (CGFloat, CGFloat)
        switch kind { case .phone: mm = (680, 1100); case .phoneL: mm = (430, 430); case .port: mm = (1000, 1900); case .land: mm = (720, 1500) }
        let H = min(max(W * h / max(w, 1), mm.0), mm.1)
        let s = min(w / W, h / H)
        switch kind {
        case .phone: return Geo(kind: kind, u: s, baseW: 372, maxW: 384, extra: 162, xs: [0, 292, 392, 452, 492], sc: [1, 0.74, 0.58, 0.48, 0.42], slot: 292)
        case .port: return Geo(kind: kind, u: s, baseW: 600, maxW: 750, extra: 150, xs: [0, 425, 600, 720, 820], sc: [1, 0.6, 0.48, 0.4, 0.36], slot: 420)
        default: return Geo(kind: kind, u: s, baseW: 500, maxW: 640, extra: 150, xs: [0, 355, 550, 690, 790], sc: [1, 0.62, 0.51, 0.43, 0.38], slot: 360)
        }
    }
    static func lerpA(_ arr: [CGFloat], _ a: CGFloat) -> CGFloat {
        let last = arr.count - 1
        let x = min(max(a, 0), CGFloat(last))
        let i = min(Int(x), last - 1)
        let t = x - CGFloat(i)
        return arr[i] + (arr[i + 1] - arr[i]) * t
    }
}

private struct GeoKey: EnvironmentKey { static let defaultValue = Geo.of(412, 900) }
extension EnvironmentValues { var geo: Geo { get { self[GeoKey.self] } set { self[GeoKey.self] = newValue } } }

/* tap with no highlight (like Compose's indication = null) */
struct PlainTap: ButtonStyle { func makeBody(configuration: Configuration) -> some View { configuration.label.contentShape(Rectangle()) } }
/* tap that dims a little while pressed */
struct PressDim: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View { configuration.label.opacity(configuration.isPressed ? 0.75 : 1).contentShape(Rectangle()) }
}

extension View {
    func onTap(_ action: @escaping () -> Void) -> some View { Button(action: action) { self }.buttonStyle(PressDim()) }
    @ViewBuilder func `if`<T: View>(_ c: Bool, _ f: (Self) -> T) -> some View { if c { f(self) } else { self } }
}
