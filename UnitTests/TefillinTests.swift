import XCTest
@testable import Tefillin

final class TefillinTests: XCTestCase {
    private func day(_ s: String) -> Date { TestHooks.date(s)! }

    /// Store נקי שה"היום" שלו קבוע
    private func store(today: String) -> Store {
        TestHooks.now = day(today)
        UserDefaults.standard.removePersistentDomain(forName: Bundle.main.bundleIdentifier!)
        return Store()
    }

    override func tearDown() {
        TestHooks.now = nil
        UserDefaults.standard.removePersistentDomain(forName: Bundle.main.bundleIdentifier!)
    }

    func testStoreRequirements() {
        let info = Bundle.main.infoDictionary ?? [:]
        XCTAssertFalse((info["CFBundleDisplayName"] as? String ?? "").isEmpty)
        // אפל דוחה העלאה בלי ארבעת הכיוונים
        XCTAssertEqual((info["UISupportedInterfaceOrientations"] as? [String])?.count, 4)
        XCTAssertNotNil(info["NSLocationWhenInUseUsageDescription"])
    }

    func testShabbatAndHolidays() {
        let off = ["2026-12-26", "2026-09-13", "2026-09-21", "2027-04-22", "2027-04-28", "2027-06-11"]
        for d in off { XCTAssertTrue(Luach.kind(day(d)).off, "\(d) should be a day without tefillin") }
        for d in ["2026-09-28", "2027-04-25"] {
            XCTAssertTrue(Luach.kind(day(d)).moed, "\(d) should be chol hamoed")
            XCTAssertFalse(Luach.kind(day(d)).off)
        }
        for d in ["2026-12-24", "2027-04-21", "2027-04-29", "2026-09-22"] {
            XCTAssertFalse(Luach.kind(day(d)).off || Luach.kind(day(d)).moed, "\(d) is a weekday")
        }
    }

    func testJerusalemSunset() throws {
        var utc = Calendar(identifier: .gregorian); utc.timeZone = TimeZone(identifier: "UTC")!
        func minutes(_ d: String) throws -> Int {
            let c = utc.dateComponents([.hour, .minute], from: try XCTUnwrap(Sun.sunset(day(d), lat: 31.778, lon: 35.235)))
            return c.hour! * 60 + c.minute!
        }
        // ירושלים: כ-16:43 בדצמבר (UTC+2) וכ-19:47 ביוני (UTC+3)
        XCTAssertEqual(Double(try minutes("2026-12-24")), 14 * 60 + 43, accuracy: 6)
        XCTAssertEqual(Double(try minutes("2027-06-22")), 16 * 60 + 48, accuracy: 6)
    }

    func testStreakSkipsShabbat() {
        // יום ראשון 27.12: חמישי, שישי, ראשון סומנו; שבת לא שוברת
        let s = store(today: "2026-12-27")
        s.done = ["2026-12-24": "07:00", "2026-12-25": "07:00", "2026-12-27": "07:00"]
        XCTAssertEqual(s.streak, 3)
        s.unmark()
        XCTAssertEqual(s.streak, 2, "today not marked yet must not break the streak")
        s.done = ["2026-12-23": "07:00"]
        XCTAssertEqual(s.streak, 0, "a missed weekday breaks the streak")
    }

    func testMarkAndSettingsAreSaved() {
        let s = store(today: "2026-12-23")
        s.markDone()
        s.choose(City.all[1])
        s.before = 60
        s.morningOn = false
        let again = Store()
        XCTAssertNotNil(again.done["2026-12-23"])
        XCTAssertEqual(again.place, City.all[1].name)
        XCTAssertEqual(again.before, 60)
        XCTAssertFalse(again.morningOn)
    }

    func testReminderPlan() {
        let s = store(today: "2026-12-23")
        var plan = s.plan()
        XCTAssertLessThanOrEqual(plan.count, 64, "iOS keeps only 64 pending notifications")
        XCTAssertFalse(plan.isEmpty)
        XCTAssertFalse(plan.contains { Luach.kind($0.at).off }, "no reminders on Shabbat")
        XCTAssertTrue(plan.contains { $0.id == "s0" }, "today's sunset reminder")
        s.markDone()
        plan = s.plan()
        XCTAssertFalse(plan.contains { $0.id == "s0" }, "marked day gets no reminder")
        s.morningOn = false
        XCTAssertFalse(s.plan().contains { $0.id.hasPrefix("m") })
        s.before = 90
        let sunset = s.sunset(s.day(1))!
        XCTAssertEqual(s.plan().first { $0.id == "s1" }?.at, sunset.addingTimeInterval(-90 * 60))
    }
}
