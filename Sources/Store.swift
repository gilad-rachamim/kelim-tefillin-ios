import Foundation
import UserNotifications
import CoreLocation

struct City: Identifiable, Hashable {
    let name: String; let lat: Double; let lon: Double
    var id: String { name }
    static let all = [
        City(name: "ירושלים", lat: 31.778, lon: 35.235), City(name: "תל אביב", lat: 32.08, lon: 34.78),
        City(name: "חיפה", lat: 32.79, lon: 34.99), City(name: "באר שבע", lat: 31.25, lon: 34.79),
        City(name: "פתח תקווה", lat: 32.09, lon: 34.88), City(name: "ראשון לציון", lat: 31.97, lon: 34.79),
        City(name: "נתניה", lat: 32.32, lon: 34.85), City(name: "אשדוד", lat: 31.8, lon: 34.65),
        City(name: "אשקלון", lat: 31.67, lon: 34.57), City(name: "בני ברק", lat: 32.08, lon: 34.83),
        City(name: "מודיעין", lat: 31.9, lon: 35.0), City(name: "בית שמש", lat: 31.71, lon: 35.0),
        City(name: "צפת", lat: 32.965, lon: 35.496), City(name: "טבריה", lat: 32.79, lon: 35.53),
        City(name: "אילת", lat: 29.557, lon: 34.952), City(name: "חברון וקריית ארבע", lat: 31.53, lon: 35.1),
        City(name: "קריית שמונה", lat: 33.2, lon: 35.57), City(name: "עפולה", lat: 32.6, lon: 35.29),
    ]
}

/// ההגדרות וסימוני "הנחתי" – נשמרים רק בטלפון. התזכורות הן התראות מקומיות.
final class Store: NSObject, ObservableObject, CLLocationManagerDelegate, UNUserNotificationCenterDelegate {
    private let d = UserDefaults.standard
    private let locator = CLLocationManager()
    private var wantsLocation = false // המשתמש ביקש "לפי המיקום שלי" ועוד לא קיבלנו

    @Published var place: String { didSet { d.set(place, forKey: "place"); changed() } }
    @Published var morningOn: Bool { didSet { d.set(morningOn, forKey: "morningOn"); changed() } }
    @Published var morning: Date { didSet { d.set(morning, forKey: "morning"); changed() } }
    @Published var before: Int { didSet { d.set(before, forKey: "before"); changed() } }
    @Published var moedOn: Bool { didSet { d.set(moedOn, forKey: "moedOn"); changed() } }
    @Published var done: [String: String] { didSet { d.set(done, forKey: "done"); changed() } }
    @Published var notificationsAllowed = false
    private var lat: Double
    private var lon: Double

    override init() {
        place = d.string(forKey: "place") ?? "ירושלים"
        morningOn = d.object(forKey: "morningOn") as? Bool ?? true
        morning = d.object(forKey: "morning") as? Date
            ?? Calendar.current.date(bySettingHour: 7, minute: 30, second: 0, of: appNow())!
        before = d.object(forKey: "before") as? Int ?? 30
        moedOn = d.bool(forKey: "moedOn")
        done = d.dictionary(forKey: "done") as? [String: String] ?? [:]
        lat = d.object(forKey: "lat") as? Double ?? 31.778
        lon = d.object(forKey: "lon") as? Double ?? 35.235
        super.init()
        locator.delegate = self
        locator.desiredAccuracy = kCLLocationAccuracyKilometer
        let center = UNUserNotificationCenter.current()
        center.delegate = self
        center.setNotificationCategories([UNNotificationCategory(identifier: "remind",
            actions: [UNNotificationAction(identifier: "done", title: "הנחתי ✓")], intentIdentifiers: [])])
    }

    func key(_ date: Date) -> String {
        let c = Calendar(identifier: .gregorian).dateComponents([.year, .month, .day], from: date)
        return String(format: "%04d-%02d-%02d", c.year!, c.month!, c.day!)
    }

    func skip(_ date: Date) -> Bool { let k = Luach.kind(date); return k.off || (k.moed && !moedOn) }
    func sunset(_ date: Date) -> Date? { Sun.sunset(date, lat: lat, lon: lon) }
    func day(_ offset: Int) -> Date { Calendar.current.date(byAdding: .day, value: offset, to: appNow())! }

    func markDone() {
        let f = DateFormatter(); f.dateFormat = "HH:mm"
        done[key(appNow())] = f.string(from: appNow())
    }
    func unmark() { done[key(appNow())] = nil }

    /// רצף ימים; שבתות וחגים לא שוברים אותו.
    var streak: Int {
        var i = done[key(appNow())] == nil ? -1 : 0
        var n = 0
        while i > -400 {
            let date = day(i)
            if !skip(date) {
                if done[key(date)] == nil { break }
                n += 1
            }
            i -= 1
        }
        return n
    }

    func choose(_ city: City) {
        wantsLocation = false
        lat = city.lat; lon = city.lon
        d.set(lat, forKey: "lat"); d.set(lon, forKey: "lon")
        place = city.name
    }

    func useMyLocation() {
        wantsLocation = true
        locator.requestWhenInUseAuthorization()
        locator.requestLocation()
    }

    func locationManager(_ m: CLLocationManager, didUpdateLocations l: [CLLocation]) {
        // תשובה שהגיעה אחרי שנבחרה עיר לא דורסת את הבחירה
        guard wantsLocation || place == "המיקום שלי", let c = l.last?.coordinate else { return }
        wantsLocation = false
        lat = c.latitude; lon = c.longitude
        d.set(lat, forKey: "lat"); d.set(lon, forKey: "lon")
        place = "המיקום שלי"
    }
    func locationManager(_ m: CLLocationManager, didFailWithError error: Error) {}
    func locationManagerDidChangeAuthorization(_ m: CLLocationManager) {
        // מרעננים מיקום רק למי שבחר בו; אחרת העיר שנבחרה הייתה נדרסת בכל פתיחה
        if m.authorizationStatus == .authorizedWhenInUse && (wantsLocation || place == "המיקום שלי") { m.requestLocation() }
    }

    func askNotifications() {
        UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound]) { ok, _ in
            DispatchQueue.main.async { self.notificationsAllowed = ok; self.changed() }
        }
    }

    struct Planned { let id: String; let at: Date; let title: String; let body: String }

    /// מה צריך להתריע ב-30 הימים הקרובים: בלי שבתות וחגים, ובלי יום שכבר סומן.
    func plan() -> [Planned] {
        var out: [Planned] = []
        for i in 0..<30 {
            let date = day(i)
            if skip(date) || done[key(date)] != nil { continue }
            if morningOn {
                let t = Calendar.current.dateComponents([.hour, .minute], from: morning)
                if let at = Calendar.current.date(bySettingHour: t.hour!, minute: t.minute!, second: 0, of: date) {
                    out.append(Planned(id: "m\(i)", at: at, title: "זמן להניח תפילין", body: "בוקר טוב! לחיצה ארוכה לסימון \"הנחתי\"."))
                }
            }
            if let ss = sunset(date) {
                out.append(Planned(id: "s\(i)", at: ss.addingTimeInterval(Double(-before * 60)), title: "עוד לא סימנתם תפילין", body: "השקיעה בעוד \(before) דקות."))
            }
        }
        return out.filter { $0.at > appNow() }
    }

    /// אייפון שומר עד 64 התראות ממתינות: מתזמנים 30 יום קדימה, ומרעננים בכל פתיחה.
    func changed() {
        let center = UNUserNotificationCenter.current()
        center.removeAllPendingNotificationRequests()
        for p in plan() {
            let c = UNMutableNotificationContent()
            c.title = p.title; c.body = p.body; c.sound = .default; c.categoryIdentifier = "remind"
            let when = Calendar.current.dateComponents([.year, .month, .day, .hour, .minute], from: p.at)
            center.add(UNNotificationRequest(identifier: p.id, content: c,
                trigger: UNCalendarNotificationTrigger(dateMatching: when, repeats: false)))
        }
    }

    func userNotificationCenter(_ center: UNUserNotificationCenter, didReceive response: UNNotificationResponse,
                                withCompletionHandler handler: @escaping () -> Void) {
        if response.actionIdentifier == "done" { DispatchQueue.main.async { self.markDone(); handler() } } else { handler() }
    }

    func userNotificationCenter(_ center: UNUserNotificationCenter, willPresent notification: UNNotification,
                                withCompletionHandler handler: @escaping (UNNotificationPresentationOptions) -> Void) {
        handler([.banner, .sound])
    }
}
