import CoreGraphics
import Foundation
import ImageIO

// The icon is drawn in a 1024-unit grid and rasterized separately for each Finder size.
let folder = URL(fileURLWithPath: CommandLine.arguments[1], isDirectory: true)
let space = CGColorSpace(name: CGColorSpace.sRGB)!
func rgb(_ r: CGFloat, _ g: CGFloat, _ b: CGFloat, _ a: CGFloat = 1) -> CGColor {
    CGColor(colorSpace: space, components: [r, g, b, a])!
}

func icon(_ size: Int, markOnly: Bool = false, graphite: Bool = false) -> CGImage {
    let c = CGContext(data: nil, width: size, height: size, bitsPerComponent: 8, bytesPerRow: 0,
                      space: space, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
    let unit = CGFloat(size)/1024
    c.translateBy(x: 0, y: CGFloat(size))
    c.scaleBy(x: unit, y: -unit)
    func fill(_ shape: CGPath, _ colors: [CGColor], from x: CGFloat, _ y: CGFloat, to endX: CGFloat, _ endY: CGFloat) {
        c.saveGState()
        c.addPath(shape)
        c.clip()
        let gradient = CGGradient(colorsSpace: space, colors: colors as CFArray, locations: nil)!
        c.drawLinearGradient(gradient, start: CGPoint(x: x, y: y), end: CGPoint(x: endX, y: endY),
                             options: [.drawsBeforeStartLocation, .drawsAfterEndLocation])
        c.restoreGState()
    }
    if !markOnly {
        let body = CGMutablePath()
        body.move(to: .init(x: 373, y: 100))
        body.addLine(to: .init(x: 651, y: 100))
        body.addCurve(to: .init(x: 924, y: 373), control1: .init(x: 856, y: 100), control2: .init(x: 924, y: 168))
        body.addLine(to: .init(x: 924, y: 651))
        body.addCurve(to: .init(x: 651, y: 924), control1: .init(x: 924, y: 856), control2: .init(x: 856, y: 924))
        body.addLine(to: .init(x: 373, y: 924))
        body.addCurve(to: .init(x: 100, y: 651), control1: .init(x: 168, y: 924), control2: .init(x: 100, y: 856))
        body.addLine(to: .init(x: 100, y: 373))
        body.addCurve(to: .init(x: 373, y: 100), control1: .init(x: 100, y: 168), control2: .init(x: 168, y: 100))
        body.closeSubpath()
        c.saveGState()
        c.setShadow(offset: .init(width: 0, height: -10 * unit), blur: 20 * unit, color: rgb(0,0,0,0.27))
        c.addPath(body)
        c.fillPath()
        c.restoreGState()
        fill(body, [rgb(0.26, 0.24, 0.25), rgb(0.14, 0.125, 0.13), rgb(0.085, 0.074, 0.078)],
             from: 450, 104, to: 576, 914)
        c.addPath(body)
        c.setStrokeColor(rgb(1, 1, 1, 0.21))
        c.setLineWidth(4)
        c.strokePath()
    }

    let compact = size <= 32
    let scale: CGFloat = markOnly ? 1.57 : (compact ? 1.09 : 1)
    c.translateBy(x: 512, y: 512)
    c.scaleBy(x: scale, y: scale)
    c.translateBy(x: -512, y: -512)

    let highlight = graphite ? rgb(0.13, 0.12, 0.14) : rgb(1, 1, 1)
    let midtone = graphite ? rgb(0.32, 0.31, 0.34) : rgb(0.82, 0.81, 0.82)
    let radius: CGFloat = compact ? 77 : 70
    let dot = CGPath(ellipseIn: CGRect(x: 428 - radius, y: 292 - radius, width: radius * 2, height: radius * 2),
                     transform: nil)
    // The stem and the tail share a curved outer edge.
    let width: CGFloat = compact ? 141 : 128
    let x = 428 - width / 2
    let height: CGFloat = compact ? 442 : 419
    let stem = CGMutablePath()
    stem.move(to: .init(x: x, y: height + width / 2))
    stem.addArc(center: .init(x: 428, y: height + width / 2), radius: width / 2,
                startAngle: .pi, endAngle: 2 * .pi, clockwise: false)
    stem.addLine(to: .init(x: x + width, y: 606))
    stem.addCurve(to: .init(x: 555, y: 671), control1: .init(x: x + width, y: 654), control2: .init(x: 513, y: 671))
    stem.addCurve(to: .init(x: 746, y: 562), control1: .init(x: 607, y: 671), control2: .init(x: 675, y: 627))
    stem.addCurve(to: .init(x: 764, y: 575), control1: .init(x: 758, y: 551), control2: .init(x: 772, y: 561))
    stem.addCurve(to: .init(x: 505, y: 796), control1: .init(x: 703, y: 697), control2: .init(x: 601, y: 796))
    stem.addCurve(to: .init(x: x, y: 644), control1: .init(x: 413, y: 796), control2: .init(x: x, y: 733))
    stem.closeSubpath()

    func shadow(_ path: CGPath, opacity: CGFloat) {
        guard !markOnly && !compact else { return }
        c.saveGState()
        c.setShadow(offset: .init(width: 0, height: -8 * unit), blur: 15 * unit, color: rgb(0, 0, 0, opacity))
        c.setFillColor(rgb(0.21, 0.20, 0.21))
        c.addPath(path)
        c.fillPath()
        c.restoreGState()
    }
    shadow(dot, opacity: 0.30)
    fill(dot, [highlight, highlight, midtone], from: 389, 238, to: 480, 382)
    shadow(stem, opacity: 0.30)
    fill(stem, [highlight, midtone, rgb(0.56, 0.55, 0.57)], from: 526, 733, to: 439, 608)
    let face = CGMutablePath()
    face.move(to: .init(x: 428, y: height + width / 2))
    face.addLine(to: .init(x: 428, y: 602))
    let bar = face.copy(strokingWithWidth: width, lineCap: .round, lineJoin: .round, miterLimit: 1)
    fill(bar, [highlight, highlight, midtone], from: 428, 428, to: 399, 698)
    return c.makeImage()!
}

func writePNG(_ image: CGImage, to path: URL) {
    let destination = CGImageDestinationCreateWithURL(path as CFURL, "public.png" as CFString, 1, nil)!
    CGImageDestinationAddImage(destination, image, nil)
    precondition(CGImageDestinationFinalize(destination))
}

try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
for base in [16, 32, 128, 256, 512] {
    for zoom in [1, 2] {
        let path = folder.appendingPathComponent("icon_\(base)x\(base)\(zoom == 2 ? "@2x" : "").png")
        writePNG(icon(base * zoom), to: path)
    }
}
if CommandLine.arguments.count == 3 {
    writePNG(icon(1024, markOnly: true), to: URL(fileURLWithPath: CommandLine.arguments[2]))
} else if CommandLine.arguments.count == 4, CommandLine.arguments[2] == "--about" {
    let resources = URL(fileURLWithPath: CommandLine.arguments[3], isDirectory: true)
    writePNG(icon(256, markOnly: true, graphite: true), to: resources.appendingPathComponent("AboutLogo-Light.png"))
    writePNG(icon(256, markOnly: true), to: resources.appendingPathComponent("AboutLogo-Dark.png"))
}
