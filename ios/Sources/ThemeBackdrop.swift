import SwiftUI
import UIKit

/* ======= the menu's background for the chosen theme (index.html #menuView / #sky per html.th-*; ui/ThemeBackdrop.kt).
   [moving] = false (a page or the detail covers the menu, the app is in the background) stops every animation. ======= */
struct ThemeBackdrop: View {
    let moving: Bool
    @ObservedObject private var th = Th.shared
    @Environment(\.scenePhase) private var phase
    var body: some View {
        let run = moving && phase == .active && !Repo.shared.tabletMode
        Group {
            switch th.p.id {
            case "aurora": AuroraSky(moving: run)
            case "boarding": BoardingSky(moving: run)
            case "liquid": LiquidSky(moving: run)
            case "yangiyil": WinterSky(moving: run)
            default:
                ZStack {
                    th.p.ink
                    GeometryReader { gp in
                        RadialGradient(colors: [Color(argb: 0x17E8B04B), .clear], center: UnitPoint(x: 0.5, y: 0.26), startRadius: 0, endRadius: gp.size.width * 0.77)
                    }
                }
            }
        }
        .ignoresSafeArea()
        .allowsHitTesting(false)
    }
}

enum ThemeImg {
    private static var cache: [String: UIImage] = [:]
    static func ui(_ n: String) -> UIImage? {
        if let i = cache[n] { return i }
        let i = Bundle.main.path(forResource: n, ofType: "webp").flatMap { UIImage(contentsOfFile: $0) } ?? UIImage(named: n)
        cache[n] = i
        return i
    }
    static func img(_ n: String) -> Image? { ui(n).map { Image(uiImage: $0) } }
}

/* time in seconds that stands still while not moving */
private struct Clock<Content: View>: View {
    let moving: Bool
    var fps: Double = 30
    @ViewBuilder let content: (Double) -> Content
    @State private var frozen: Double = Date().timeIntervalSinceReferenceDate
    var body: some View {
        TimelineView(.animation(minimumInterval: 1 / fps, paused: !moving)) { tl in
            content(moving ? tl.date.timeIntervalSinceReferenceDate : frozen)
        }
        .onChange(of: moving) { m in if !m { frozen = Date().timeIntervalSinceReferenceDate } }
    }
}

private func frac(_ t: Double, _ period: Double) -> Double { let x = t.truncatingRemainder(dividingBy: period) / period; return x < 0 ? x + 1 : x }

private extension GraphicsContext {
    /* an image repeated across a rectangle */
    func tile(_ img: GraphicsContext.ResolvedImage, in r: CGRect, tile: CGSize, dx: CGFloat = 0, dy: CGFloat = 0, opacity: Double = 1) {
        var c = self
        c.opacity = opacity
        c.clip(to: Path(r))
        let x0 = r.minX + (dx.truncatingRemainder(dividingBy: tile.width)) - tile.width
        let y0 = r.minY + (dy.truncatingRemainder(dividingBy: tile.height)) - tile.height
        var y = y0
        while y < r.maxY { var x = x0; while x < r.maxX { c.draw(img, in: CGRect(origin: CGPoint(x: x, y: y), size: tile)); x += tile.width }; y += tile.height }
    }
}

/* ---------------- Aurora: night sky, northern lights, their reflection in the sea ---------------- */
private struct AuroraSky: View {
    let moving: Bool
    var body: some View {
        Clock(moving: moving, fps: 24) { t in
            Canvas { ctx, size in
                let w = size.width, h = size.height, hz = h * 0.72
                ctx.fill(Path(CGRect(origin: .zero, size: size)), with: .linearGradient(Gradient(stops: [
                    .init(color: Color(argb: 0xFF010208), location: 0), .init(color: Color(argb: 0xFF030719), location: 0.34), .init(color: Color(argb: 0xFF071230), location: 0.58),
                    .init(color: Color(argb: 0xFF0D1C40), location: 0.70), .init(color: Color(argb: 0xFF132A52), location: 0.719), .init(color: Color(argb: 0xFF07112A), location: 0.721),
                    .init(color: Color(argb: 0xFF040A1D), location: 0.82), .init(color: Color(argb: 0xFF01040C), location: 1)]), startPoint: .zero, endPoint: CGPoint(x: 0, y: h)))
                let sky = CGRect(x: 0, y: 0, width: w, height: hz)
                if let s1 = ThemeImg.img("th_stars") { ctx.tile(ctx.resolve(s1), in: sky, tile: CGSize(width: 512, height: 512)) }
                let tw = 0.25 + 0.75 * (0.5 - 0.5 * cos(frac(t, 6.4) * 2 * .pi))
                if let s2 = ThemeImg.img("th_stars2") { ctx.tile(ctx.resolve(s2), in: sky, tile: CGSize(width: 512, height: 512), dx: 180, dy: 90, opacity: tw) }
                ctx.fill(Path(sky), with: .linearGradient(Gradient(stops: [.init(color: .clear, location: 0), .init(color: .clear, location: 0.55), .init(color: Color(argb: 0xC0071230), location: 0.92), .init(color: Color(argb: 0xFF0D1C40), location: 1)]),
                                                          startPoint: .zero, endPoint: CGPoint(x: 0, y: hz)))
                /* the lights: 1600 pt wide strips sliding left, screen-blended */
                func band(_ name: String, _ top: CGFloat, _ hh: CGFloat, _ period: Double, _ a: Double, _ rev: Bool, _ c: GraphicsContext) {
                    guard let im = ThemeImg.img(name) else { return }
                    let tileW: CGFloat = 1600
                    let phase = rev ? 1 - frac(t, period) : frac(t, period)
                    var cc = c; cc.blendMode = .screen; cc.opacity = a
                    let r = cc.resolve(im)
                    var x = -CGFloat(phase) * tileW
                    while x < w { cc.draw(r, in: CGRect(x: x, y: top, width: tileW + 1, height: hh)); x += tileW }
                }
                band("th_aur2", h * 0.24, h * 0.62, 130, 0.7, true, ctx)
                band("th_aur1", h * 0.20, h * 0.70, 90, 0.95, false, ctx)
                var sea = ctx; sea.clip(to: Path(CGRect(x: 0, y: hz, width: w, height: h - hz)))
                let seaH = h - hz
                if let sr = ThemeImg.img("th_starsr") { sea.tile(sea.resolve(sr), in: CGRect(x: 0, y: hz, width: w, height: seaH), tile: CGSize(width: 512, height: 512), opacity: 0.45) }
                band("th_aur2r", hz - seaH * 0.5, seaH * 2.214, 130, 0.4, true, sea)
                band("th_aur1r", hz - seaH * 0.643, seaH * 2.5, 90, 0.75, false, sea)
                if let wv = ThemeImg.img("th_waves") { sea.tile(sea.resolve(wv), in: CGRect(x: 0, y: hz, width: w, height: seaH), tile: CGSize(width: 512, height: 256), dy: -256 + CGFloat(frac(t, 9)) * 256, opacity: 0.5) }
                sea.fill(Path(CGRect(x: 0, y: hz, width: w, height: seaH)), with: .linearGradient(Gradient(colors: [Color(argb: 0x14000000), Color(argb: 0x8001040C), Color(argb: 0xB301040C)]), startPoint: CGPoint(x: 0, y: hz), endPoint: CGPoint(x: 0, y: h)))
                ctx.fill(Path(CGRect(x: 0, y: hz - h * 0.15, width: w, height: h * 0.3)), with: .radialGradient(Gradient(colors: [Color(argb: 0x2946DCAA), .clear]), center: CGPoint(x: w / 2, y: hz), startRadius: 0, endRadius: w * 0.7))
                ctx.fill(Path(CGRect(x: 0, y: hz - 1, width: w, height: 1)), with: .color(Color(argb: 0x5978FFD2)))
            }
        }
    }
}

/* ---------------- Boarding pass: night earth with its blue rim, flight routes, planes ---------------- */
private struct BoardingSky: View {
    let moving: Bool
    /* each route: start + quadratic segments (control, end) on a 1600×900 map */
    private static let routes: [(CGPoint, [(CGPoint, CGPoint)])] = [
        (CGPoint(x: 120, y: 700), [(CGPoint(x: 520, y: 260), CGPoint(x: 980, y: 420)), (CGPoint(x: 1440, y: 580), CGPoint(x: 1520, y: 220))]),
        (CGPoint(x: 80, y: 260), [(CGPoint(x: 640, y: 520), CGPoint(x: 1180, y: 680)), (CGPoint(x: 1720, y: 840), CGPoint(x: 1560, y: 760))]),
        (CGPoint(x: 300, y: 880), [(CGPoint(x: 760, y: 120), CGPoint(x: 1500, y: 480))]),
    ]
    private static func path(_ r: (CGPoint, [(CGPoint, CGPoint)])) -> Path { Path { p in p.move(to: r.0); for s in r.1 { p.addQuadCurve(to: s.1, control: s.0) } } }
    private static func point(_ r: (CGPoint, [(CGPoint, CGPoint)]), _ t: CGFloat) -> (CGPoint, CGFloat) {
        let n = CGFloat(r.1.count); let k = min(Int(t * n), r.1.count - 1); let u = t * n - CGFloat(k)
        let a = k == 0 ? r.0 : r.1[k - 1].1, c = r.1[k].0, b = r.1[k].1
        let x = (1 - u) * (1 - u) * a.x + 2 * (1 - u) * u * c.x + u * u * b.x
        let y = (1 - u) * (1 - u) * a.y + 2 * (1 - u) * u * c.y + u * u * b.y
        let dx = 2 * (1 - u) * (c.x - a.x) + 2 * u * (b.x - c.x), dy = 2 * (1 - u) * (c.y - a.y) + 2 * u * (b.y - c.y)
        return (CGPoint(x: x, y: y), atan2(dy, dx))
    }
    private static let plane: Path = Path { p in
        p.move(to: CGPoint(x: 2, y: 0)); p.addLine(to: CGPoint(x: -6, y: -11)); p.addLine(to: CGPoint(x: -2, y: -11)); p.addLine(to: CGPoint(x: 9, y: 0)); p.addLine(to: CGPoint(x: -2, y: 11)); p.addLine(to: CGPoint(x: -6, y: 11)); p.closeSubpath()
        p.move(to: CGPoint(x: -12, y: 0)); p.addLine(to: CGPoint(x: -15, y: -5)); p.addLine(to: CGPoint(x: -12, y: -5)); p.addLine(to: CGPoint(x: -8, y: 0)); p.addLine(to: CGPoint(x: -12, y: 5)); p.addLine(to: CGPoint(x: -15, y: 5)); p.closeSubpath()
        p.addRect(CGRect(x: -14, y: -1, width: 28, height: 2))
    }
    var body: some View {
        Clock(moving: moving, fps: 30) { t in
            Canvas { ctx, size in
                let w = size.width, h = size.height
                ctx.fill(Path(CGRect(origin: .zero, size: size)), with: .linearGradient(Gradient(stops: [.init(color: Color(argb: 0xFF02040C), location: 0), .init(color: Color(argb: 0xFF06102A), location: 0.6), .init(color: Color(argb: 0xFF081634), location: 1)]), startPoint: .zero, endPoint: CGPoint(x: 0, y: h)))
                ctx.fill(Path(CGRect(origin: .zero, size: size)), with: .radialGradient(Gradient(colors: [Color(argb: 0x2E506EFF), .clear]), center: CGPoint(x: w * 0.18, y: h * 0.10), startRadius: 0, endRadius: w * 0.6))
                ctx.fill(Path(CGRect(origin: .zero, size: size)), with: .radialGradient(Gradient(colors: [Color(argb: 0x1FFFAA5A), .clear]), center: CGPoint(x: w * 0.88, y: h * 0.18), startRadius: 0, endRadius: w * 0.5))
                /* map grid every 90 pt */
                var grid = Path(); var x: CGFloat = 0
                while x < w { grid.addRect(CGRect(x: x, y: 0, width: 0.5, height: h)); x += 90 }
                var y: CGFloat = 0
                while y < h { grid.addRect(CGRect(x: 0, y: y, width: w, height: 0.5)); y += 90 }
                ctx.fill(grid, with: .color(Color(argb: 0x0B8CB4FF)))
                /* the earth: a huge circle below the screen with a glowing blue atmosphere */
                let vmax = max(w, h) / 100
                let c = CGPoint(x: w / 2, y: h + 112 * vmax), R = 142 * vmax
                ctx.fill(Path(ellipseIn: CGRect(x: c.x - R, y: c.y - R, width: 2 * R, height: 2 * R)), with: .radialGradient(Gradient(stops: [
                    .init(color: Color(argb: 0xFF040915), location: 0), .init(color: Color(argb: 0xFF071434), location: 125 / 142), .init(color: Color(argb: 0xD93C8CFF), location: 127.6 / 142),
                    .init(color: Color(argb: 0xF296D2FF), location: 127.9 / 142), .init(color: Color(argb: 0x73468CFF), location: 128.6 / 142), .init(color: Color(argb: 0x2E285ADC), location: 132 / 142),
                    .init(color: .clear, location: 1)]), center: c, startRadius: 0, endRadius: R))
                /* city lights on the dark side, gently breathing */
                if let city = ThemeImg.img("th_city") {
                    var cc = ctx
                    cc.clip(to: Path(ellipseIn: CGRect(x: c.x - 124 * vmax, y: c.y - 124 * vmax, width: 248 * vmax, height: 248 * vmax)))
                    cc.opacity = 0.65 + 0.3 * (0.5 - 0.5 * cos(frac(t, 8) * 2 * .pi))
                    let cw: CGFloat = 1600, chh = cw * 460 / 1600
                    let r = cc.resolve(city); var cx: CGFloat = 0
                    while cx < w { cc.draw(r, in: CGRect(x: cx, y: max(h - chh, h * 0.58), width: cw + 1, height: chh)); cx += cw }
                }
                /* routes, airports and planes on a 1600×900 map scaled to cover the screen */
                let sc = max(w / 1600, h / 900)
                var m = ctx
                m.translateBy(x: (w - 1600 * sc) / 2, y: (h - 900 * sc) / 2)
                m.scaleBy(x: sc, y: sc)
                let cols = [Color(argb: 0x61F5C842), Color(argb: 0x5996BEFF), Color(argb: 0x38FFFFFF)]
                let per: [Double] = [2.2, 2.8, 3.4]
                for (i, r) in Self.routes.enumerated() {
                    m.stroke(Self.path(r), with: .color(cols[i]), style: StrokeStyle(lineWidth: 2, lineCap: .round, dash: [2, 12], dashPhase: CGFloat(-frac(t, per[i]) * 14)))
                }
                let ports: [(CGPoint, Double)] = [(CGPoint(x: 120, y: 700), 0), (CGPoint(x: 980, y: 420), 0.6), (CGPoint(x: 1520, y: 220), 1.2), (CGPoint(x: 80, y: 260), 0.3),
                                                  (CGPoint(x: 1180, y: 680), 0.9), (CGPoint(x: 1560, y: 760), 1.5), (CGPoint(x: 300, y: 880), 0.4), (CGPoint(x: 1500, y: 480), 1.1)]
                for (o, b) in ports {
                    let k = 0.5 - 0.5 * cos(frac(t - b, 2.6) * 2 * .pi)
                    let rr = CGFloat(3 + 4 * k)
                    m.fill(Path(ellipseIn: CGRect(x: o.x - rr, y: o.y - rr, width: 2 * rr, height: 2 * rr)), with: .color(Color(argb: 0xFFF5C842).opacity(1 - 0.65 * k)))
                }
                let planes: [(Int, Double, Double, Double)] = [(0, 16, 0, 1), (1, 21, 7, 0.8), (2, 25, 12, 0.6)]
                for (i, period, off, a) in planes {
                    let (pt, ang) = Self.point(Self.routes[i], CGFloat(frac(t + off, period)))
                    var pc = m
                    pc.translateBy(x: pt.x, y: pt.y); pc.rotate(by: .radians(Double(ang)))
                    pc.fill(Self.plane, with: .color(Color(argb: 0xFFF5C842).opacity(a)))
                }
                /* compass rose */
                var cr = m; cr.translateBy(x: 1440, y: 120)
                let ccol = Color(argb: 0x29A0BEFF)
                cr.stroke(Path(ellipseIn: CGRect(x: -70, y: -70, width: 140, height: 140)), with: .color(ccol), lineWidth: 1)
                cr.stroke(Path(ellipseIn: CGRect(x: -52, y: -52, width: 104, height: 104)), with: .color(ccol), style: StrokeStyle(lineWidth: 1, dash: [2, 6]))
                cr.stroke(Path { p in p.move(to: CGPoint(x: 0, y: -86)); p.addLine(to: CGPoint(x: 0, y: 86)); p.move(to: CGPoint(x: -86, y: 0)); p.addLine(to: CGPoint(x: 86, y: 0)) }, with: .color(ccol), lineWidth: 1)
            }
        }
    }
}

/* ---------------- Liquid glass: flowing black-and-white chrome (the Android fallback drawing) ---------------- */
private struct LiquidSky: View {
    let moving: Bool
    private static let stops: [Gradient.Stop] = [
        .init(color: Color(argb: 0xFF0B0B0B), location: 0), .init(color: Color(argb: 0xFFF2F2F2), location: 0.08), .init(color: Color(argb: 0xFF1A1A1A), location: 0.15),
        .init(color: Color(argb: 0xFF888888), location: 0.22), .init(color: Color(argb: 0xFF050505), location: 0.30), .init(color: Color(argb: 0xFFD9D9D9), location: 0.37),
        .init(color: Color(argb: 0xFF111111), location: 0.46), .init(color: Color(argb: 0xFFBDBDBD), location: 0.55), .init(color: Color(argb: 0xFF080808), location: 0.64),
        .init(color: Color(argb: 0xFFEEEEEE), location: 0.72), .init(color: Color(argb: 0xFF151515), location: 0.82), .init(color: Color(argb: 0xFF9A9A9A), location: 0.90),
        .init(color: Color(argb: 0xFF0B0B0B), location: 1)]
    var body: some View {
        GeometryReader { gp in
            let w = gp.size.width, h = gp.size.height, r = max(w, h) * 1.4
            ZStack {
                Color(argb: 0xFF060606)
                Clock(moving: moving, fps: 20) { t in
                    AngularGradient(gradient: Gradient(stops: Self.stops), center: .center)
                        .frame(width: 2 * r, height: 2 * r)
                        .rotationEffect(.degrees(frac(t, 40) * 360))
                        .position(x: w * 0.3, y: h * 0.4)
                        .opacity(0.9)
                }
                .blur(radius: 24)
                RadialGradient(stops: [.init(color: .clear, location: 0.4), .init(color: Color(argb: 0x8C000000), location: 1)], center: UnitPoint(x: 0.5, y: 0.45), startRadius: 0, endRadius: max(w, h) * 0.7)
                LinearGradient(stops: [.init(color: Color(argb: 0x59000000), location: 0), .init(color: .clear, location: 0.22), .init(color: .clear, location: 0.78), .init(color: Color(argb: 0x73000000), location: 1)], startPoint: .top, endPoint: .bottom)
            }
            .clipped()
        }
    }
}

/* ---------------- New Year: warm winter night, glowing lights, falling snow, a snowdrift ---------------- */
/* New Year: a snowy winter night in a pine forest — stars, a garland of glowing bulbs across the top, warm lights,
   three layers of falling snow, fir trees with snow on the sides and a snowdrift at the bottom. Same drawing on Android. */
enum Winter {
    static func rnd(_ i: Int, _ k: Double) -> Double { var a = sin(Double(i) * 12.9898 + k * 78.233) * 43758.5453; a -= floor(a); return a }
    static let bulbs: [UInt32] = [0xFFFF4D5A, 0xFFFFD36B, 0xFF5BE38A, 0xFFCFE8FF]
}

private struct WinterSky: View {
    let moving: Bool
    var trees = true
    var garland = true
    var body: some View {
        ZStack {
            // drawn once: sky, far lights, fir trees, snowdrift, garland wires; each frame only stars, bulbs and falling snow
            Canvas { ctx, size in WinterSky.draw(&ctx, size, 0, trees: trees, garland: garland, still: true) }
            Clock(moving: moving, fps: 30) { t in
                Canvas { ctx, size in WinterSky.draw(&ctx, size, t, trees: trees, garland: garland, still: false) }
            }
        }
    }

    static func draw(_ ctx: inout GraphicsContext, _ size: CGSize, _ t: Double, trees: Bool, garland: Bool, still: Bool) {
        let w = size.width, h = size.height
        let full = CGRect(origin: .zero, size: size)
        if still {
        // sky: midnight blue at the top into the pine forest at the bottom
        ctx.fill(Path(full), with: .linearGradient(Gradient(stops: [.init(color: Color(argb: 0xFF020A14), location: 0), .init(color: Color(argb: 0xFF05160F), location: 0.45),
                                                                     .init(color: Color(argb: 0xFF0A2617), location: 0.8), .init(color: Color(argb: 0xFF0D3020), location: 1)]),
                                                   startPoint: .zero, endPoint: CGPoint(x: 0, y: h)))
        // warm lights far away (slow breathing)
        let glows: [(Double, Double, Double, UInt32)] = [(0.12, 0.30, 0.42, 0x38FFB347), (0.88, 0.22, 0.38, 0x2EFF4D5A), (0.70, 0.55, 0.46, 0x245BE38A), (0.20, 0.72, 0.40, 0x2EFFD36B), (0.50, 0.12, 0.50, 0x1F8FB8FF)]
        for (i, gl) in glows.enumerated() {
            let r = CGFloat(gl.2) * max(w, h) * CGFloat(0.92 + 0.0 * Double(i))
            let c = CGPoint(x: CGFloat(gl.0) * w, y: CGFloat(gl.1) * h)
            ctx.fill(Path(ellipseIn: CGRect(x: c.x - r, y: c.y - r, width: 2 * r, height: 2 * r)),
                     with: .radialGradient(Gradient(colors: [Color(argb: gl.3), .clear]), center: c, startRadius: 0, endRadius: r))
        }
        }
        // stars
        if !still { for i in 0..<40 {
            let x = CGFloat(Winter.rnd(i, 1)) * w, y = CGFloat(Winter.rnd(i, 2)) * h * 0.5
            let sp: Double = 1.2 + Winter.rnd(i, 3) * 2
            let a: Double = 0.25 + 0.75 * (0.5 + 0.5 * sin(t * sp + Winter.rnd(i, 4) * 6.28))
            let r = CGFloat(0.6 + Winter.rnd(i, 5) * 1.1)
            var c = ctx; c.opacity = a
            c.fill(Path(ellipseIn: CGRect(x: x - r, y: y - r, width: 2 * r, height: 2 * r)), with: .color(Color(argb: 0xFFEAF3FF)))
        } }
        // fir trees on both sides, with snow on the branches
        if trees && still {
            let firs: [(Double, Double, Double)] = [(0.02, 0.30, 0.20), (0.15, 0.20, 0.14), (0.98, 0.32, 0.21), (0.85, 0.22, 0.15)]
            for f in firs {
                let cx = CGFloat(f.0) * w, th = CGFloat(f.1) * h, tw = CGFloat(f.2) * w, base = h * 0.95
                for tier in 0..<4 {
                    let k = CGFloat(tier) / 4
                    let top = base - th + th * k * 0.72
                    let bot = top + th * 0.42
                    let half = tw * (0.28 + 0.24 * k)
                    var tree = Path(); tree.move(to: CGPoint(x: cx, y: top)); tree.addLine(to: CGPoint(x: cx + half, y: bot)); tree.addLine(to: CGPoint(x: cx - half, y: bot)); tree.closeSubpath()
                    ctx.fill(tree, with: .linearGradient(Gradient(colors: [Color(argb: 0xFF0E3A24), Color(argb: 0xFF052014)]), startPoint: CGPoint(x: cx, y: top), endPoint: CGPoint(x: cx, y: bot)))
                    var snow = Path()
                    snow.move(to: CGPoint(x: cx - half * 0.92, y: bot - 1))
                    snow.addQuadCurve(to: CGPoint(x: cx, y: bot - th * 0.05), control: CGPoint(x: cx - half * 0.45, y: bot - th * 0.07))
                    snow.addQuadCurve(to: CGPoint(x: cx + half * 0.92, y: bot - 1), control: CGPoint(x: cx + half * 0.45, y: bot - th * 0.07))
                    ctx.stroke(snow, with: .color(Color(argb: 0xE6F4F8FF)), style: StrokeStyle(lineWidth: max(2, tw * 0.035), lineCap: .round))
                }
            }
        }
        // garland across the top: a sagging wire with glowing bulbs that twinkle in turn
        if garland {
            for row in 0..<2 {
                let y0 = h * (row == 0 ? -0.005 : 0.06), sag = h * (row == 0 ? 0.075 : 0.05)
                let x0 = row == 0 ? -0.04 * w : 0.30 * w, x1 = row == 0 ? 1.04 * w : 1.06 * w
                let p0 = CGPoint(x: x0, y: y0), p2 = CGPoint(x: x1, y: y0), p1 = CGPoint(x: (x0 + x1) / 2, y: y0 + sag * 2)
                if still {
                    var wire = Path(); wire.move(to: p0); wire.addQuadCurve(to: p2, control: p1)
                    ctx.stroke(wire, with: .color(Color(argb: 0xFF1C3A28)), lineWidth: 1.6)
                    continue
                }
                let n = row == 0 ? 15 : 9
                for i in 1..<n {
                    let u = CGFloat(i) / CGFloat(n)
                    let k0: CGFloat = (1 - u) * (1 - u)
                    let k1: CGFloat = 2 * (1 - u) * u
                    let k2: CGFloat = u * u
                    let px: CGFloat = k0 * p0.x + k1 * p1.x + k2 * p2.x
                    let py: CGFloat = k0 * p0.y + k1 * p1.y + k2 * p2.y + 5
                    let pt = CGPoint(x: px, y: py)
                    let col = Color(argb: Winter.bulbs[(i + row) % Winter.bulbs.count])
                    let tw = 0.5 + 0.5 * sin(t * 2.2 + Double(i) * 1.7 + Double(row))
                    let gr: CGFloat = 13 + 6 * CGFloat(tw)
                    // the glow as soft rings (cheaper than a gradient per bulb per frame)
                    var g = ctx; g.opacity = 0.10 + 0.12 * tw
                    g.fill(Path(ellipseIn: CGRect(x: pt.x - gr, y: pt.y - gr, width: 2 * gr, height: 2 * gr)), with: .color(col))
                    let g2 = gr * 0.55
                    var g3 = ctx; g3.opacity = 0.16 + 0.18 * tw
                    g3.fill(Path(ellipseIn: CGRect(x: pt.x - g2, y: pt.y - g2, width: 2 * g2, height: 2 * g2)), with: .color(col))
                    ctx.fill(Path(CGRect(x: pt.x - 1.6, y: pt.y - 7, width: 3.2, height: 3)), with: .color(Color(argb: 0xFF2C4A36)))
                    var b = ctx; b.opacity = 0.7 + 0.3 * tw
                    b.fill(Path(ellipseIn: CGRect(x: pt.x - 3.4, y: pt.y - 4.4, width: 6.8, height: 8.8)), with: .color(col))
                    b.fill(Path(ellipseIn: CGRect(x: pt.x - 1.6, y: pt.y - 3.2, width: 2, height: 2.6)), with: .color(.white.opacity(0.8)))
                }
            }
        }
        // snowdrift with a little sparkle
        let top = h * 0.9
        if still {
        var drift = Path()
        drift.move(to: CGPoint(x: 0, y: top + h * 0.03))
        drift.addCurve(to: CGPoint(x: w * 0.35, y: top + h * 0.035), control1: CGPoint(x: w * 0.1, y: top - h * 0.01), control2: CGPoint(x: w * 0.22, y: top + h * 0.005))
        drift.addCurve(to: CGPoint(x: w * 0.68, y: top + h * 0.03), control1: CGPoint(x: w * 0.46, y: top + h * 0.0), control2: CGPoint(x: w * 0.56, y: top - h * 0.005))
        drift.addCurve(to: CGPoint(x: w, y: top + h * 0.02), control1: CGPoint(x: w * 0.8, y: top - h * 0.012), control2: CGPoint(x: w * 0.9, y: top + h * 0.0))
        drift.addLine(to: CGPoint(x: w, y: h)); drift.addLine(to: CGPoint(x: 0, y: h)); drift.closeSubpath()
        ctx.fill(drift, with: .linearGradient(Gradient(colors: [Color(argb: 0xFFF2F7FF), Color(argb: 0xFFC9D8EC)]), startPoint: CGPoint(x: 0, y: top), endPoint: CGPoint(x: 0, y: h)))
        return
        }
        for i in 0..<14 {
            let a = max(0, sin(t * 1.6 + Double(i) * 2.3))
            if a < 0.6 { continue }
            let x = CGFloat(Winter.rnd(i, 7)) * w, y = top + h * 0.04 + CGFloat(Winter.rnd(i, 8)) * h * 0.05
            var c = ctx; c.opacity = (a - 0.6) * 2.5
            c.fill(Path(ellipseIn: CGRect(x: x - 1.5, y: y - 1.5, width: 3, height: 3)), with: .color(.white))
        }
        // falling snow: far (small, slow), middle, near (big, soft)
        let layers: [(Int, Double, Double, Double, Double)] = [(28, 1.2, 0.45, 22, 0), (20, 2.4, 0.8, 14, 0), (8, 4.2, 0.9, 9, 0)]   // no blur filter: cheap on older phones
        for (li, L) in layers.enumerated() {
            var c = ctx
            if L.4 > 0 { c.addFilter(.blur(radius: CGFloat(L.4))) }
            c.opacity = L.2
            for i in 0..<L.0 {
                let k = i + li * 100
                let period = L.3 * (0.8 + 0.4 * Winter.rnd(k, 9))
                let ph = frac(t + Winter.rnd(k, 10) * period, period)
                let y = -0.04 * h + CGFloat(ph) * h * 1.08
                let sway: Double = sin(ph * 9.42 + Winter.rnd(k, 12) * 6.28) * (10 + 14 * Winter.rnd(k, 13))
                let x = CGFloat(Winter.rnd(k, 11)) * w + CGFloat(sway)
                let r = CGFloat(L.1 * (0.7 + 0.6 * Winter.rnd(k, 14)))
                c.fill(Path(ellipseIn: CGRect(x: x - r, y: y - r, width: 2 * r, height: 2 * r)), with: .color(.white))
            }
        }
    }
}

/* light snow over the pages (Bron / UNO / Profil) on the New Year theme */
struct PageSnow: View {
    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 30)) { tl in
            Canvas { ctx, size in
                let t = tl.date.timeIntervalSinceReferenceDate
                let w = size.width, h = size.height
                for i in 0..<36 {
                    let period: Double = 12 + 10 * Winter.rnd(i, 21)
                    let ph = frac(t + Winter.rnd(i, 22) * period, period)
                    let sway: Double = sin(ph * 9.42 + Winter.rnd(i, 23) * 6.28) * 14
                    let x = CGFloat(Winter.rnd(i, 24)) * w + CGFloat(sway)
                    let y = -0.03 * h + CGFloat(ph) * h * 1.06
                    let r = CGFloat(1 + 2.2 * Winter.rnd(i, 25))
                    var c = ctx; c.opacity = 0.35 + 0.45 * Winter.rnd(i, 26)
                    c.fill(Path(ellipseIn: CGRect(x: x - r, y: y - r, width: 2 * r, height: 2 * r)), with: .color(.white))
                }
            }
        }
        .allowsHitTesting(false)
    }
}
