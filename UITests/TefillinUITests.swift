import XCTest
import CoreLocation

final class TefillinUITests: XCTestCase {
    private var app = XCUIApplication()
    private let springboard = XCUIApplication(bundleIdentifier: "com.apple.springboard")

    override func setUp() { continueAfterFailure = false }

    /// reset: מצב נקי. today: יום רביעי רגיל, אלא אם נאמר אחרת.
    private func launch(reset: Bool = true, today: String = "2026-12-23", guide: Bool = false, offline: Bool = true) {
        app.launchEnvironment = ["UITEST_RESET": reset ? "1" : "0", "UITEST_NOW": today]
        if offline { app.launchEnvironment["UITEST_OFFLINE"] = "1" }
        app.launchArguments = guide ? [] : ["-seenGuide", "YES"]
        app.launch()
    }

    private func relaunch(today: String = "2026-12-23", guide: Bool = false) {
        sleep(1) // לתת ל-UserDefaults להישמר
        app.terminate()
        launch(reset: false, today: today, guide: guide)
    }

    private func shot(_ name: String) {
        let a = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        a.name = name
        a.lifetime = .keepAlways
        add(a)
    }

    private func audit(_ name: String) {
        shot(name)
        do {
            try app.performAccessibilityAudit { issue in
                print("AUDIT \(name): \(issue.compactDescription) | \(issue.element?.label ?? "-")")
                return true // מדווחים, לא מפילים
            }
        } catch { print("AUDIT \(name): failed to run \(error)") }
    }

    private func text(_ part: String) -> XCUIElement {
        // iOS עוטף ערכים משובצים בתווי כיווניות נסתרים (U+2068/2069)
        let chars = part.map { NSRegularExpression.escapedPattern(for: String($0)) }.joined(separator: "\\p{Cf}*")
        return app.staticTexts.matching(NSPredicate(format: "label MATCHES %@", "(?s).*" + chars + ".*")).firstMatch
    }

    private func has(_ part: String, _ wait: TimeInterval = 15) -> Bool { text(part).waitForExistence(timeout: wait) }

    private func reveal(_ e: XCUIElement, _ name: String) {
        XCTAssertTrue(e.waitForExistence(timeout: 15), "missing \(name)")
        for _ in 0..<6 where !e.isHittable { app.swipeUp() }
    }

    private func tap(_ label: String) {
        let button = app.buttons[label].firstMatch
        reveal(button, label)
        button.tap()
    }

    private func tab(_ name: String) { app.tabBars.buttons[name].tap() }

    private var streak: String { app.staticTexts["streak"].label }

    private func allow() {
        for label in ["Allow While Using App", "Allow", "אישור", "לאשר", "בעת השימוש באפליקציה"] {
            let b = springboard.buttons[label]
            if b.waitForExistence(timeout: label == "Allow While Using App" ? 6 : 1) { b.tap(); return }
        }
    }

    func testGuideShowsOnceAndCanReopen() {
        launch(guide: true)
        XCTAssertTrue(has("לא מפספסים יום"))
        audit("0-guide")
        tap("הבא")
        XCTAssertTrue(has("נגיעה אחת"))
        tap("הבא")
        XCTAssertTrue(has("תזכורות, אם תרצו"))
        tap("מתחילים")
        XCTAssertTrue(app.buttons["הנחתי תפילין ✓"].waitForExistence(timeout: 10))
        relaunch(guide: true)
        XCTAssertTrue(app.buttons["הנחתי תפילין ✓"].waitForExistence(timeout: 10))
        XCTAssertFalse(text("לא מפספסים יום").exists, "guide must not return after relaunch")
        tap("איך זה עובד")
        XCTAssertTrue(has("לא מפספסים יום"))
        tap("דלג")
        XCTAssertTrue(app.buttons["הנחתי תפילין ✓"].waitForExistence(timeout: 10))
    }

    func testMarkSurvivesRelaunchAndUndo() {
        launch()
        XCTAssertTrue(app.buttons["הנחתי תפילין ✓"].waitForExistence(timeout: 15))
        XCTAssertEqual(streak, "0")
        XCTAssertTrue(app.buttons["הנחתי תפילין ✓"].isHittable, "main button must be visible without scrolling")
        audit("1-today")
        tap("הנחתי תפילין ✓")
        XCTAssertTrue(has("הנחתם היום"))
        XCTAssertEqual(streak, "1")
        audit("2-done")
        relaunch()
        XCTAssertTrue(has("הנחתם היום"), "the mark was not saved")
        XCTAssertEqual(streak, "1")
        // למחרת הרצף נשמר, והיום עוד לא סומן
        relaunch(today: "2026-12-24")
        XCTAssertTrue(app.buttons["הנחתי תפילין ✓"].waitForExistence(timeout: 10))
        XCTAssertEqual(streak, "1")
        tap("הנחתי תפילין ✓")
        XCTAssertEqual(streak, "2")
        tap("ביטול הסימון")
        XCTAssertTrue(app.buttons["הנחתי תפילין ✓"].waitForExistence(timeout: 5))
        XCTAssertEqual(streak, "1")
    }

    func testShabbatHasNoButton() {
        launch(today: "2026-12-26")
        XCTAssertTrue(has("היום שבת"))
        XCTAssertFalse(app.buttons["הנחתי תפילין ✓"].exists)
        audit("3-shabbat")
    }

    /// התפריט נפתח לפעמים בסופו, והקשה בזמן האנימציה הולכת לאיבוד: גוללים בתוך התפריט, ומקישים עד שהשורה מציגה את העיר
    private func chooseTelAviv() {
        let city = app.buttons["תל אביב"].firstMatch
        let chosen = app.buttons.containing(NSPredicate(format: "label CONTAINS %@ AND label CONTAINS %@", "עיר", "תל אביב")).firstMatch
        sleep(1)
        for _ in 0..<10 where !(city.exists && city.isHittable) {
            app.coordinate(withNormalizedOffset: CGVector(dx: 0.25, dy: 0.3))
                .press(forDuration: 0.05, thenDragTo: app.coordinate(withNormalizedOffset: CGVector(dx: 0.25, dy: 0.65)))
        }
        for _ in 0..<3 {
            if city.exists && city.isHittable { city.tap() }
            if chosen.waitForExistence(timeout: 4) { return }
        }
        XCTFail("city was not chosen from the menu")
    }

    func testCityAndSettingsSurviveRelaunch() {
        launch()
        XCTAssertTrue(has("שקיעה בירושלים"))
        tab("הגדרות")
        let picker = app.buttons.containing(NSPredicate(format: "label CONTAINS %@", "ירושלים")).firstMatch
        XCTAssertTrue(picker.waitForExistence(timeout: 10))
        picker.tap()
        chooseTelAviv()
        let morning = app.switches["תזכורת בבוקר"]
        XCTAssertTrue(morning.waitForExistence(timeout: 10))
        XCTAssertEqual(app.datePickers.count, 1)
        morning.switches.firstMatch.exists ? morning.switches.firstMatch.tap() : morning.tap()
        XCTAssertTrue(app.datePickers.firstMatch.waitForNonExistence(timeout: 5), "time picker should hide")
        audit("4-settings")
        relaunch()
        XCTAssertTrue(has("שקיעה בתל אביב"))
        tab("הגדרות")
        XCTAssertTrue(app.switches["תזכורת בבוקר"].waitForExistence(timeout: 10))
        XCTAssertEqual(app.switches["תזכורת בבוקר"].value as? String, "0")
        XCTAssertEqual(app.datePickers.count, 0)
        tab("היום")
        XCTAssertTrue(app.buttons["הנחתי תפילין ✓"].waitForExistence(timeout: 10))
    }

    func testMyLocation() {
        XCUIDevice.shared.location = XCUILocation(location: CLLocation(latitude: 29.557, longitude: 34.952))
        launch()
        tab("הגדרות")
        tap("לפי המיקום שלי")
        allow()
        XCTAssertTrue(app.buttons.containing(NSPredicate(format: "label CONTAINS %@", "המיקום שלי")).element(boundBy: 1)
            .waitForExistence(timeout: 20) || has("המיקום שלי", 5), "location not applied")
        tab("היום")
        XCTAssertTrue(has("שקיעה בהמיקום שלי") || has("שקיעה ב"), "no sunset line")
        relaunch()
        XCTAssertTrue(has("המיקום שלי"), "location was not saved")
        // עיר שנבחרה אחרי מתן הרשאת מיקום לא נדרסת בפתיחה הבאה
        tab("הגדרות")
        let picker = app.buttons.containing(NSPredicate(format: "label CONTAINS %@", "המיקום שלי")).firstMatch
        XCTAssertTrue(picker.waitForExistence(timeout: 10))
        picker.tap()
        chooseTelAviv()
        relaunch()
        sleep(3) // אם המיקום היה דורס, זה היה קורה עכשיו
        XCTAssertTrue(has("שקיעה בתל אביב"), "chosen city was overwritten by location")
    }

    func testEnableReminders() {
        launch()
        let button = app.buttons["להפעיל תזכורות"]
        // ההרשאה נשמרת בסימולטור בין בדיקות; בהרצה ראשונה הכפתור קיים
        guard button.waitForExistence(timeout: 8) else { return }
        reveal(button, "להפעיל תזכורות")
        button.tap()
        allow()
        XCTAssertTrue(button.waitForNonExistence(timeout: 10), "button should disappear after allowing")
        relaunch()
        XCTAssertTrue(app.buttons["הנחתי תפילין ✓"].waitForExistence(timeout: 10))
        XCTAssertFalse(app.buttons["להפעיל תזכורות"].waitForExistence(timeout: 3))
    }

    func testOrderPageLoadsFromSite() {
        launch(offline: false) // טעינה אמיתית של הדף; מדידה וסטטיסטיקה חסומות בווים
        tab("הסדר")
        let step = app.webViews.staticTexts.containing(NSPredicate(format: "label CONTAINS %@", "תפילין של יד")).firstMatch
        XCTAssertTrue(step.waitForExistence(timeout: 60), "order page did not load")
        audit("5-order")
        tab("היום")
        XCTAssertTrue(app.buttons["הנחתי תפילין ✓"].waitForExistence(timeout: 10))
    }

    func testOrderPageOffline() {
        launch()
        tab("הסדר")
        XCTAssertTrue(has("אין חיבור לרשת", 40), "offline must show a message, not a blank screen")
        audit("6-offline")
        tap("לנסות שוב")
        XCTAssertTrue(has("אין חיבור לרשת", 40))
    }
}
