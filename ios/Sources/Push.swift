import UIKit
import UserNotifications
import FirebaseCore
import FirebaseMessaging

/* Push through Firebase: new dishes and news to everyone, the day's rotation only to a waiter (the waiter page tells the app
   its session, so the server knows which waiter this phone belongs to). Without GoogleService-Info.plist nothing happens. */
final class PushManager: NSObject, MessagingDelegate {
    static let shared = PushManager()
    private var started = false
    private var fcmToken: String?

    var enabled: Bool { Bundle.main.path(forResource: "GoogleService-Info", ofType: "plist") != nil }

    func start(_ app: UIApplication) {
        guard enabled, !started else { return }
        started = true
        FirebaseApp.configure()
        Messaging.messaging().delegate = self
        UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound, .badge]) { _, _ in
            DispatchQueue.main.async { app.registerForRemoteNotifications() }
        }
    }

    func setAPNs(_ token: Data) {
        guard started else { return }
        Messaging.messaging().apnsToken = token
    }

    func messaging(_ messaging: Messaging, didReceiveRegistrationToken token: String?) {
        guard let t = token, !t.isEmpty else { return }
        fcmToken = t
        register()
    }

    /* the waiter page (ofitsiant.html) logs in or out */
    func setWaiter(_ token: String) {
        UserDefaults.standard.set(token, forKey: "uno_waiter_token")
        register()
    }

    func register() {
        guard let t = fcmToken else { return }
        let waiter = UserDefaults.standard.string(forKey: "uno_waiter_token") ?? ""
        let lang = LangStore.shared.lang == "ru" ? "ru" : "uz"
        let body: [String: Any] = [
            "p_token": t, "p_platform": "ios",
            "p_device": UIDevice.current.identifierForVendor?.uuidString ?? "",
            "p_mode": waiter.isEmpty ? "guest" : "waiter", "p_waiter": waiter, "p_lang": lang,
        ]
        guard let url = URL(string: Config.supabaseURL + "/rest/v1/rpc/uno_push_register"),
              let data = try? JSONSerialization.data(withJSONObject: body) else { return }
        var r = URLRequest(url: url); r.httpMethod = "POST"; r.httpBody = data; r.timeoutInterval = 15
        r.setValue("application/json", forHTTPHeaderField: "Content-Type")
        r.setValue(Config.supabaseKey, forHTTPHeaderField: "apikey")
        r.setValue("Bearer " + Config.supabaseKey, forHTTPHeaderField: "Authorization")
        URLSession.shared.dataTask(with: r).resume()
    }
}
