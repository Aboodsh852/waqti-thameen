import Foundation
import CoreGraphics
import ImageIO
import UniformTypeIdentifiers

enum QuestionSources {
    static func pictures(_ file: URL, day: CouncilDay) async throws -> [String] {
        try Task.checkCancellation()
        guard let pdf = CGPDFDocument(file as CFURL), pdf.isUnlocked else { throw Fault("file") }
        let numbers = [day.first, (day.first + day.last) / 2, day.last].unique()
        return try numbers.map { n in
            try Task.checkCancellation()
            guard (1...max(1, pdf.numberOfPages)).contains(n), let page = pdf.page(at: n) else { throw Fault("pages") }
            return try render(page)
        }
    }

    private static func render(_ page: CGPDFPage) throws -> String {
        let crop = page.getBoxRect(.cropBox)
        let rotated = page.rotationAngle % 180 != 0
        let width = rotated ? crop.height : crop.width
        let height = rotated ? crop.width : crop.height
        guard width.isFinite, height.isFinite, width > 0, height > 0 else { throw Fault("file") }
        let scale = min(1_000 / width, 1_800 / height)
        guard scale.isFinite, scale > 0 else { throw Fault("file") }
        let w = max(1, Int((width * scale).rounded()))
        let h = max(1, Int((height * scale).rounded()))
        guard let context = CGContext(data: nil, width: w, height: h, bitsPerComponent: 8,
                                      bytesPerRow: w * 4, space: CGColorSpaceCreateDeviceRGB(),
                                      bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue) else { throw Fault("file") }
        let frame = CGRect(x: 0, y: 0, width: w, height: h)
        context.setFillColor(gray: 1, alpha: 1)
        context.fill(frame)
        context.concatenate(page.getDrawingTransform(.cropBox, rect: frame, rotate: 0, preserveAspectRatio: true))
        context.drawPDFPage(page)
        guard let image = context.makeImage() else { throw Fault("file") }
        for quality in [0.68, 0.48, 0.32] {
            let data = NSMutableData()
            guard let target = CGImageDestinationCreateWithData(data, UTType.jpeg.identifier as CFString, 1, nil) else {
                throw Fault("file")
            }
            let options = [kCGImageDestinationLossyCompressionQuality: quality] as CFDictionary
            CGImageDestinationAddImage(target, image, options)
            if CGImageDestinationFinalize(target), (75...675_000).contains(data.length) {
                return (data as Data).base64EncodedString()
            }
        }
        throw Fault("size")
    }
}

extension Store {
    func compose(_ day: CouncilDay, in circle: Council) async throws -> JSON {
        guard admin, let source = circle.book(catalog), circle.days.contains(day) else { throw Fault("invalid") }
        let account = token
        var body: JSON = ["id": circle.id, "part": day.id]
        if source.pdf {
            if !LibraryFiles.exists(owner: owner, book: source) {
                // The administrator approves joining and downloading before this method is called.
                _ = try await authorized("majlis/join", ["id": circle.id])
                try await fetchCouncilFile(circle.id, book: source)
            }
            try Task.checkCancellation()
            let url = try LibraryFiles.url(owner: owner, book: source)
            body["images"] = try await QuestionSources.pictures(url, day: day)
        }
        try Task.checkCancellation()
        guard account == token else { throw CancellationError() }
        return try await management("/majlis/compose", body, timeout: 100)
    }
}
