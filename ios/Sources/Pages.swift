import SwiftUI

/* ======= the Bron / UNO / Profil pages, styled like the web's .wpage (navy night sky, glass cards, gold buttons) (ui/Pages.kt) ======= */

enum Bar {
    static func height(_ land: Bool) -> CGFloat { land ? 50 : 62 }
    static let reserve: CGFloat = 76          // 62 bar + 8 bottom gap + 6
}

struct WPage<Content: View>: View {
    @ViewBuilder let content: () -> Content
    var body: some View {
        ZStack {
            LinearGradient(stops: [.init(color: C.pageTop, location: 0), .init(color: C.pageMid, location: 0.55), .init(color: C.pageBot, location: 1)], startPoint: .top, endPoint: .bottom)
            GeometryReader { gp in
                ZStack {
                    RadialGradient(colors: [C.glowA, .clear], center: UnitPoint(x: 0.18, y: 0.08), startRadius: 0, endRadius: gp.size.width * 0.8)
                    RadialGradient(colors: [C.glowB, .clear], center: UnitPoint(x: 0.9, y: 0.16), startRadius: 0, endRadius: gp.size.width * 0.7)
                }
            }
        }
        .overlay(Group { if Th.shared.p.id == "yangiyil" { PageSnow() } })
        .ignoresSafeArea()
        .overlay(
            ScrollView {
                VStack(alignment: .leading, spacing: 14, content: content)
                    .frame(maxWidth: 640)
                    .frame(maxWidth: .infinity)
                    .padding(.horizontal, 16).padding(.top, 18).padding(.bottom, Bar.reserve + 18)
            }
        )
    }
}

struct WH1: View { let text: String
    var body: some View { Text(text).font(.manr(32, .extrabold)).foregroundColor(.white).padding(.horizontal, 2).padding(.top, 6).padding(.bottom, 4) } }
struct WH2: View { let text: String
    var body: some View { Text(text.uppercased()).font(.manr(13, .extrabold)).tracking(1.2).foregroundColor(C.pGold.opacity(0.92)).padding(.horizontal, 6).padding(.top, 10) } }
struct WHint: View { let text: String
    var body: some View { Text(text).font(.manr(13)).foregroundColor(.white.opacity(0.6)).lineSpacing(4).padding(.horizontal, 6).fixedSize(horizontal: false, vertical: true) } }

let wCardBg = LinearGradient(stops: [.init(color: Color(argb: 0x1AFFFFFF), location: 0), .init(color: Color(argb: 0x08FFFFFF), location: 0.5), .init(color: Color(argb: 0x0FFFFFFF), location: 1)], startPoint: .topLeading, endPoint: .bottomTrailing)

struct WCard<Content: View>: View {
    var pad: CGFloat = 16
    @ViewBuilder let content: () -> Content
    var body: some View {
        VStack(alignment: .leading, spacing: 0, content: content)
            .padding(pad)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(RoundedRectangle(cornerRadius: 22, style: .continuous).fill(C.pageMid).overlay(RoundedRectangle(cornerRadius: 22, style: .continuous).fill(wCardBg)))
            .overlay(RoundedRectangle(cornerRadius: 22, style: .continuous).strokeBorder(C.wLine, lineWidth: 1))
            .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
            .shadow(color: .black.opacity(0.35), radius: 12, y: 6)
    }
}

struct WLabel: View { let text: String
    var body: some View { Text(text).font(.manr(13, .semibold)).foregroundColor(.white.opacity(0.62)) } }

struct WInput: View {
    @Binding var text: String
    var ph = ""
    var lines = 1
    var kb: UIKeyboardType = .default
    var body: some View {
        ZStack(alignment: lines > 1 ? .topLeading : .leading) {
            if text.isEmpty && !ph.isEmpty { Text(ph).font(.manr(16)).foregroundColor(.white.opacity(0.45)).padding(.top, lines > 1 ? 8 : 0).padding(.leading, lines > 1 ? 4 : 0) }
            if lines > 1 {
                TextEditor(text: $text).font(.manr(16, .medium)).foregroundColor(.white).clearEditorBackground().frame(minHeight: CGFloat(22 * lines))
            } else {
                TextField("", text: $text).font(.manr(16, .medium)).foregroundColor(.white).accentColor(C.wGold).keyboardType(kb)
            }
        }
        .padding(.horizontal, 14).padding(.vertical, lines > 1 ? 8 : 0)
        .frame(minHeight: lines > 1 ? 70 : 46)
        .background(RoundedRectangle(cornerRadius: 13).fill(C.wField))
        .overlay(RoundedRectangle(cornerRadius: 13).strokeBorder(C.wLine, lineWidth: 1))
    }
}

struct WField: View {
    let label: String
    @Binding var text: String
    var ph = ""
    var lines = 1
    var kb: UIKeyboardType = .default
    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            if !label.isEmpty { WLabel(text: label) }
            WInput(text: $text, ph: ph, lines: lines, kb: kb)
        }
    }
}

/* a field that shows a value and opens a picker: same box as the inputs */
struct WPickBox: View {
    let text: String
    var icon = "chevron.down"
    var body: some View {
        HStack {
            Text(text).font(.manr(16, .medium)).foregroundColor(.white).lineLimit(1)
            Spacer(minLength: 4)
            Image(systemName: icon).font(.system(size: 14, weight: .semibold)).foregroundColor(.white.opacity(0.8))
        }
        .padding(.horizontal, 14).frame(height: 46)
        .background(RoundedRectangle(cornerRadius: 13).fill(C.wField))
        .overlay(RoundedRectangle(cornerRadius: 13).strokeBorder(C.wLine, lineWidth: 1))
        .contentShape(Rectangle())
    }
}

/* Tapping the box opens a bottom sheet with the system wheel picker and a "Done" button.
   (The old trick — an invisible compact DatePicker scaled over the box — stopped receiving taps on newer iOS.) */
struct WDatePick: View {
    let text: String
    @Binding var date: Date
    var range: ClosedRange<Date>? = nil
    var time = false
    @State private var open = false
    @State private var temp = Date()
    var body: some View {
        Button {
            temp = clamp(date)
            open = true
        } label: { WPickBox(text: text, icon: "calendar") }
        .buttonStyle(.plain)
        .sheet(isPresented: $open) {
            VStack(spacing: 8) {
                HStack {
                    Spacer()
                    Button(L.t("done")) { date = clamp(temp); open = false }
                        .font(.system(size: 17, weight: .semibold))
                        .padding(.horizontal, 18).padding(.top, 14)
                }
                Group {
                    if let r = range { DatePicker("", selection: $temp, in: r, displayedComponents: time ? [.date, .hourAndMinute] : [.date]) }
                    else { DatePicker("", selection: $temp, displayedComponents: time ? [.date, .hourAndMinute] : [.date]) }
                }
                .labelsHidden().datePickerStyle(.wheel).environment(\.locale, L.locale)
                .frame(maxWidth: .infinity)
                Spacer(minLength: 0)
            }
            .modifier(DateSheetSize())
        }
    }
    private func clamp(_ d: Date) -> Date {
        guard let r = range else { return d }
        return min(max(d, r.lowerBound), r.upperBound)
    }
}

/* half-height sheet on iOS 16+, a normal sheet on iOS 15 */
private struct DateSheetSize: ViewModifier {
    func body(content: Content) -> some View {
        if #available(iOS 16.0, *) {
            content.presentationDetents([.height(320)]).presentationDragIndicator(.visible)
        } else {
            content
        }
    }
}

struct WSelect: View {
    let label: String
    let options: [String]
    @Binding var sel: Int
    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            WLabel(text: label)
            Menu {
                ForEach(Array(options.enumerated()), id: \.offset) { i, o in
                    Button { sel = i } label: { if i == sel { Label(o, systemImage: "checkmark") } else { Text(o) } }
                }
            } label: { WPickBox(text: options.indices.contains(sel) ? options[sel] : "") }
        }
    }
}

struct WBtn: View {
    let text: String
    var enabled = true
    var ghost = false
    var small = false
    var icon: String? = nil
    let action: () -> Void
    var body: some View {
        Button(action: action) {
            HStack(spacing: 8) {
                if let i = icon { Image(systemName: i).font(.system(size: 16, weight: .semibold)) }
                Text(text).font(.manr(small ? 15 : 16, .extrabold)).lineLimit(1).multilineTextAlignment(.center)
            }
            .foregroundColor(ghost ? C.pGold : C.wDark)
            .padding(.horizontal, 16)
            .frame(maxWidth: .infinity).frame(height: small ? 44 : 50)
            .background(RoundedRectangle(cornerRadius: 15).fill(ghost ? AnyShapeStyle(Color(argb: 0x12FFFFFF)) : AnyShapeStyle(LinearGradient(colors: [C.wGold1, C.wGold], startPoint: .top, endPoint: .bottom))))
            .overlay(RoundedRectangle(cornerRadius: 15).strokeBorder(ghost ? C.wLine : .clear, lineWidth: 1))
            .overlay(RoundedRectangle(cornerRadius: 15).fill(Color.black.opacity(enabled ? 0 : 0.45)))
            .shadow(color: !ghost && enabled ? Color(argb: 0x40FFBE46) : .clear, radius: 10, y: 6)
        }
        .buttonStyle(PressDim())
        .disabled(!enabled)
    }
}

struct WSwitch: View {
    @Binding var on: Bool
    var body: some View {
        ZStack(alignment: on ? .trailing : .leading) {
            Capsule().fill(on ? Color(argb: 0xFF3FBF7F) : Color(argb: 0x2EFFFFFF)).frame(width: 50, height: 30)
            Circle().fill(.white).frame(width: 24, height: 24).padding(3).shadow(color: .black.opacity(0.3), radius: 2, y: 1)
        }
        .frame(width: 50, height: 30)
        .onTapGesture { withAnimation(.easeOut(duration: 0.2)) { on.toggle() } }
    }
}

/* label + switch row with a thin line above (.wrem) */
struct WToggle: View {
    let label: String
    @Binding var on: Bool
    var line = true
    var body: some View {
        VStack(spacing: 0) {
            if line { Rectangle().fill(Color(argb: 0x14FFFFFF)).frame(height: 1).padding(.top, 4) }
            HStack {
                Text(label).font(.manr(15, .semibold)).foregroundColor(.white)
                Spacer()
                WSwitch(on: $on)
            }
            .padding(.top, 12).padding(.horizontal, 2)
        }
    }
}

struct WMsg: View {
    let ok: Bool
    let text: String
    var body: some View {
        Text(text).font(.manr(14, .semibold)).lineSpacing(4).foregroundColor(ok ? Color(argb: 0xFFBFF0D6) : Color(argb: 0xFFFFB3AC))
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 14).padding(.vertical, 12)
            .background(RoundedRectangle(cornerRadius: 14).fill(ok ? Color(argb: 0x243FBF7F) : Color(argb: 0x24E5544B)))
            .overlay(RoundedRectangle(cornerRadius: 14).strokeBorder(ok ? Color(argb: 0x663FBF7F) : Color(argb: 0x73E5544B), lineWidth: 1))
            .fixedSize(horizontal: false, vertical: true)
    }
}

struct WSeg: View {
    let items: [String]
    @Binding var sel: Int
    var body: some View {
        HStack(spacing: 6) {
            ForEach(Array(items.enumerated()), id: \.offset) { i, s in
                let on = i == sel
                Button { sel = i } label: {
                    Text(s).font(.manr(14, .bold)).foregroundColor(on ? C.wDark : .white.opacity(0.75)).lineLimit(1)
                        .frame(maxWidth: .infinity).frame(height: 40)
                        .background(RoundedRectangle(cornerRadius: 11).fill(on ? AnyShapeStyle(LinearGradient(colors: [C.wGold1, C.wGold], startPoint: .top, endPoint: .bottom)) : AnyShapeStyle(Color.clear)))
                }.buttonStyle(PlainTap())
            }
        }
        .padding(4)
        .background(RoundedRectangle(cornerRadius: 14).fill(Color(argb: 0x12FFFFFF)))
        .overlay(RoundedRectangle(cornerRadius: 14).strokeBorder(Color(argb: 0x1AFFFFFF), lineWidth: 1))
    }
}

/* a list row inside a card (.wlist .it): icon, title, small text, optional trailing view */
struct WRow<T: View>: View {
    let icon: String?
    let title: String
    let sub: String
    let first: Bool
    var action: (() -> Void)? = nil
    @ViewBuilder var trailing: () -> T
    var body: some View {
        VStack(spacing: 0) {
            if !first { Rectangle().fill(Color(argb: 0x14FFFFFF)).frame(height: 1) }
            HStack(spacing: 12) {
                if let i = icon { Image(systemName: i).font(.system(size: 19, weight: .medium)).foregroundColor(C.pGold).frame(width: 24) }
                VStack(alignment: .leading, spacing: 2) {
                    Text(title).font(.manr(15, .bold)).foregroundColor(.white)
                    if !sub.isEmpty { Text(sub).font(.manr(13)).foregroundColor(.white.opacity(0.6)).fixedSize(horizontal: false, vertical: true) }
                }
                Spacer(minLength: 0)
                trailing()
            }
            .padding(.horizontal, 16).padding(.vertical, 14)
            .contentShape(Rectangle())
            .onTapGesture { action?() }
        }
    }
}
extension WRow where T == EmptyView {
    init(icon: String?, title: String, sub: String, first: Bool, action: (() -> Void)? = nil) {
        self.init(icon: icon, title: title, sub: sub, first: first, action: action, trailing: { EmptyView() })
    }
}

/* a picture card (.wnews): wide photo, title, text, small line, optional button */
struct NewsCard: View {
    let img: String
    let title: String
    let text: String
    var top = ""
    var bottom = ""
    var topAfterTitle = false
    var button: String? = nil
    var onButton: () -> Void = {}
    var body: some View {
        WCard(pad: 0) {
            if !img.isEmpty {
                Color(argb: 0x0FFFFFFF).aspectRatio(8.5 / 2.8, contentMode: .fit)
                    .overlay(RemoteImage(url: Repo.shared.media(img))).clipped()
            }
            VStack(alignment: .leading, spacing: 6) {
                if !top.isEmpty && !topAfterTitle { Text(top).font(.manr(13, .bold)).foregroundColor(C.pGold.opacity(0.85)) }
                if !title.isEmpty { Text(title).font(.manr(18, .extrabold)).foregroundColor(.white).fixedSize(horizontal: false, vertical: true) }
                if !top.isEmpty && topAfterTitle { Text(top).font(.manr(13, .bold)).foregroundColor(C.pGold.opacity(0.85)) }
                if !text.isEmpty { Text(text).font(.manr(15)).foregroundColor(.white.opacity(0.82)).lineSpacing(5).fixedSize(horizontal: false, vertical: true) }
                if !bottom.isEmpty { Text(bottom).font(.manr(12)).foregroundColor(C.pGold.opacity(0.85)).padding(.top, 2) }
                if let b = button { WBtn(text: b, small: true, action: onButton).padding(.top, 6) }
            }
            .padding(16)
        }
    }
}

/* ======= the floating bottom bar (#wtabs): Menyu · Bron · UNO · Profil ======= */
struct TabBar: View {
    @ObservedObject private var nav = AppNav.shared
    @ObservedObject private var lang = LangStore.shared
    let land: Bool
    let dot: Bool
    private let items: [(String, String)] = [("tab.menu", "fork.knife"), ("tab.book", "calendar.badge.plus"), ("tab.about", "airplane"), ("tab.profile", "person.crop.circle")]
    var body: some View {
        HStack(spacing: 2) {
            ForEach(items.indices, id: \.self) { i in
                let on = nav.tab == i
                let color = on ? C.pGold : Color.white.opacity(0.6)
                Button {
                    if nav.tab != i { Sfx.play("select"); nav.tab = i }
                } label: {
                    Group {
                        if land {
                            HStack(spacing: 7) {
                                Image(systemName: items[i].1).font(.system(size: 17, weight: .semibold))
                                Text(L.tr(lang.lang, items[i].0)).font(.manr(13, .bold)).lineLimit(1)
                            }
                        } else {
                            VStack(spacing: 3) {
                                Image(systemName: items[i].1).font(.system(size: 20, weight: .semibold))
                                Text(L.tr(lang.lang, items[i].0)).font(.manr(12, .bold)).lineLimit(1).minimumScaleFactor(0.8)
                            }
                        }
                    }
                    .foregroundColor(color)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .background(RoundedRectangle(cornerRadius: 19).fill(on ? Color(argb: 0x17FFFFFF) : .clear))
                    .overlay(alignment: .top) {
                        if i == 3 && dot && !on { Circle().fill(C.pGold).frame(width: 8, height: 8).overlay(Circle().stroke(Color(argb: 0xE60A0E1E), lineWidth: 2)).offset(x: 14, y: 7) }
                    }
                }
                .buttonStyle(PlainTap())
                .accessibilityLabel(L.tr(lang.lang, items[i].0))
            }
        }
        .padding(5)
        .frame(height: Bar.height(land))
        .frame(maxWidth: land ? min(520, UIScreen.main.bounds.width * 0.7) : .infinity)
        .background(RoundedRectangle(cornerRadius: 24, style: .continuous).fill(LinearGradient(colors: [C.barTop, C.barBot], startPoint: .top, endPoint: .bottom)))
        .overlay(RoundedRectangle(cornerRadius: 24, style: .continuous).strokeBorder(Color(argb: 0x24FFFFFF), lineWidth: 1))
        .shadow(color: .black.opacity(0.5), radius: 12, y: 6)
        .padding(.horizontal, land ? 0 : 10)
        .animation(.easeOut(duration: 0.18), value: nav.tab)
    }
}
