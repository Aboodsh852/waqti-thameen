import SwiftUI

struct AboutView: View {
    @EnvironmentObject private var store: Store
    @Environment(\.openURL) private var openURL
    private let fonts = ["KFGQPC-fonts", "OFL-NotoNaskhArabic", "OFL-Plex", "OFL-ScheherazadeNew"]

    var body: some View {
        PageScreen("عن وقتي ثمين") {
            Initiative().frame(maxWidth: .infinity)
            Text("انطلقت مبادرة القراءة عام ٢٠٢٠ مع ركوة ومحبرة، برعاية جمعية الارتقاء الخيرية في إربد. يجتمع القرّاء على كتاب واحد ويقسّمونه أورادًا ويتبادلون ما استوقفهم حتى يختموه.")
                .font(.manuscript(21)).foregroundColor(Ink.text).lineSpacing(8)
            RakwaCard()
            VStack(alignment: .leading, spacing: 12) {
                Heading("مصدر الكتب")
                paragraph("نصوص الكتب من المكتبة الشاملة. يجلب التطبيق الصفحات من موقعها ويحفظها على جهازك لتقرأها لاحقًا. الحقوق لأصحابها، وترقيم الصفحات كما في الشاملة.")
                link("موقع المكتبة الشاملة", Web.shamela)
                link("ادعم الشاملة", Web.shamela + "page/contribute")
            }.tile()
            VStack(alignment: .leading, spacing: 12) {
                Heading("خصوصيتك")
                paragraph("يمكنك القراءة بلا حساب. عند تسجيل الدخول تُزامن بيانات المكتبة والوقت والملاحظات والمقتطفات مع خادم المبادرة. يظهر الاسم الذي تختاره عند المشاركة في المجلس والتقييمات.")
                paragraph("يبقى الملف المستورد على الجهاز. عند استخدام البحث الخارجي أو أدوات السؤال قد تُرسل العبارة أو الصفحة التي تختارها. يُرسل السؤال وسياقه إلى خدمة الأسئلة ومزوّد النموذج مع معرّف منفصل لحساب الحصة اليومية. تجنّب إرسال معلوماتك الخاصة.")
                paragraph("تُحفظ آخر ٦٠ إجابة على هذا الجهاز لكل حساب، ويمكن مسحها من سجل الأسئلة. تتيح خدمة Apple إملاء السؤال وقد تعالج صوتك عبر الإنترنت.")
            }.tile()
            VStack(alignment: .leading, spacing: 10) {
                Heading("الخطوط")
                paragraph("المملكة ونسخ عثمان طه من مجمع الملك فهد لطباعة المصحف الشريف، وIBM Plex Sans Arabic وNoto Naskh وScheherazade New برخصة الخطوط المفتوحة.")
                ForEach(fonts, id: \.self) { font in
                    DisclosureGroup(font) {
                        Text(Assets.text(font, "txt", folder: "Licenses")).font(.footnote)
                            .textSelection(.enabled).padding(.vertical, 10)
                    }.font(.waqti(14, bold: true)).foregroundColor(Ink.teal)
                }
            }.tile()
            ActionButton("شاهد التعريف", "play.circle", tint: .secondary) { store.push(.intro) }
            link("قناة المبادرة", "https://t.me/Waqti_th")
            link("أرشيف المبادرة في الجمعية", "https://alerteqaa.org/archive/p-waqti-thameen")
            link("سياسة الخصوصية", Web.pages + "privacy")
            link("شروط الاستخدام وقواعد المجلس", Web.pages + "terms")
            link("الدعم والتواصل", Web.pages + "support")
            Hint("متابعة الأوراد في التطبيق لا تسجّلك في سحوبات الجمعية.")
            if let version = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String {
                Text("وقتي ثمين  ·  \(ar(version))").font(.waqti(14)).foregroundColor(Ink.muted).frame(maxWidth: .infinity)
            }
        }
    }

    private func paragraph(_ value: String) -> some View {
        Text(value).font(.waqti(16)).lineSpacing(5).foregroundColor(Ink.text)
    }

    private func link(_ label: String, _ address: String) -> some View {
        ActionButton(label, "arrow.up.forward.square", tint: .secondary) {
            if let url = URL(string: address) { openURL(url) }
        }
    }
}
