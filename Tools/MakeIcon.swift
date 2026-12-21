import Foundation
import CoreGraphics
import ImageIO

// Runs on the Mac before XcodeGen collects resources.
func makeIcon() throws {
    let rgb = CGColorSpaceCreateDeviceRGB()
    let destination = URL(fileURLWithPath: "Sources/Assets.xcassets/AppIcon.appiconset/Astra.png")
    guard let canvas = CGContext(data: nil, width: 1024, height: 1024, bitsPerComponent: 8,
                                 bytesPerRow: 4096, space: rgb,
                                 bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue),
          let gradient = CGGradient(colorSpace: rgb,
                                    colorComponents: [0.06, 0.26, 0.31, 1, 0.04, 0.06, 0.12, 1],
                                    locations: [0, 1], count: 2),
          let file = CGImageDestinationCreateWithURL(destination as CFURL, "public.png" as CFString, 1, nil)
    else { throw CocoaError(.fileWriteUnknown) }
    canvas.drawLinearGradient(gradient, start: CGPoint(x: 0, y: 1024), end: CGPoint(x: 1024, y: 0), options: [])
    let jade = CGColor(red: 0.42, green: 0.96, blue: 0.80, alpha: 1)
    let gold = CGColor(red: 1, green: 0.79, blue: 0.42, alpha: 1)
    canvas.setStrokeColor(jade)
    canvas.setLineWidth(28)
    canvas.saveGState()
    canvas.translateBy(x: 512, y: 512)
    canvas.rotate(by: .pi / 6)
    canvas.strokeEllipse(in: CGRect(x: -395, y: -143, width: 790, height: 286))
    canvas.restoreGState()
    func sparkle(x: CGFloat, y: CGFloat, radius: CGFloat, color: CGColor) {
        canvas.saveGState()
        canvas.translateBy(x: x, y: y)
        canvas.scaleBy(x: radius, y: radius)
        canvas.move(to: CGPoint(x: 0, y: 1))
        for _ in 0..<4 {
            canvas.addCurve(to: CGPoint(x: 1, y: 0), control1: CGPoint(x: 0.14, y: 0.22),
                            control2: CGPoint(x: 0.22, y: 0.14))
            canvas.rotate(by: -.pi / 2)
        }
        canvas.closePath()
        canvas.setFillColor(color)
        canvas.fillPath()
        canvas.restoreGState()
    }
    sparkle(x: 512, y: 512, radius: 332, color: jade)
    sparkle(x: 765, y: 261, radius: 92, color: gold)
    sparkle(x: 253, y: 754, radius: 64, color: gold)
    guard let image = canvas.makeImage() else { throw CocoaError(.fileWriteUnknown) }
    CGImageDestinationAddImage(file, image, nil)
    guard CGImageDestinationFinalize(file) else { throw CocoaError(.fileWriteUnknown) }
}
try makeIcon()
