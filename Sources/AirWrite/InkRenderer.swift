import UIKit

@MainActor
enum InkRenderer {
    static func jpeg(_ points: [InkPoint]) throws -> Data {
        guard points.count >= 4, let start = points.first, let finish = points.last else {
            throw ToyError.message("Не хватает точек. Покажите указательный палец и повторите.")
        }
        let xs = points.map { CGFloat($0.x) * 0.75 }
        let ys = points.map { CGFloat($0.y) }
        let left = xs.min() ?? 0
        let top = ys.min() ?? 0
        let width = (xs.max() ?? 0) - left
        let height = (ys.max() ?? 0) - top
        let span = max(width, height)
        guard span > 0.04, points.contains(where: { !$0.startsStroke }) else {
            throw ToyError.message("Нарисуйте более крупный знак.")
        }
        let scale = 440 / span
        func position(_ p: InkPoint) -> CGPoint {
            CGPoint(x: 256 + (CGFloat(p.x) * 0.75 - left - width / 2) * scale,
                    y: 256 + (CGFloat(p.y) - top - height / 2) * scale)
        }
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        format.opaque = true
        let size = CGSize(width: 512, height: 512)
        let image = UIGraphicsImageRenderer(size: size, format: format).image { renderer in
            let ctx = renderer.cgContext
            ctx.setFillColor(UIColor.white.cgColor)
            ctx.fill(CGRect(origin: .zero, size: size))
            ctx.setLineWidth(8)
            ctx.setLineCap(.round)
            for i in 1..<points.count where !points[i].startsStroke {
                let progress = CGFloat(i) / CGFloat(points.count - 1)
                ctx.setStrokeColor(UIColor(white: 0.65 * (1 - progress), alpha: 1).cgColor)
                ctx.move(to: position(points[i - 1]))
                ctx.addLine(to: position(points[i]))
                ctx.strokePath()
            }
            let a = position(start)
            let b = position(finish)
            let ring = CGRect(x: a.x - 15, y: a.y - 15, width: 30, height: 30)
            ctx.setLineWidth(4)
            ctx.setStrokeColor(UIColor.black.cgColor)
            ctx.fillEllipse(in: ring)
            ctx.strokeEllipse(in: ring)
            ctx.setFillColor(UIColor.black.cgColor)
            ctx.fillEllipse(in: CGRect(x: b.x - 9, y: b.y - 9, width: 18, height: 18))
        }
        guard let data = image.jpegData(compressionQuality: 0.94) else {
            throw ToyError.message("Не удалось создать JPEG.")
        }
        return data
    }
}
