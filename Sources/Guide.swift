import SwiftUI

/// הדרכה בפתיחה הראשונה: שלושה מסכים בהחלקה.
struct GuideView: View {
    let finish: () -> Void
    @State private var step = 0
    private let cards = [
        ("sun.haze.fill", "לא מפספסים יום", "האפליקציה יודעת מתי השקיעה אצלכם ומזכירה לפניה. בשבת ובחג היא שותקת."),
        ("hand.tap.fill", "נגיעה אחת", "הנחתם? לוחצים על הכפתור הגדול, והרצף שלכם עולה."),
        ("bell.badge.fill", "תזכורות, אם תרצו", "רק כשתלחצו \"להפעיל תזכורות\" האייפון ישאל אם להרשות. המיקום נשאל רק אם תבחרו בו."),
    ]

    var body: some View {
        VStack {
            HStack {
                Spacer()
                Button("דלג", action: finish)
            }
            TabView(selection: $step) {
                ForEach(cards.indices, id: \.self) { i in
                    VStack(spacing: 22) {
                        Image(systemName: cards[i].0).font(.system(size: 80)).foregroundStyle(gold)
                        Text(cards[i].1).font(.largeTitle.bold())
                        Text(cards[i].2).font(.title3).multilineTextAlignment(.center)
                    }
                    .padding(.horizontal, 12)
                    .tag(i)
                }
            }
            .tabViewStyle(.page(indexDisplayMode: .always))
            Button {
                if step < cards.count - 1 { withAnimation { step += 1 } } else { finish() }
            } label: {
                Text(step < cards.count - 1 ? "הבא" : "מתחילים").font(.title3.bold()).frame(maxWidth: .infinity, minHeight: 44)
            }
            .buttonStyle(.borderedProminent).foregroundStyle(ink)
        }
        .padding(24)
        .background(ink.ignoresSafeArea())
    }
}
