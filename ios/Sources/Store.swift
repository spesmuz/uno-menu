import Foundation
import SwiftUI
import UIKit

/* ======= data layer: the same Supabase calls, caches and rules as the Android app (the data package) ======= */

typealias JSON = [String: Any]

extension Dictionary where Key == String, Value == Any {
    func s(_ k: String, _ d: String = "") -> String {
        if let v = self[k] as? String { return v }
        if let v = self[k] as? NSNumber { return v.stringValue }
        return d
    }
    func d(_ k: String, _ def: Double = 0) -> Double {
        if let v = self[k] as? NSNumber { return v.doubleValue }
        if let v = self[k] as? String, let x = Double(v) { return x }
        return def
    }
    func i(_ k: String, _ def: Int = 0) -> Int { Int(d(k, Double(def))) }
    func l(_ k: String, _ def: Int64 = 0) -> Int64 { Int64(d(k, Double(def))) }
    func b(_ k: String, _ def: Bool = false) -> Bool {
        if let v = self[k] as? Bool { return v }
        if let v = self[k] as? NSNumber { return v.boolValue }
        if let v = self[k] as? String { return v == "true" || v == "1" }
        return def
    }
    func o(_ k: String) -> JSON? { self[k] as? JSON }
    func a(_ k: String) -> [JSON]? { self[k] as? [JSON] }
    /* text in the chosen language with Uzbek as the fallback (field, field_ru, field_en) */
    func loc(_ f: String, _ lang: String) -> String {
        let base = s(f)
        if lang == "uz" { return base }
        let v = s(f + "_" + lang)
        return v.trimmingCharacters(in: .whitespaces).isEmpty ? base : v
    }
}

extension String {
    var blank: Bool { trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
    func or(_ d: String) -> String { blank ? d : self }
    var digits: String { filter { $0.isNumber } }
    var trimmed: String { trimmingCharacters(in: .whitespacesAndNewlines) }
}

func jsonString(_ v: Any) -> String {
    guard JSONSerialization.isValidJSONObject(v), let d = try? JSONSerialization.data(withJSONObject: v) else { return "{}" }
    return String(data: d, encoding: .utf8) ?? "{}"
}
func parseJSON(_ s: String) -> Any? { s.data(using: .utf8).flatMap { try? JSONSerialization.jsonObject(with: $0, options: [.fragmentsAllowed]) } }

/* ---------- network ---------- */
struct NetRes {
    let code: Int
    let data: Data
    var ok: Bool { (200..<300).contains(code) }
    var body: String { String(data: data, encoding: .utf8) ?? "" }
    var json: Any? { try? JSONSerialization.jsonObject(with: data, options: [.fragmentsAllowed]) }
    var obj: JSON? { json as? JSON }
    var arr: [JSON]? { json as? [JSON] }
    /* Postgres error text (e.g. "bday_locked", "too_soon") */
    var message: String { let m = obj?.s("message") ?? ""; return m.isEmpty ? String(body.prefix(200)) : m }
}

enum Net {
    static let session: URLSession = {
        let c = URLSessionConfiguration.default
        c.timeoutIntervalForRequest = 25
        c.requestCachePolicy = .reloadIgnoringLocalCacheData
        return URLSession(configuration: c)
    }()
    private static func sb(_ r: inout URLRequest) {
        r.setValue(Config.supabaseKey, forHTTPHeaderField: "apikey")
        r.setValue("Bearer " + Config.supabaseKey, forHTTPHeaderField: "Authorization")
    }
    static func get(_ url: String, supabase: Bool = true) async -> NetRes {
        guard let u = URL(string: url) else { return NetRes(code: 0, data: Data()) }
        var r = URLRequest(url: u)
        r.setValue("no-cache", forHTTPHeaderField: "Cache-Control")
        if supabase { sb(&r) }
        do { let (d, resp) = try await session.data(for: r); return NetRes(code: (resp as? HTTPURLResponse)?.statusCode ?? 0, data: d) }
        catch { return NetRes(code: 0, data: Data(error.localizedDescription.utf8)) }
    }
    static func rpc(_ fn: String, _ args: JSON = [:]) async -> NetRes { await post(Config.supabaseURL + "/rest/v1/rpc/" + fn, args) }
    /* insert one row and get it back (a waiter call: its id) */
    static func insert(_ table: String, _ row: JSON, select: String = "id") async -> NetRes {
        await post(Config.supabaseURL + "/rest/v1/" + table + "?select=" + select, row, prefer: "return=representation")
    }
    private static func post(_ url: String, _ body: JSON, prefer: String? = nil) async -> NetRes {
        guard let u = URL(string: url) else { return NetRes(code: 0, data: Data()) }
        var r = URLRequest(url: u)
        r.httpMethod = "POST"
        sb(&r)
        r.setValue("application/json", forHTTPHeaderField: "Content-Type")
        if let p = prefer { r.setValue(p, forHTTPHeaderField: "Prefer") }
        r.httpBody = try? JSONSerialization.data(withJSONObject: body)
        do { let (d, resp) = try await session.data(for: r); return NetRes(code: (resp as? HTTPURLResponse)?.statusCode ?? 0, data: d) }
        catch { return NetRes(code: 0, data: Data(error.localizedDescription.utf8)) }
    }
    static func docsUrl(_ filter: String) -> String { Config.supabaseURL + "/rest/v1/uno_docs?select=path,data&" + filter }
}

/* ---------- everything this phone remembers (same keys as the old iPhone app where they existed) ---------- */
enum Prefs {
    private static let u = UserDefaults.standard
    private static func s(_ k: String, _ d: String = "") -> String { u.string(forKey: k) ?? d }
    private static func put(_ k: String, _ v: String?) { if let v = v { u.set(v, forKey: k) } else { u.removeObject(forKey: k) } }

    static var device: String {
        var d = s("uno.device"); if d.isEmpty { d = UUID().uuidString.lowercased(); put("uno.device", d) }; return d
    }
    static var name: String { get { s("uno.name") } set { put("uno.name", newValue) } }
    static var phone: String { get { s("uno.phone", "+998 ") } set { put("uno.phone", newValue) } }
    static var custSynced: Bool { get { u.bool(forKey: "uno.custSynced") } set { u.set(newValue, forKey: "uno.custSynced") } }
    static var savedKey: String { get { s("uno.savedKey") } set { put("uno.savedKey", newValue) } }
    static var bday: String { get { s("uno.bday") } set { put("uno.bday", newValue.isEmpty ? nil : newValue) } }
    static var bdayLocked: Bool { get { u.bool(forKey: "uno.bdayLocked") } set { u.set(newValue, forKey: "uno.bdayLocked") } }
    static var giftOpened: String { get { s("uno.giftOpened") } set { put("uno.giftOpened", newValue) } }
    static var newsSeen: String { get { s("uno.newsSeen") } set { put("uno.newsSeen", newValue) } }
    static var remind: Bool { get { u.object(forKey: "uno.remind") as? Bool ?? true } set { u.set(newValue, forKey: "uno.remind") } }
    static var theme: String { get { s("nat.theme", "classic") } set { put("nat.theme", newValue) } }

    /* device set-up mirrored from the admin panel (web screen inside the app) */
    static var table: String { get { s("nat.table") } set { put("nat.table", newValue.isEmpty ? nil : newValue) } }
    static var deviceMode: String { get { s("nat.deviceMode") } set { put("nat.deviceMode", newValue.isEmpty ? nil : newValue) } }
    static var modeChecked: Bool { get { u.bool(forKey: "nat.modeChecked") } set { u.set(newValue, forKey: "nat.modeChecked") } }

    /* cart: dish id -> qty */
    static var cart: [String: Int] {
        get { (parseJSON(s("nat.cart", "{}")) as? [String: Any] ?? [:]).compactMapValues { ($0 as? NSNumber)?.intValue }.filter { $0.value > 0 } }
        set { put("nat.cart", jsonString(newValue.filter { $0.value > 0 })) }
    }
    /* my bookings (shown in the Bron tab) */
    static var bookings: [JSON] { get { parseJSON(s("nat.bookings", "[]")) as? [JSON] ?? [] } set { put("nat.bookings", jsonString(newValue)) } }

    /* cached menu (works offline and opens instantly) */
    static var menuCache: String { get { s("nat.menuCache") } set { put("nat.menuCache", newValue) } }
    static var voptCache: String { get { s("nat.voptCache") } set { put("nat.voptCache", newValue) } }

    /* reviews: anonymous device key (hex, like the web's uno_dev), my name, cached sums, blocked authors, reported reviews */
    static var rvDevice: String {
        var d = s("nat.rvDev")
        if d.isEmpty { d = (0..<12).map { _ in String(format: "%02x", Int.random(in: 0...255)) }.joined(); put("nat.rvDev", d) }
        return d
    }
    static func rvDeviceReset() { put("nat.rvDev", nil) }
    static var rvName: String { get { s("nat.rvName") } set { put("nat.rvName", newValue) } }
    static var rvSum: String { get { s("nat.rvSum") } set { put("nat.rvSum", newValue) } }
    static var rvBlocked: Set<String> { get { Set(u.stringArray(forKey: "nat.rvBlocked") ?? []) } set { u.set(Array(newValue), forKey: "nat.rvBlocked") } }
    static var rvReported: Set<String> { get { Set(u.stringArray(forKey: "nat.rvReported") ?? []) } set { u.set(Array(newValue), forKey: "nat.rvReported") } }

    /* profile extras (same meaning as the web's uno_photo, uno_refSet) */
    static var photo: String { get { s("nat.photo") } set { put("nat.photo", newValue.isEmpty ? nil : newValue) } }
    static var refSet: Bool { get { u.bool(forKey: "nat.refSet") } set { u.set(newValue, forKey: "nat.refSet") } }
    static var dlvAddr: String { get { s("nat.dlvAddr") } set { put("nat.dlvAddr", newValue) } }
}

/* ---------- models ---------- */
struct Cat: Identifiable, Equatable {
    let id: String, label: String, labelRu: String, labelEn: String
    var subs: [Sub] = []
    var alcoFlag: Bool? = nil
    var drinkFlag: Bool? = nil
    /* in the «Alco» menu, not the food one: the admin's tick (Kategoriyalar), otherwise guessed from the name as on the web */
    var alco: Bool {
        if let f = alcoFlag { return f }
        let t = [id, label, labelRu, labelEn].joined(separator: " ").lowercased()
        return t.range(of: "spirt|alkogol|alcohol|алкогол|спирт|vino|wine|вин|pivo|beer|пив|viski|whisk|виск|konyak|cognac|коньяк|aroq|vodka|водк|likyor|liqueur|ликёр|ликер", options: .regularExpression) != nil
    }
    /* in the «Ichimliklar» menu (alcohol-free drinks): the admin's 🥤 tick, otherwise guessed from the name as on the web */
    var drink: Bool {
        if alco { return false }
        if let f = drinkFlag { return f }
        let t = [id, label, labelRu, labelEn].joined(separator: " ").lowercased()
        let words = t.components(separatedBy: CharacterSet(charactersIn: "abcdefghijklmnopqrstuvwxyzабвгдеёжзийклмнопрстуфхцчшщъыьэюяʻʼ'’`").inverted)
        return words.contains { w in !w.isEmpty && Cat.drinkWords.contains { p in p.count <= 3 ? w == p : w.hasPrefix(p) } }
    }
    static let drinkWords = ["ichimlik","napit","напит","drink","beverage","sharbat","juice","сок","sok","soklar","choy","tea","teas","чай","kofe","qahva","coffee","кофе","lemonad","limonad","лимонад","mojito","мохито","smuzi","smoothie","смузи","milkshake","shake","kokteyl","cocktail","коктейл","suv","suvlar","water","вода","воды","kompot","компот","mors","морс","fresh","фреш","cola","kola","кола","gazli","refresh","освеж","tonik","tonic","energetik"]
    /* which guest menu it belongs to: "" food, "alco", "drink" */
    var kind: String { alco ? "alco" : (drink ? "drink" : "") }
    func name(_ l: String) -> String { l == "ru" ? labelRu.or(label) : l == "en" ? labelEn.or(label) : label }
    /* where a dish stands among the sub-sections: their order, a dish with none goes last (as on the web) */
    func subIdx(_ sub: String) -> Int { if subs.isEmpty { return 0 }; return subs.firstIndex { $0.id == sub && !sub.isEmpty } ?? 999 }
}

/* a sub-section inside a category, e.g. «Spirtli ichimliklar» → Viskilar, Pivalar (admin panel → Kategoriyalar) */
struct Sub: Identifiable, Equatable {
    let id: String, label: String, labelRu: String, labelEn: String
    func name(_ l: String) -> String { l == "ru" ? labelRu.or(label) : l == "en" ? labelEn.or(label) : label }
}

struct Dish: Identifiable, Equatable {
    let id: String
    let raw: JSON
    let price: Int64, cat: String, order: Int
    var sub: String = ""
    let imgId: String, videoId: String
    let weight: String, time: Int, kcal: Int, prot: Int, fat: Int, carb: Int, kcalEst: Bool
    func name(_ l: String) -> String { raw.loc("name", l) }
    func desc(_ l: String) -> String { raw.loc("desc", l) }
    func ingr(_ l: String) -> String { raw.loc("ingr", l) }
    static func from(_ id: String, _ d: JSON) -> Dish {
        Dish(id: id, raw: d, price: d.l("price"), cat: d.s("cat"), order: d.i("order"), sub: d.s("sub"), imgId: d.s("imgId"), videoId: d.s("videoId"),
             weight: d.s("weight"), time: d.i("time"), kcal: d.i("kcal"), prot: d.i("prot"), fat: d.i("fat"), carb: d.i("carb"), kcalEst: d.b("kcalEst"))
    }
    static func == (a: Dish, b: Dish) -> Bool { a.id == b.id && a.sub == b.sub && a.price == b.price && a.imgId == b.imgId && a.videoId == b.videoId && a.name("uz") == b.name("uz") && a.desc("uz") == b.desc("uz") }
}

struct Settings {
    let raw: JSON
    var name: String { raw.s("name") }
    var cats: [Cat] {
        (raw.a("cats") ?? []).compactMap { c in
            let id = c.s("id"), l = c.s("label")
            let subs: [Sub] = (c.a("subs") ?? []).compactMap { x in x.s("id").blank || x.s("label").blank ? nil : Sub(id: x.s("id"), label: x.s("label"), labelRu: x.s("label_ru"), labelEn: x.s("label_en")) }
            let af: Bool? = (c["alco"] as? Bool) ?? (c["alco"] as? NSNumber)?.boolValue
            let df: Bool? = (c["drink"] as? Bool) ?? (c["drink"] as? NSNumber)?.boolValue
            return id.blank || l.blank ? nil : Cat(id: id, label: l, labelRu: c.s("label_ru"), labelEn: c.s("label_en"), subs: subs, alcoFlag: af, drinkFlag: df)
        }
    }
    /* service charge %, 15 when not set (as on the web) */
    var service: Int {
        guard let v = raw["service"], !(v is NSNull) else { return 15 }
        let s = "\(v)".trimmed
        if s.isEmpty { return 15 }
        return max(0, min(50, Int(Double(s) ?? 15)))
    }
    var callsOn: Bool { raw.b("callsOn") }
    var soundOn: Bool { raw.b("soundOn", true) }
    var theme: String { raw.s("theme", "classic").or("classic") }
    var grow: JSON { raw.o("grow") ?? [:] }
    var delivery: JSON { raw.o("delivery") ?? [:] }
    var deliveryOn: Bool { delivery.b("on") }
    var deliveryFee: Int64 { max(0, delivery.l("fee")) }
    var deliveryMin: Int64 { max(0, delivery.l("min")) }
    var logoId: String { raw.s("logoId") }
}

struct News: Identifiable { let id: String, title: String, text: String, img: String, at: Date? }
struct CartLine: Identifiable { let dish: Dish; let qty: Int; var id: String { dish.id } }

/* ---------- menu data: settings + dishes from Supabase (uno_docs), optimised media copies from the site (media/opt.json) ---------- */
final class Repo: ObservableObject {
    static let shared = Repo()
    @Published private(set) var settings = Settings(raw: [:])
    @Published private(set) var dishes: [Dish] = []
    @Published private(set) var loaded = false
    @Published private(set) var offline = false
    private var vopt: JSON = [:]
    /* weak phone (little memory / few cores): plays the lighter video copy */
    let light: Bool = ProcessInfo.processInfo.physicalMemory < 3_300_000_000 || ProcessInfo.processInfo.activeProcessorCount <= 4
    /* a restaurant tablet: a table number set by the admin, or a tablet-sized screen */
    var tabletMode: Bool { !Prefs.table.isEmpty || UIDevice.current.userInterfaceIdiom == .pad }

    private init() {
        vopt = parseJSON(Prefs.voptCache.or("{}")) as? JSON ?? [:]
        if !Prefs.menuCache.isEmpty { apply(Prefs.menuCache) }
    }

    @MainActor func refresh() async {
        let r = await Net.get(Net.docsUrl("or=(path.eq.settings/main,path.like.dishes/*)"))
        if r.ok && r.body.hasPrefix("[") { apply(r.body); Prefs.menuCache = r.body; offline = false }
        else { offline = dishes.isEmpty }
        loaded = true
        let v = await Net.get(Config.siteURL.absoluteString + "media/opt.json", supabase: false)
        if v.ok, let o = v.obj { vopt = o; Prefs.voptCache = v.body }
    }

    /* only settings/main (theme, sound, calls…): when the app comes back to the front */
    @MainActor func refreshSettings() async {
        let r = await Net.get(Net.docsUrl("path=eq.settings/main"))
        guard r.ok, let row = r.arr?.first, let d = row.o("data") else { return }
        settings = Settings(raw: d)
    }

    private func apply(_ body: String) {
        guard let rows = parseJSON(body) as? [JSON] else { return }
        var st: JSON? = nil
        var list: [Dish] = []
        for row in rows {
            let path = row.s("path")
            guard let data = row.o("data") else { continue }
            if path == "settings/main" { st = data }
            else if path.hasPrefix("dishes/") && !data.b("stop") { list.append(Dish.from(String(path.dropFirst(7)), data)) }   /* stop-list: hidden */
        }
        let apply = {
            if let st = st { self.settings = Settings(raw: st) }
            if list != self.dishes { self.dishes = list }
        }
        if Thread.isMainThread { apply() } else { DispatchQueue.main.async(execute: apply) }
    }

    /* dishes in menu order: category order from the admin panel, then each dish's own order */
    func ordered(_ dishes: [Dish], _ cats: [Cat]) -> [Dish] {
        var idx: [String: Int] = [:]; var byId: [String: Cat] = [:]
        for (i, c) in cats.enumerated() { idx[c.id] = i; byId[c.id] = c }
        return dishes.sorted { a, b in
            let ia = idx[a.cat] ?? 999, ib = idx[b.cat] ?? 999
            if ia != ib { return ia < ib }
            let sa = byId[a.cat]?.subIdx(a.sub) ?? 0, sb = byId[b.cat]?.subIdx(b.sub) ?? 0
            if sa != sb { return sa < sb }
            if a.order != b.order { return a.order < b.order }
            return a.name("uz") < b.name("uz")
        }
    }

    /* media id -> URL: the site's optimised copy if there is one, otherwise the original in Supabase storage.
       video sizes made by tools/opt_videos.py: 1080 (phones), "@m" 720 (tablets), "@s" 540 (weak devices) */
    func media(_ id: String, video: Bool = false) -> URL? {
        if id.isEmpty { return nil }
        let site = Config.siteURL.absoluteString
        if video {
            let order: [String] = light && !tabletMode ? [id + "@m", id + "@s"] : light ? [id + "@s", id + "@m"] : tabletMode ? [id + "@m"] : []
            for k in order { let v = vopt.s(k); if !v.isEmpty { return URL(string: site + v) } }
        }
        let v = vopt.s(id); if !v.isEmpty { return URL(string: site + v) }
        if id.hasPrefix("http") || id.hasPrefix("data:") { return URL(string: id) }
        if id.contains("/") { return URL(string: site + id) }
        let enc = id.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed.subtracting(CharacterSet(charactersIn: "/"))) ?? id
        return URL(string: Config.supabaseURL + "/storage/v1/object/public/uno-media/" + enc)
    }
    /* an optimised video copy has no sound */
    func videoSilent(_ id: String) -> Bool { vopt[id] != nil }
}

/* ---------- halls and events (afisha): docs halls/... and events/... ---------- */
final class Extra: ObservableObject {
    static let shared = Extra()
    struct Hall: Identifiable { let id: String; let raw: JSON
        var cap: Int { raw.i("cap") }; func name(_ l: String) -> String { raw.loc("name", l) }; func desc(_ l: String) -> String { raw.loc("desc", l) }; var img: String { raw.s("imgId") } }
    struct Ev: Identifiable { let id: String; let raw: JSON
        var date: String { raw.s("date") }; var time: String { raw.s("time") }
        func title(_ l: String) -> String { raw.loc("title", l) }; func text(_ l: String) -> String { raw.loc("text", l) }; var img: String { raw.s("imgId") } }
    @Published private(set) var halls: [Hall] = []
    @Published private(set) var events: [Ev] = []
    @Published private(set) var loaded = false

    @MainActor func load() async {
        let r = await Net.get(Net.docsUrl("or=(path.like.halls/*,path.like.events/*)"))
        guard r.ok, let a = r.arr else { return }
        let f = DateFormatter(); f.dateFormat = "yyyy-MM-dd"; f.locale = Locale(identifier: "en_US_POSIX"); f.timeZone = TimeZone(identifier: "Asia/Tashkent")
        let today = f.string(from: Date())
        var h: [Hall] = [], e: [Ev] = []
        for row in a {
            let p = row.s("path"); guard let d = row.o("data"), !d.b("hidden") else { continue }
            if p.hasPrefix("halls/") { h.append(Hall(id: String(p.dropFirst(6)), raw: d)) }
            else if p.hasPrefix("events/") && d.s("date") >= today { e.append(Ev(id: String(p.dropFirst(7)), raw: d)) }
        }
        halls = h.sorted { a, b in let oa = a.raw.d("order"), ob = b.raw.d("order"); return oa != ob ? oa < ob : a.cap > b.cap }
        events = Array(e.sorted { ($0.date + $0.time) < ($1.date + $1.time) }.prefix(12))
        loaded = true
    }
}

/* ---------- dish ratings and reviews (uno_ratings, uno_reviews_for, uno_review_add, uno_review_report) ---------- */
final class Reviews: ObservableObject {
    static let shared = Reviews()
    struct Sum { let avg: Double; let cnt: Int }
    struct Item: Identifiable { let id: Int64; let name: String; let stars: Int; let comment: String; let at: String; let mine: Bool; let author: String }
    struct Listing { let items: [Item]; let mine: Item?; let more: Bool; let last: Int64?; let at: Date }
    @Published var sums: [String: Sum] = [:]
    @Published var lists: [String: Listing] = [:]

    private init() {
        if let o = parseJSON(Prefs.rvSum.or("{}")) as? JSON {
            for (k, v) in o { if let x = v as? JSON { sums[k] = Sum(avg: x.d("avg"), cnt: x.i("cnt")) } }
        }
    }
    private func saveSums() { var o: JSON = [:]; for (k, v) in sums { o[k] = ["avg": v.avg, "cnt": v.cnt] }; Prefs.rvSum = jsonString(o) }

    @MainActor func loadSums() async {
        let r = await Net.rpc("uno_ratings"); guard r.ok, let a = r.arr else { return }
        var m: [String: Sum] = [:]
        for x in a { m[x.s("dish_id")] = Sum(avg: x.d("avg"), cnt: x.i("cnt")) }
        sums = m; saveSums()
    }
    /* on a shared tablet every guest is anonymous */
    private func device(_ tablet: Bool) -> Any { tablet ? NSNull() : Prefs.rvDevice }

    @MainActor func load(_ dish: String, tablet: Bool, more: Bool = false) async {
        let l = lists[dish]
        if !more, let l = l, Date().timeIntervalSince(l.at) < 60 { return }
        let before: Any = more ? (l?.last.map { NSNumber(value: $0) } ?? NSNull()) : NSNull()
        let r = await Net.rpc("uno_reviews_for", ["p_dish": dish, "p_device": device(tablet), "p_limit": 20, "p_before": before])
        guard r.ok, let a = r.arr else { if l == nil { lists[dish] = Listing(items: [], mine: nil, more: false, last: nil, at: Date()) }; return }
        var mine: Item? = nil; var items: [Item] = []
        for o in a {
            let it = Item(id: o.l("id"), name: o.s("name"), stars: o.i("stars"), comment: o.s("comment"), at: o.s("created_at"), mine: o.b("mine"), author: o.s("author"))
            if it.mine { mine = it } else { items.append(it) }
        }
        lists[dish] = Listing(items: (more ? (l?.items ?? []) : []) + items, mine: more ? l?.mine : mine, more: items.count >= 20,
                              last: items.last?.id ?? l?.last, at: Date())
    }
    /* "" when saved, otherwise the error key */
    @MainActor func send(_ dish: String, stars: Int, name: String, text: String, lang: String, tablet: Bool) async -> String {
        let r = await Net.rpc("uno_review_add", ["p_dish": dish, "p_device": Prefs.rvDevice, "p_stars": stars, "p_name": name.trimmed, "p_comment": text.trimmed, "p_lang": lang])
        if !r.ok { let m = r.message; return m.contains("too_many") ? "rvMany" : (m.contains("PGRST202") || m.contains("does not exist")) ? "rvSetup" : "sendFail" }
        if let o = r.obj { sums[dish] = Sum(avg: o.d("avg"), cnt: o.i("cnt")); saveSums() }
        if tablet { Prefs.rvDeviceReset() } else if !name.blank { Prefs.rvName = name.trimmed }
        lists[dish] = nil
        return ""
    }
    func report(_ id: Int64) async { _ = await Net.rpc("uno_review_report", ["p_id": id, "p_device": Prefs.rvDevice, "p_reason": "guest"]) }
}

/* ---------- news on the Profil tab (and the dot on its tab button) ---------- */
final class NewsStore: ObservableObject {
    static let shared = NewsStore()
    @Published private(set) var items: [News] = []
    @Published private(set) var failed = false
    @Published var seen: String = Prefs.newsSeen
    var key: String { items.first.map { $0.id + "|" + String(Int(($0.at ?? .distantPast).timeIntervalSince1970)) } ?? "" }
    var unseen: Bool { !key.isEmpty && seen != key }
    func markSeen() { Prefs.newsSeen = key; seen = key }

    @MainActor func load(_ lang: String) async {
        let r = await Net.get(Net.docsUrl("path=like.news/*"))
        if r.ok, let a = r.arr {
            let f = DateFormatter(); f.locale = Locale(identifier: "en_US_POSIX"); f.timeZone = TimeZone(identifier: "UTC"); f.dateFormat = "yyyy-MM-dd'T'HH:mm:ss"
            items = a.compactMap { row -> News? in
                guard let d = row.o("data"), !d.b("hidden") else { return nil }
                return News(id: row.s("path"), title: d.loc("title", lang), text: d.loc("text", lang), img: d.s("imgId"), at: f.date(from: String(d.s("at").prefix(19))))
            }.sorted { ($0.at ?? .distantPast) > ($1.at ?? .distantPast) }
            failed = false
        } else { failed = items.isEmpty }
    }
}

/* ---------- app-wide state: bottom tab, booking presets, cart ---------- */
final class AppNav: ObservableObject {
    static let shared = AppNav()
    @Published var tab = 0
    @Published var bookMode = 0              // 0 table, 1 banquet
    @Published var bookPreAt: Date? = nil
    @Published var bookPreOcc: Int? = nil
    @Published var detailOpen = false
    @Published var aiOpen = false            // the native UNO AI chat
    @Published var goDish: String? = nil     // a dish to show in the menu (from the AI chat)
    @Published var web: String? = nil        // staff web screen open: "admin" | "ai" | "waiter" | "att" | "kassa"
}

/* the cart is shared by the menu and the booking page (pre-order), like the web's S.cart */
final class Cart: ObservableObject {
    static let shared = Cart()
    @Published var items: [String: Int] = Prefs.cart
    func qty(_ id: String) -> Int { items[id] ?? 0 }
    func change(_ d: Dish, _ n: Int) {
        Sfx.play(n > 0 ? "add" : "remove")
        let q = qty(d.id) + n
        if q <= 0 { items[d.id] = nil } else { items[d.id] = q }
        Prefs.cart = items
    }
    func clear() { items = [:]; Prefs.cart = [:] }
    func lines(_ all: [Dish]) -> [CartLine] { all.filter { qty($0.id) > 0 }.map { CartLine(dish: $0, qty: qty($0.id)) } }
    func count(_ all: [Dish]) -> Int { lines(all).reduce(0) { $0 + $1.qty } }
    func subtotal(_ all: [Dish]) -> Int64 { lines(all).reduce(0) { $0 + $1.dish.price * Int64($1.qty) } }
}

/* ---------- formatting ---------- */
func num(_ n: Int64) -> String {
    let neg = n < 0; var s = String(abs(n)); var out = ""
    while s.count > 3 { out = " " + String(s.suffix(3)) + out; s = String(s.dropLast(3)) }
    return (neg ? "-" : "") + s + out
}
func fmtL(_ n: Int64, _ l: String) -> String { num(n) + " " + L.tr(l, "cur") }
/* header cart: 1 800 000 -> "1,8 mln so'm" */
func fmtShort(_ n: Int64, _ l: String) -> String {
    if n < 1_000_000 { return fmtL(n, l) }
    let v = (Double(n) / 1e5).rounded() / 10
    var s = v.truncatingRemainder(dividingBy: 1) != 0 ? String(format: "%.1f", v) : String(Int64(v))
    if l != "en" { s = s.replacingOccurrences(of: ".", with: ",") }
    return s + " " + (["uz": "mln", "ru": "млн", "en": "M"][l] ?? "mln") + " " + L.tr(l, "cur")
}
func dmy(_ iso: String) -> String { let p = iso.prefix(10).split(separator: "-"); return p.count == 3 ? "\(p[2]).\(p[1]).\(p[0])" : iso }
func appLocale(_ l: String) -> Locale { Locale(identifier: l == "ru" ? "ru_RU" : l == "en" ? "en_US" : "uz_Latn_UZ") }
func fmtDate(_ d: Date, _ pattern: String, _ l: String) -> String {
    let f = DateFormatter(); f.locale = appLocale(l); f.dateFormat = pattern; return f.string(from: d)
}
func isoDay(_ s: String) -> Date? { let f = DateFormatter(); f.locale = Locale(identifier: "en_US_POSIX"); f.dateFormat = "yyyy-MM-dd"; return f.date(from: String(s.prefix(10))) }
func longDay(_ iso: String, _ l: String) -> String { isoDay(iso).map { fmtDate($0, "d MMMM yyyy", l) } ?? dmy(iso) }

/* open a link / phone / share sheet from anywhere */
enum Ext {
    static func open(_ s: String) { if let u = URL(string: s) { UIApplication.shared.open(u) } }
    static func call() { open("tel:" + Config.phone) }
    static func share(_ text: String) {
        let vc = UIActivityViewController(activityItems: [text], applicationActivities: nil)
        guard let root = UIApplication.shared.connectedScenes.compactMap({ $0 as? UIWindowScene }).flatMap({ $0.windows }).first(where: { $0.isKeyWindow })?.rootViewController else { return }
        var top = root; while let p = top.presentedViewController { top = p }
        vc.popoverPresentationController?.sourceView = top.view
        vc.popoverPresentationController?.sourceRect = CGRect(x: top.view.bounds.midX, y: top.view.bounds.midY, width: 1, height: 1)
        top.present(vc, animated: true)
    }
    static var mapURL: String { "https://www.google.com/maps/search/?api=1&query=" + ("UNO Airways Restaurante, " + Config.address).addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed)! }
}
