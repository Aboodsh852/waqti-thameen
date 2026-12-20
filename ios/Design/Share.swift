import SwiftUI
import UIKit

struct ShareItem: Identifiable {
    let id = UUID()
    let items: [Any]

    static func text(_ text: String) -> ShareItem { ShareItem(items: [text]) }

    @MainActor
    static func quote(text: String, title: String, detail: String, note: String = "") -> ShareItem {
        let card = QuoteArtwork(text: text.clipped(660), title: title, detail: detail, note: note)
        return render(card, fallback: "«\(text)»\n\(title)\n\(detail)\n\(note)")
    }

    @MainActor
    static func diploma(name: String, book: Book, days: Int, points: Int) -> ShareItem {
        let card = DiplomaArtwork(name: name, book: book, days: days, points: points)
        return render(card, fallback: "أتمّ \(name) قراءة «\(book.title)» في مجلس القراءة، ونال \(ar(points)) نقطة.")
    }

    @MainActor
    static func harvest(_ harvest: Harvest, streak: Int, kind: Int) -> ShareItem {
        let card = HarvestArtwork(harvest: harvest, streak: streak, kind: kind)
        return render(card, fallback: "قرأت \(minutesName(harvest.earned)) مع وقتي ثمين.")
    }

    @MainActor
    private static func render<V: View>(_ card: V, fallback: String) -> ShareItem {
        let art = card.rtl().environment(\.colorScheme, .light).environment(\.dynamicTypeSize, .large)
        let renderer = ImageRenderer(content: art)
        renderer.scale = 3
        renderer.isOpaque = true
        guard let image = renderer.uiImage else { return .text(fallback) }
        return ShareItem(items: [image])
    }
}

struct ActivitySheet: UIViewControllerRepresentable {
    typealias Coordinator = Void
    typealias UIViewControllerType = UIActivityViewController

    let item: ShareItem
    func makeUIViewController(context: Context) -> UIActivityViewController {
        let sheet = UIActivityViewController(activityItems: item.items, applicationActivities: nil)
        if let popover = sheet.popoverPresentationController {
            popover.sourceView = sheet.view
            popover.sourceRect = CGRect(x: 0, y: 0, width: 1, height: 1)
            popover.permittedArrowDirections = []
        }
        return sheet
    }

    func updateUIViewController(_ controller: UIActivityViewController, context: Context) {}
}

private struct ParchmentBorder: View {
    var body: some View {
        ZStack {
            Color(rgb: 0xFCF5E4)
            Rectangle().stroke(Ink.gold.opacity(0.9), lineWidth: 1.4).padding(13)
            Rectangle().stroke(Ink.gold.opacity(0.65), lineWidth: 0.5).padding(18)
            VStack {
                HStack { stamp; Spacer(); stamp }
                Spacer()
                HStack { stamp; Spacer(); stamp }
            }.padding(8)
        }
    }

    private var stamp: some View {
        Rosette().fill(Ink.sea).frame(width: 18, height: 18)
            .overlay(Rosette().fill(Ink.honey).frame(width: 10, height: 10))
    }
}

private struct QuoteArtwork: View {
    let text: String
    let title: String
    let detail: String
    let note: String
    var body: some View {
        VStack(spacing: 21) {
            Wordmark(color: Ink.sea).frame(width: 94)
            Image(systemName: "quote.opening").font(.title2).foregroundColor(Ink.gold)
            Text(text).font(.manuscript(text.count > 270 ? 23 : 28))
                .multilineTextAlignment(.center).lineSpacing(8)
                .fixedSize(horizontal: false, vertical: true).foregroundColor(Color(rgb: 0x1E302B))
            Divider().frame(width: 94)
            VStack(spacing: 5) {
                Text(title).font(.titleInk(20)).foregroundColor(Ink.sea)
                Text(detail).font(.waqti(14)).foregroundColor(Ink.brass)
                if !note.isEmpty { Text(note).font(.waqti(15)).foregroundColor(Ink.muted).padding(.top, 10) }
            }.multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true)
        }
        .padding(.horizontal, 39).padding(.vertical, 45)
        .frame(width: 414).frame(minHeight: 488)
        .background(ParchmentBorder())
    }
}

private struct DiplomaArtwork: View {
    let name: String
    let book: Book
    let days: Int
    let points: Int
    var body: some View {
        VStack(spacing: 18) {
            HStack(spacing: 20) {
                Wordmark(color: Ink.sea).frame(width: 90)
                if let logo = Brand.charity { Image(uiImage: logo).resizable().scaledToFit().frame(width: 105) }
            }
            Text("شهادة إتمام القراءة").font(.titleInk(36)).foregroundColor(Ink.sea)
            Text("يشهد مجلس القراءة في مبادرة وقتي ثمين بأنّ").font(.waqti(15))
            Text(name).font(.titleInk(29)).foregroundColor(Ink.brass)
            Text("أتمّ قراءة كتاب").font(.waqti())
            Text("«\(book.title)»").font(.manuscript(26, bold: true)).foregroundColor(Ink.sea)
            if !book.author.isEmpty { Text(book.author).font(.waqti(15)) }
            Facts([(ar(days), "وِردًا"), (ar(points), "نقطة")])
            Rosette().fill(Ink.leaf).frame(width: 46, height: 46)
                .overlay(Image(systemName: "checkmark").foregroundColor(Ink.sea).font(.title2))
            Text("مبادرة وقتي ثمين من مشاريع جمعية الارتقاء الخيرية")
                .font(.waqti(13, bold: true)).foregroundColor(Ink.sea)
        }.multilineTextAlignment(.center).foregroundColor(Ink.text)
            .padding(.horizontal, 42).padding(.vertical, 44).frame(width: 440)
            .background(ParchmentBorder())
    }
}

private struct HarvestArtwork: View {
    let harvest: Harvest
    let streak: Int
    let kind: Int
    var body: some View {
        VStack(spacing: 18) {
            Wordmark().frame(width: 86)
            GlassDial(kind: kind, progress: 1, sand: 1, flowing: false).frame(width: 220, height: 220)
            Text("قرأت \(minutesName(harvest.earned))").font(.titleInk(28)).foregroundColor(Ink.honey)
            if let book = harvest.book {
                Text(book.shortTitle).font(.manuscript(23)).foregroundColor(.white).multilineTextAlignment(.center)
            }
            Facts([(ar(harvest.pages), "صفحات"), (ar(streak), "أيام متتابعة")], tint: .white)
        }.padding(34).frame(width: 400).background(NightSky())
    }
}
