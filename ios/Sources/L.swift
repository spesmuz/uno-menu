import Foundation
import Combine

/* The language chosen in the menu (UZ / RU / EN); the phone's language until the guest picks one */
final class LangStore: ObservableObject {
    static let shared = LangStore()
    private static let key = "uno.lang"
    @Published private(set) var lang: String

    private init() {
        if let s = UserDefaults.standard.string(forKey: LangStore.key), ["uz", "ru", "en"].contains(s) {
            lang = s
        } else {
            let p = (Locale.preferredLanguages.first ?? "uz").lowercased()
            lang = p.hasPrefix("ru") ? "ru" : "uz"
        }
    }

    func set(_ l: String) {
        let v = l.lowercased()
        guard ["uz", "ru", "en"].contains(v) else { return }
        let apply = {
            UserDefaults.standard.set(v, forKey: LangStore.key)
            if self.lang != v { self.lang = v }
        }
        if Thread.isMainThread { apply() } else { DispatchQueue.main.async(execute: apply) }
    }
}

/* App texts (the same dictionary as the Android app) */
enum L {
    static var lang: String { LangStore.shared.lang }
    static var locale: Locale { Locale(identifier: lang == "uz" ? "uz_Latn_UZ" : lang) }
    static func t(_ k: String) -> String { I18n.t(lang, k) }
    static func tr(_ lang: String, _ k: String) -> String { I18n.t(lang, k) }
}
