import SwiftUI
import WebKit
import UserNotifications

let gold = Color(red: 0.83, green: 0.69, blue: 0.35)
let ink = Color(red: 0.06, green: 0.11, blue: 0.11)

@main
struct TefillinApp: App {
    @StateObject private var store = Store()
    @Environment(\.scenePhase) private var phase
    @AppStorage("seenGuide") private var seenGuide = false

    init() { TestHooks.reset() }

    var body: some Scene {
        WindowGroup {
            TabView {
                TodayView().tabItem { Label("היום", systemImage: "sun.max") }
                OrderView().tabItem { Label("הסדר", systemImage: "book") }
                SettingsView().tabItem { Label("הגדרות", systemImage: "gearshape") }
            }
            .fullScreenCover(isPresented: Binding(get: { !seenGuide }, set: { seenGuide = !$0 })) {
                GuideView { seenGuide = true }
                    .environment(\.layoutDirection, .rightToLeft)
                    .preferredColorScheme(.dark).tint(gold)
            }
            .environmentObject(store)
            .environment(\.layoutDirection, .rightToLeft)
            .environment(\.locale, Locale(identifier: "he_IL"))
            .tint(gold)
            .preferredColorScheme(.dark)
            .onChange(of: phase) { _, p in if p == .active { store.objectWillChange.send(); store.changed() } }
        }
    }
}

struct TodayView: View {
    @EnvironmentObject var store: Store
    @AppStorage("seenGuide") private var seenGuide = false

    var body: some View {
        let today = appNow()
        let kind = Luach.kind(today)
        let doneAt = store.done[store.key(today)]
        ScrollView {
            VStack(spacing: 18) {
                HStack {
                    Spacer()
                    Button { seenGuide = false } label: { Image(systemName: "questionmark.circle").font(.title2) }
                        .accessibilityLabel("איך זה עובד")
                }
                Text(Luach.hebrewDate(today)).font(.title2.bold()).foregroundStyle(gold)
                if let ss = store.sunset(today) {
                    Text("שקיעה ב\(store.place): \(ss.formatted(date: .omitted, time: .shortened))").font(.headline)
                }
                if store.skip(today) {
                    Text("היום \(kind.name). לא מניחים תפילין.").font(.title3)
                } else if let doneAt {
                    Label("הנחתם היום ב-\(doneAt). יישר כוח!", systemImage: "checkmark.seal.fill")
                        .font(.title3.bold()).foregroundStyle(.green)
                    Button("ביטול הסימון") { store.unmark() }
                } else {
                    Button { store.markDone() } label: {
                        Text("הנחתי תפילין ✓").font(.title.bold()).frame(maxWidth: .infinity, minHeight: 90)
                    }
                    .buttonStyle(.borderedProminent).foregroundStyle(ink)
                }
                VStack {
                    Text("\(store.streak)").accessibilityIdentifier("streak").font(.system(size: 64, weight: .heavy)).foregroundStyle(gold)
                    Text("ימים ברצף")
                }
                HStack(spacing: 8) {
                    ForEach(-6...0, id: \.self) { i in
                        let date = store.day(i)
                        VStack(spacing: 4) {
                            Text(date.formatted(.dateTime.weekday(.narrow))).font(.caption)
                            Image(systemName: store.done[store.key(date)] != nil ? "checkmark.circle.fill"
                                  : store.skip(date) ? "minus.circle" : "circle")
                                .font(.title2).foregroundStyle(store.done[store.key(date)] != nil ? gold : .secondary)
                        }
                    }
                }
                if !store.notificationsAllowed {
                    Button("להפעיל תזכורות") { store.askNotifications() }.buttonStyle(.bordered).controlSize(.large)
                }
            }
            .padding(20)
        }
        .background(ink)
        .task {
            let s = await UNUserNotificationCenter.current().notificationSettings()
            store.notificationsAllowed = s.authorizationStatus == .authorized
        }
    }
}

struct SettingsView: View {
    @EnvironmentObject var store: Store

    var body: some View {
        Form {
            Section("מקום (לחישוב השקיעה)") {
                Picker("עיר", selection: Binding(get: { store.place }, set: { n in
                    if let c = City.all.first(where: { $0.name == n }) { store.choose(c) }
                })) {
                    ForEach(City.all) { Text($0.name).tag($0.name) }
                    if store.place == "המיקום שלי" { Text("המיקום שלי").tag("המיקום שלי") }
                }
                Button("לפי המיקום שלי") { store.useMyLocation() }
            }
            Section("תזכורות") {
                Toggle("תזכורת בבוקר", isOn: $store.morningOn)
                if store.morningOn { DatePicker("שעה", selection: $store.morning, displayedComponents: .hourAndMinute) }
                Picker("לפני השקיעה", selection: $store.before) {
                    ForEach([15, 30, 45, 60, 90], id: \.self) { Text("\($0) דקות").tag($0) }
                }
                Toggle("להזכיר גם בחול המועד", isOn: $store.moedOn)
                Button("להפעיל תזכורות בטלפון") { store.askNotifications() }
            }
            Section("עזרה ומשוב") {
                Link("כתבו לנו בווטסאפ", destination: URL(string: "https://wa.me/972584049049")!)
                Link("מייל", destination: URL(string: "mailto:info@hakelim.com")!)
                Link("פרטיות", destination: URL(string: "https://hakelim.com/kelim/pratiut/")!)
            }
        }
    }
}

struct OrderView: View {
    @State private var failed = false
    @State private var attempt = 0

    var body: some View {
        ZStack {
            NusachWeb(failed: $failed).id(attempt).ignoresSafeArea(edges: .bottom)
            // בלי רשת הדף לא נטען: מסבירים ומאפשרים לנסות שוב, במקום מסך ריק
            if failed {
                ContentUnavailableView {
                    Label("אין חיבור לרשת", systemImage: "wifi.slash")
                } description: {
                    Text("סדר ההנחה והברכות נטענים מהאתר. התחברו לרשת ונסו שוב.")
                } actions: {
                    Button("לנסות שוב") { failed = false; attempt += 1 }.buttonStyle(.borderedProminent).foregroundStyle(ink)
                }
                .background(ink)
            }
        }
    }
}

/// הסדר והברכות – מהדף באתר, כדי שיהיה נוסח אחד בלבד.
struct NusachWeb: UIViewRepresentable {
    @Binding var failed: Bool

    final class Coordinator: NSObject, WKNavigationDelegate {
        var failed: Binding<Bool>
        init(_ failed: Binding<Bool>) { self.failed = failed }
        func webView(_ webView: WKWebView, didFailProvisionalNavigation navigation: WKNavigation!, withError error: Error) {
            if (error as NSError).code != NSURLErrorCancelled { failed.wrappedValue = true }
        }
    }

    func makeCoordinator() -> Coordinator { Coordinator($failed) }

    func makeUIView(context: Context) -> WKWebView {
        let config = WKWebViewConfiguration()
        let js = "try{sessionStorage.setItem('hk_app','1')}catch(e){};document.addEventListener('DOMContentLoaded',function(){var s=document.createElement('style');s.textContent='a[href*=\"play.google.com\"]{display:none!important}';document.head.appendChild(s)})"
        config.userContentController.addUserScript(WKUserScript(source: js, injectionTime: .atDocumentStart, forMainFrameOnly: true))
        let web = WKWebView(frame: .zero, configuration: config)
        web.navigationDelegate = context.coordinator
        TestHooks.load(web, URLRequest(url: URL(string: "https://hakelim.com/kodesh/tefillin/?utm_source=tefillin_app&utm_medium=ios#tefillin")!))
        return web
    }
    func updateUIView(_ uiView: WKWebView, context: Context) {}
}
