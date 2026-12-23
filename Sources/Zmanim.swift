import Foundation

/// זמני שמש לפי נוסחאות NOAA (כמו באפליקציית האנדרואיד ובאתר). עובד בלי רשת.
enum Sun {
    private static func rad(_ d: Double) -> Double { d * .pi / 180 }
    private static func deg(_ r: Double) -> Double { r * 180 / .pi }

    private static func solar(_ t: Double) -> (eq: Double, decl: Double) {
        let l0 = (280.46646 + t * (36000.76983 + t * 0.0003032)).truncatingRemainder(dividingBy: 360)
        let m = 357.52911 + t * (35999.05029 - 0.0001537 * t)
        let e = 0.016708634 - t * (0.000042037 + 0.0000001267 * t)
        let c = sin(rad(m)) * (1.914602 - t * (0.004817 + 0.000014 * t))
            + sin(rad(2 * m)) * (0.019993 - 0.000101 * t) + sin(rad(3 * m)) * 0.000289
        let omega = 125.04 - 1934.136 * t
        let appLong = l0 + c - 0.00569 - 0.00478 * sin(rad(omega))
        let meanObliq = 23 + (26 + (21.448 - t * (46.815 + t * (0.00059 - t * 0.001813))) / 60) / 60
        let obliq = meanObliq + 0.00256 * cos(rad(omega))
        let decl = asin(sin(rad(obliq)) * sin(rad(appLong)))
        let y = pow(tan(rad(obliq) / 2), 2)
        let a = y * sin(2 * rad(l0)) - 2 * e * sin(rad(m)) + 4 * e * y * sin(rad(m)) * cos(2 * rad(l0))
        let eq = 4 * deg(a - 0.5 * y * y * sin(4 * rad(l0)) - 1.25 * e * e * sin(2 * rad(m)))
        return (eq, decl)
    }

    /// שקיעה בגובה פני הים (90°50′) בתאריך האזרחי של day.
    static func sunset(_ day: Date, lat: Double, lon: Double) -> Date? {
        var utc = Calendar(identifier: .gregorian)
        utc.timeZone = TimeZone(identifier: "UTC")!
        let parts = Calendar(identifier: .gregorian).dateComponents([.year, .month, .day], from: day)
        guard let midnight = utc.date(from: parts) else { return nil }
        let jd0 = midnight.timeIntervalSince1970 / 86400 + 2440587.5
        var minutes = 720 - 4 * lon
        for _ in 0..<3 {
            let s = solar((jd0 + minutes / 1440 - 2451545) / 36525)
            let cosHa = cos(rad(90.833)) / (cos(rad(lat)) * cos(s.decl)) - tan(rad(lat)) * tan(s.decl)
            if cosHa < -1 || cosHa > 1 { return nil }
            minutes = 720 - 4 * lon - s.eq + 4 * deg(acos(cosHa))
        }
        return midnight.addingTimeInterval(minutes * 60)
    }
}

/// לוח עברי (ארץ ישראל, יום טוב אחד).
enum Luach {
    struct Day { var off = false; var moed = false; var name = "" }

    static func kind(_ date: Date) -> Day {
        let heb = Calendar(identifier: .hebrew)
        let weekday = Calendar(identifier: .gregorian).component(.weekday, from: date)
        if weekday == 7 { return Day(off: true, name: "שבת") }
        // מספרי החודשים של Foundation: תשרי=1, ניסן=8, סיוון=10, אב=12
        let c = heb.dateComponents([.month, .day], from: date)
        switch (c.month ?? 0, c.day ?? 0) {
        case (1, 1), (1, 2): return Day(off: true, name: "ראש השנה")
        case (1, 10): return Day(off: true, name: "יום כיפור")
        case (1, 15): return Day(off: true, name: "סוכות")
        case (1, 16...21): return Day(moed: true, name: "חול המועד סוכות")
        case (1, 22): return Day(off: true, name: "שמיני עצרת")
        case (8, 15): return Day(off: true, name: "פסח")
        case (8, 16...20): return Day(moed: true, name: "חול המועד פסח")
        case (8, 21): return Day(off: true, name: "שביעי של פסח")
        case (10, 6): return Day(off: true, name: "שבועות")
        default: return Day()
        }
    }

    static func hebrewDate(_ date: Date) -> String {
        let f = DateFormatter()
        f.calendar = Calendar(identifier: .hebrew)
        f.locale = Locale(identifier: "he_IL@calendar=hebrew")
        f.dateStyle = .long
        return f.string(from: date)
    }
}
