#if DEBUG
import SwiftUI

// A self-contained SwiftUI preview and UI test fixture. No account, networking,
// document import, timer notifications or writing to the reader's library.
@MainActor
enum AppSamples {
    static let book = Book(id: "txt-preview", title: "وقت للقراءة", author: "من مبادرة وقتي ثمين")
    static let pages = [
        """
        كيف أبدأ؟

        اختر كتابًا يشدّك، وضعه قريبًا من المكان الذي تجلس فيه كل يوم. يكفي في البداية أن تقرأ صفحة واحدة.

        عندما تفرغ من الصفحة، أغلق الكتاب لحظة واسأل نفسك أيّ عبارة بقيت في ذهنك.
        """,
        """
        اقرأ على مهل

        مرّ بالقلم على عبارة تستحق العودة إليها. اكتب تحتها بكلماتك ما فهمت، ثمّ اسأل كيف يمكن أن تستفيد منها اليوم.

        حين تفتح دفترك غدًا، حاول أن تستعيد المعنى قبل أن تنظر إلى السطور.
        """,
        """
        نقرأ معًا

        قد يلفت صديقك نظرك إلى معنى تجاوزته. اختر مقتطفًا من وِرد اليوم، واكتب سؤالًا يفتح الحديث عنه في مجلس القراءة.

        عُد إلى النصّ كلما اختلفت القراءات، وحاول أن ترى ما رآه رفيقك في الكتاب.
        """
    ]

    static func makeStore(reader: Bool) -> Store {
        let sample = Store(sample: reader ? pages : [])
        sample.edit { values in
            values["hello"] = true
            if reader {
                values["mode"] = 1
                values["rustle"] = 0
            }
        }
        return sample
    }
}

private struct DesignSample: View {
    @StateObject private var store: Store
    @StateObject private var delegate = WaqtiDelegate()

    init(reader: Bool = false, night: Bool = false, timer: Bool = false) {
        let model = AppSamples.makeStore(reader: reader)
        if night { model.set("paper", 3); model.set("theme", 2) }
        if timer { model.focusVisible = true }
        if !reader { model.log(12, show: false) }
        _store = StateObject(wrappedValue: model)
    }

    var body: some View {
        Root().environmentObject(store).environmentObject(store.clock)
            .environmentObject(store.study).environmentObject(delegate).rtl()
    }
}

struct WaqtiDesignPreviews: PreviewProvider {
    @MainActor static var previews: some View {
        Group {
            DesignSample().previewDisplayName("وِرد اليوم")
            DesignSample(reader: true).previewDisplayName("القراءة")
            DesignSample(reader: true, night: true).previewDisplayName("القراءة الليلية")
            DesignSample(timer: true).previewDisplayName("ساعة القراءة")
        }
    }
}
#endif
