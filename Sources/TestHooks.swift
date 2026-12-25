import Foundation
import UserNotifications
import WebKit
import Network

/// ווים לבדיקות אוטומטיות. בבנייה של אפל (Release) אין להם שום השפעה.
enum TestHooks {
#if DEBUG
    /// "היום" קבוע לבדיקות (שבת/חג משנים את המסך). UITEST_NOW = yyyy-MM-dd
    static var now: Date? = date(ProcessInfo.processInfo.environment["UITEST_NOW"])

    static func date(_ s: String?) -> Date? {
        guard let s else { return nil }
        let f = DateFormatter(); f.locale = Locale(identifier: "en_US_POSIX"); f.dateFormat = "yyyy-MM-dd HH:mm"
        return f.date(from: s + " 12:00")
    }

    static var cacheCleared = false

    static func reset() {
        guard ProcessInfo.processInfo.environment["UITEST_RESET"] == "1", let id = Bundle.main.bundleIdentifier else { return }
        UserDefaults.standard.removePersistentDomain(forName: id)
        UNUserNotificationCenter.current().removeAllPendingNotificationRequests()
    }
#else
    static func reset() {}
#endif

    /// טוען את הדף. בבדיקות: בלי רשת (UITEST_OFFLINE), או בלי שום מדידה וסטטיסטיקה.
    static func load(_ web: WKWebView, _ request: URLRequest) {
#if DEBUG
        let env = ProcessInfo.processInfo.environment
        if env["UITEST_OFFLINE"] == "1" {
            web.configuration.websiteDataStore.proxyConfigurations =
                [ProxyConfiguration(httpCONNECTProxy: .hostPort(host: "127.0.0.1", port: 1))]
            // "בלי רשת" צריך להיות גם בלי מטמון, אחרת דף שנטען בבדיקה קודמת מוצג ממנו
            if !cacheCleared {
                cacheCleared = true
                web.configuration.websiteDataStore.removeData(ofTypes: WKWebsiteDataStore.allWebsiteDataTypes(),
                                                              modifiedSince: .distantPast) { load(web, request) }
                return
            }
        }
        if env["UITEST_RESET"] != nil {
            let blocked = ["googletagmanager", "google-analytics", "doubleclick", "workers\\\\.dev", "script\\\\.google", "track\\\\.js", "vercel"]
            let rules = "[" + blocked.map { "{\"trigger\":{\"url-filter\":\"\($0)\"},\"action\":{\"type\":\"block\"}}" }.joined(separator: ",") + "]"
            WKContentRuleListStore.default().compileContentRuleList(forIdentifier: "uitest", encodedContentRuleList: rules) { list, _ in
                guard let list else { return } // בלי החסימה לא טוענים, כדי לא לשלוח כלום
                web.configuration.userContentController.add(list)
                web.load(request)
            }
            return
        }
#endif
        web.load(request)
    }
}

/// הרגע הנוכחי (בבדיקות אפשר לקבע תאריך).
func appNow() -> Date {
#if DEBUG
    if let d = TestHooks.now { return d }
#endif
    return Date()
}
