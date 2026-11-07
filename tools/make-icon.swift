import AppKit
import CoreGraphics
import ImageIO

let canvasSize: CGFloat = 1024
let macInset: CGFloat = 100
let macBackgroundSize: CGFloat = 824
let macCornerRadius: CGFloat = 185
let macContentScale: CGFloat = 0.805

let backgroundStart = CGColor(red: 10.0 / 255, green: 155.0 / 255, blue: 168.0 / 255, alpha: 1)
let backgroundEnd = CGColor(red: 31.0 / 255, green: 88.0 / 255, blue: 176.0 / 255, alpha: 1)
let answerColor = CGColor(red: 1, green: 1, blue: 1, alpha: 1)
let questionColor = CGColor(red: 1, green: 1, blue: 1, alpha: 0.55)
let questionMarkColor = CGColor(red: 20.0 / 255, green: 96.0 / 255, blue: 159.0 / 255, alpha: 1)
let voiceColor = CGColor(red: 20.0 / 255, green: 121.0 / 255, blue: 176.0 / 255, alpha: 1)

guard CommandLine.arguments.count == 2 else {
    fputs("Usage: swift tools/make-icon.swift <output-directory>\n", stderr)
    exit(2)
}

let outputDirectory = URL(fileURLWithPath: CommandLine.arguments[1], isDirectory: true)
try FileManager.default.createDirectory(at: outputDirectory, withIntermediateDirectories: true)

func answerBubblePath() -> CGPath {
    let path = CGMutablePath()
    path.addRoundedRect(in: CGRect(x: 330, y: 390, width: 530, height: 370), cornerWidth: 130, cornerHeight: 130)
    path.move(to: CGPoint(x: 700, y: 740))
    path.addLines(between: [CGPoint(x: 700, y: 740), CGPoint(x: 800, y: 740), CGPoint(x: 860, y: 850)])
    path.closeSubpath()
    return path
}

func questionBubblePath() -> CGPath {
    let path = CGMutablePath()
    path.move(to: CGPoint(x: 260, y: 170))
    path.addLine(to: CGPoint(x: 470, y: 170))
    path.addCurve(to: CGPoint(x: 580, y: 280), control1: CGPoint(x: 530.75, y: 170), control2: CGPoint(x: 580, y: 219.25))
    path.addLine(to: CGPoint(x: 580, y: 390))
    path.addCurve(to: CGPoint(x: 470, y: 500), control1: CGPoint(x: 580, y: 450.75), control2: CGPoint(x: 530.75, y: 500))
    path.addLine(to: CGPoint(x: 340, y: 500))
    path.addLine(to: CGPoint(x: 170, y: 610))
    path.addLine(to: CGPoint(x: 150, y: 440))
    path.addLine(to: CGPoint(x: 150, y: 280))
    path.addCurve(to: CGPoint(x: 260, y: 170), control1: CGPoint(x: 150, y: 219.25), control2: CGPoint(x: 199.25, y: 170))
    path.closeSubpath()
    return path
}

func makeContext(size: Int, hasAlpha: Bool) -> CGContext {
    let info = hasAlpha ? CGImageAlphaInfo.premultipliedLast.rawValue : CGImageAlphaInfo.noneSkipLast.rawValue
    let context = CGContext(data: nil,
                            width: size,
                            height: size,
                            bitsPerComponent: 8,
                            bytesPerRow: 0,
                            space: CGColorSpaceCreateDeviceRGB(),
                            bitmapInfo: info)!
    context.translateBy(x: 0, y: CGFloat(size))
    context.scaleBy(x: CGFloat(size) / canvasSize, y: -CGFloat(size) / canvasSize)
    return context
}

func drawGradient(in context: CGContext, clipToMacBackground: Bool) {
    if clipToMacBackground {
        let background = CGPath(roundedRect: CGRect(x: macInset, y: macInset, width: macBackgroundSize, height: macBackgroundSize),
                                cornerWidth: macCornerRadius,
                                cornerHeight: macCornerRadius,
                                transform: nil)
        context.addPath(background)
        context.clip()
    }
    let gradient = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: [backgroundStart, backgroundEnd] as CFArray, locations: [0, 1])!
    let start = clipToMacBackground ? CGPoint(x: macInset, y: macInset) : .zero
    let end = clipToMacBackground ? CGPoint(x: macInset + macBackgroundSize, y: macInset + macBackgroundSize) : CGPoint(x: canvasSize, y: canvasSize)
    context.drawLinearGradient(gradient, start: start, end: end, options: [])
}

func drawIcon(size: Int, isMac: Bool, simplified: Bool) -> CGImage {
    let context = makeContext(size: size, hasAlpha: isMac)
    drawGradient(in: context, clipToMacBackground: isMac)

    context.saveGState()
    if isMac {
        context.translateBy(x: canvasSize / 2, y: canvasSize / 2)
        context.scaleBy(x: macContentScale, y: macContentScale)
        context.translateBy(x: -canvasSize / 2, y: -canvasSize / 2)
    }

    let question = questionBubblePath()
    context.addPath(question)
    context.setFillColor(questionColor)
    context.fillPath()

    let answer = answerBubblePath()
    let expandedAnswer = CGMutablePath()
    expandedAnswer.addPath(answer)
    expandedAnswer.addPath(answer.copy(strokingWithWidth: 48, lineCap: .butt, lineJoin: .round, miterLimit: 10))
    context.saveGState()
    context.addPath(expandedAnswer)
    context.clip()
    // Redraw the gradient only inside the expanded answer outline to preserve the gap.
    drawGradient(in: context, clipToMacBackground: isMac)
    context.restoreGState()

    if !simplified {
        let mark = CGMutablePath()
        mark.move(to: CGPoint(x: 238, y: 292))
        mark.addCurve(to: CGPoint(x: 296, y: 232), control1: CGPoint(x: 238, y: 252), control2: CGPoint(x: 266, y: 232))
        mark.addCurve(to: CGPoint(x: 352, y: 284), control1: CGPoint(x: 328, y: 232), control2: CGPoint(x: 352, y: 252))
        mark.addCurve(to: CGPoint(x: 304, y: 360), control1: CGPoint(x: 352, y: 322), control2: CGPoint(x: 316, y: 326))
        context.addPath(mark)
        context.setStrokeColor(questionMarkColor)
        context.setLineWidth(42)
        context.setLineCap(.round)
        context.setLineJoin(.round)
        context.strokePath()
        context.setFillColor(questionMarkColor)
        context.fillEllipse(in: CGRect(x: 277, y: 407, width: 50, height: 50))
    }

    context.addPath(answer)
    context.setFillColor(answerColor)
    context.fillPath()

    context.setStrokeColor(voiceColor)
    context.setLineCap(.round)
    if simplified {
        context.setLineWidth(66)
        for (x, height) in [(480.0, 110.0), (595.0, 270.0), (710.0, 160.0)] {
            context.move(to: CGPoint(x: x, y: 575 - height / 2))
            context.addLine(to: CGPoint(x: x, y: 575 + height / 2))
        }
    } else {
        context.setLineWidth(46)
        for (x, top, bottom) in [(435.0, 520.0, 620.0), (515.0, 470.0, 680.0), (595.0, 430.0, 720.0), (675.0, 485.0, 665.0), (755.0, 535.0, 615.0)] {
            context.move(to: CGPoint(x: x, y: top))
            context.addLine(to: CGPoint(x: x, y: bottom))
        }
    }
    context.strokePath()
    context.restoreGState()
    return context.makeImage()!
}

func writePNG(_ image: CGImage, name: String) throws {
    let url = outputDirectory.appendingPathComponent(name)
    guard let destination = CGImageDestinationCreateWithURL(url as CFURL, "public.png" as CFString, 1, nil) else {
        throw NSError(domain: "make-icon", code: 1, userInfo: [NSLocalizedDescriptionKey: "Could not create PNG at \(url.path)"])
    }
    CGImageDestinationAddImage(destination, image, nil)
    guard CGImageDestinationFinalize(destination) else {
        throw NSError(domain: "make-icon", code: 2, userInfo: [NSLocalizedDescriptionKey: "Could not write PNG at \(url.path)"])
    }
}

try writePNG(drawIcon(size: 1024, isMac: false, simplified: false), name: "ios-1024.png")
for (name, size) in [("mac-1024.png", 1024), ("mac-512.png", 512), ("mac-256.png", 256), ("mac-128.png", 128), ("mac-64.png", 64), ("mac-32.png", 32), ("mac-16.png", 16)] {
    try writePNG(drawIcon(size: size, isMac: true, simplified: size <= 64), name: name)
}
