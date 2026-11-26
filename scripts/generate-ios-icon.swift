import Cocoa
import CoreGraphics

func createIOSIconImage() -> CGImage {
    let colorSpace = CGColorSpaceCreateDeviceRGB()
    let width = 1024
    let height = 1024
    guard let ctx = CGContext(
        data: nil,
        width: width,
        height: height,
        bitsPerComponent: 8,
        bytesPerRow: 0,
        space: colorSpace,
        bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
    ) else {
        fatalError("Failed to create CGContext")
    }

    // 1. Edge-to-Edge Solid Background Gradient (Royal Indigo -> Midnight Navy)
    let bgColors = [
        CGColor(red: 0.16, green: 0.24, blue: 0.65, alpha: 1.0), // Royal Indigo Top
        CGColor(red: 0.10, green: 0.14, blue: 0.42, alpha: 1.0), // Deep Cobalt
        CGColor(red: 0.05, green: 0.07, blue: 0.22, alpha: 1.0)  // Midnight Abyss Bottom
    ] as CFArray
    let bgLocations: [CGFloat] = [0.0, 0.45, 1.0]
    if let bgGradient = CGGradient(colorsSpace: colorSpace, colors: bgColors, locations: bgLocations) {
        ctx.drawLinearGradient(bgGradient,
                               start: CGPoint(x: 512, y: 1024),
                               end: CGPoint(x: 512, y: 0),
                               options: [])
    }

    // Top Radial Spotlight Glow
    let spotlightColors = [
        CGColor(red: 0.50, green: 0.70, blue: 1.0, alpha: 0.35),
        CGColor(red: 0.30, green: 0.45, blue: 0.95, alpha: 0.12),
        CGColor(red: 0.15, green: 0.20, blue: 0.60, alpha: 0.0)
    ] as CFArray
    if let spotGrad = CGGradient(colorsSpace: colorSpace, colors: spotlightColors, locations: [0.0, 0.5, 1.0]) {
        ctx.drawRadialGradient(spotGrad,
                               startCenter: CGPoint(x: 512, y: 1024), startRadius: 40,
                               endCenter: CGPoint(x: 512, y: 700), endRadius: 650,
                               options: [])
    }

    // Subtle background musical staff watermark in the dark background
    ctx.saveGState()
    ctx.setLineWidth(2.0)
    ctx.setStrokeColor(CGColor(red: 1.0, green: 1.0, blue: 1.0, alpha: 0.05))
    for i in 0..<5 {
        let y: CGFloat = 880 - CGFloat(i) * 22
        ctx.move(to: CGPoint(x: 60, y: y))
        ctx.addLine(to: CGPoint(x: 964, y: y))
    }
    ctx.strokePath()
    ctx.restoreGState()

    // 2. Sheet Music Page (Tilted clean ivory card)
    ctx.saveGState()
    ctx.translateBy(x: 460, y: 500)
    ctx.rotate(by: -5.5 * .pi / 180.0)
    ctx.translateBy(x: -460, y: -500)

    let sheetRect = CGRect(x: 180, y: 160, width: 560, height: 720)
    let sheetPath = CGPath(roundedRect: sheetRect, cornerWidth: 36, cornerHeight: 36, transform: nil)

    // Deep Soft Drop Shadow under Sheet
    ctx.saveGState()
    ctx.setShadow(offset: CGSize(width: 0, height: -24), blur: 36, color: CGColor(red: 0.02, green: 0.03, blue: 0.10, alpha: 0.55))
    ctx.addPath(sheetPath)
    ctx.setFillColor(CGColor(red: 0.98, green: 0.98, blue: 0.99, alpha: 1.0))
    ctx.fillPath()
    ctx.restoreGState()

    // Sheet Surface Gradient (Warm Ivory to Silky White)
    ctx.saveGState()
    ctx.addPath(sheetPath)
    ctx.clip()

    let paperColors = [
        CGColor(red: 1.0, green: 1.0, blue: 1.0, alpha: 1.0),
        CGColor(red: 0.96, green: 0.96, blue: 0.98, alpha: 1.0),
        CGColor(red: 0.92, green: 0.93, blue: 0.96, alpha: 1.0)
    ] as CFArray
    if let paperGrad = CGGradient(colorsSpace: colorSpace, colors: paperColors, locations: [0.0, 0.6, 1.0]) {
        ctx.drawLinearGradient(paperGrad,
                               start: CGPoint(x: sheetRect.midX, y: sheetRect.maxY),
                               end: CGPoint(x: sheetRect.midX, y: sheetRect.minY),
                               options: [])
    }

    // Top Title Bar & Composer Line on the Score
    let headerRect = CGRect(x: 240, y: 810, width: 260, height: 22)
    let headerPath = CGPath(roundedRect: headerRect, cornerWidth: 11, cornerHeight: 11, transform: nil)
    ctx.setFillColor(CGColor(red: 0.28, green: 0.35, blue: 0.52, alpha: 0.50))
    ctx.addPath(headerPath)
    ctx.fillPath()

    let subHeaderRect = CGRect(x: 240, y: 775, width: 140, height: 12)
    let subHeaderPath = CGPath(roundedRect: subHeaderRect, cornerWidth: 6, cornerHeight: 6, transform: nil)
    ctx.setFillColor(CGColor(red: 0.40, green: 0.48, blue: 0.65, alpha: 0.35))
    ctx.addPath(subHeaderPath)
    ctx.fillPath()

    // 3 Musical Staves (5 lines each)
    let stavesY: [CGFloat] = [680, 500, 320]
    let lineSpacing: CGFloat = 18.0

    ctx.setLineWidth(3.5)
    ctx.setLineCap(.round)
    ctx.setStrokeColor(CGColor(red: 0.24, green: 0.30, blue: 0.48, alpha: 0.45))

    for startY in stavesY {
        for i in 0..<5 {
            let y = startY - CGFloat(i) * lineSpacing
            ctx.move(to: CGPoint(x: 235, y: y))
            ctx.addLine(to: CGPoint(x: 685, y: y))
        }
        ctx.strokePath()
    }

    // Function to draw musical note
    func drawNote(at pt: CGPoint, stemUp: Bool = true, stemHeight: CGFloat = 60) {
        ctx.saveGState()
        ctx.translateBy(x: pt.x, y: pt.y)
        ctx.rotate(by: -22 * .pi / 180.0)
        let headRect = CGRect(x: -14, y: -10, width: 28, height: 20)
        ctx.setFillColor(CGColor(red: 0.16, green: 0.20, blue: 0.35, alpha: 0.88))
        ctx.fillEllipse(in: headRect)
        ctx.restoreGState()

        ctx.saveGState()
        ctx.setLineWidth(4.5)
        ctx.setLineCap(.round)
        ctx.setStrokeColor(CGColor(red: 0.16, green: 0.20, blue: 0.35, alpha: 0.88))
        let stemX = stemUp ? pt.x + 11 : pt.x - 11
        let stemEndY = stemUp ? pt.y + stemHeight : pt.y - stemHeight
        ctx.move(to: CGPoint(x: stemX, y: pt.y))
        ctx.addLine(to: CGPoint(x: stemX, y: stemEndY))
        ctx.strokePath()
        ctx.restoreGState()
    }

    // Stave 1 Notes
    drawNote(at: CGPoint(x: 320, y: 626), stemUp: true, stemHeight: 62)
    drawNote(at: CGPoint(x: 390, y: 644), stemUp: true, stemHeight: 62)
    // Connecting Beam
    ctx.setLineWidth(8.0)
    ctx.setStrokeColor(CGColor(red: 0.16, green: 0.20, blue: 0.35, alpha: 0.88))
    ctx.move(to: CGPoint(x: 331, y: 688))
    ctx.addLine(to: CGPoint(x: 401, y: 706))
    ctx.strokePath()

    drawNote(at: CGPoint(x: 470, y: 662), stemUp: false, stemHeight: 58)
    drawNote(at: CGPoint(x: 550, y: 608), stemUp: true, stemHeight: 60)

    // Stave 2 Notes
    drawNote(at: CGPoint(x: 310, y: 464), stemUp: true, stemHeight: 58)
    drawNote(at: CGPoint(x: 380, y: 446), stemUp: true, stemHeight: 58)

    ctx.restoreGState() // Sheet clip
    ctx.restoreGState() // Sheet rotation

    // 3. Magnifying Glass (Search & Focus Emblem)
    let lensCenter = CGPoint(x: 620, y: 430)
    let lensRadius: CGFloat = 175.0

    // Handle (Angled downwards to bottom-right)
    ctx.saveGState()
    let handleAngle = -46.0 * .pi / 180.0
    ctx.translateBy(x: lensCenter.x, y: lensCenter.y)
    ctx.rotate(by: handleAngle)

    // Handle Drop Shadow
    ctx.saveGState()
    ctx.setShadow(offset: CGSize(width: -10, height: -18), blur: 24, color: CGColor(red: 0.02, green: 0.04, blue: 0.15, alpha: 0.60))
    let handleLength: CGFloat = 260
    let handleWidth: CGFloat = 52
    let handleRect = CGRect(x: -handleWidth / 2, y: -(lensRadius + handleLength - 20), width: handleWidth, height: handleLength)
    let handlePath = CGPath(roundedRect: handleRect, cornerWidth: 26, cornerHeight: 26, transform: nil)
    ctx.addPath(handlePath)
    ctx.setFillColor(CGColor(red: 0.12, green: 0.15, blue: 0.28, alpha: 1.0))
    ctx.fillPath()
    ctx.restoreGState()

    // Handle Texture Gradient
    ctx.addPath(handlePath)
    ctx.clip()
    let handleGradColors = [
        CGColor(red: 0.24, green: 0.30, blue: 0.48, alpha: 1.0),
        CGColor(red: 0.12, green: 0.15, blue: 0.26, alpha: 1.0),
        CGColor(red: 0.06, green: 0.08, blue: 0.16, alpha: 1.0)
    ] as CFArray
    if let handleGrad = CGGradient(colorsSpace: colorSpace, colors: handleGradColors, locations: [0.0, 0.5, 1.0]) {
        ctx.drawLinearGradient(handleGrad,
                               start: CGPoint(x: -handleWidth/2, y: 0),
                               end: CGPoint(x: handleWidth/2, y: 0),
                               options: [])
    }

    // Metallic Collar Connector
    let collarRect = CGRect(x: -handleWidth/2 - 2, y: -lensRadius - 36, width: handleWidth + 4, height: 38)
    let collarColors = [
        CGColor(red: 0.50, green: 0.82, blue: 1.0, alpha: 1.0),
        CGColor(red: 0.20, green: 0.50, blue: 0.95, alpha: 1.0)
    ] as CFArray
    if let collarGrad = CGGradient(colorsSpace: colorSpace, colors: collarColors, locations: [0.0, 1.0]) {
        ctx.drawLinearGradient(collarGrad,
                               start: CGPoint(x: -handleWidth/2, y: 0),
                               end: CGPoint(x: handleWidth/2, y: 0),
                               options: [])
    }
    ctx.restoreGState() // Handle rotation

    // Lens Ring Drop Shadow
    ctx.saveGState()
    ctx.setShadow(offset: CGSize(width: 0, height: -20), blur: 36, color: CGColor(red: 0.02, green: 0.05, blue: 0.18, alpha: 0.65))
    ctx.addArc(center: lensCenter, radius: lensRadius, startAngle: 0, endAngle: .pi * 2, clockwise: true)
    ctx.setLineWidth(36)
    ctx.setStrokeColor(CGColor(red: 0.15, green: 0.45, blue: 0.95, alpha: 1.0))
    ctx.strokePath()
    ctx.restoreGState()

    // Outer Beveled Metallic Ring (Electric Cyan -> Royal Blue)
    ctx.saveGState()
    let ringPath = CGMutablePath()
    ringPath.addArc(center: lensCenter, radius: lensRadius + 16, startAngle: 0, endAngle: .pi * 2, clockwise: true)
    ringPath.addArc(center: lensCenter, radius: lensRadius - 16, startAngle: 0, endAngle: .pi * 2, clockwise: true)
    ctx.addPath(ringPath)
    ctx.clip(using: .evenOdd)

    let rimColors = [
        CGColor(red: 0.55, green: 0.88, blue: 1.0, alpha: 1.0), // Bright Aqua Cyan Top
        CGColor(red: 0.22, green: 0.52, blue: 0.98, alpha: 1.0), // Electric Blue
        CGColor(red: 0.08, green: 0.25, blue: 0.75, alpha: 1.0)  // Deep Sapphire Bottom
    ] as CFArray
    if let rimGrad = CGGradient(colorsSpace: colorSpace, colors: rimColors, locations: [0.0, 0.45, 1.0]) {
        ctx.drawLinearGradient(rimGrad,
                               start: CGPoint(x: lensCenter.x - lensRadius, y: lensCenter.y + lensRadius),
                               end: CGPoint(x: lensCenter.x + lensRadius, y: lensCenter.y - lensRadius),
                               options: [])
    }
    ctx.restoreGState()

    // Lens Interior (Magnified Glass Optics)
    ctx.saveGState()
    ctx.addArc(center: lensCenter, radius: lensRadius - 16, startAngle: 0, endAngle: .pi * 2, clockwise: true)
    ctx.clip()

    // Glass Interior Ambient Radial Glow
    let glassGlow = [
        CGColor(red: 0.90, green: 0.96, blue: 1.0, alpha: 0.40),
        CGColor(red: 0.45, green: 0.75, blue: 1.0, alpha: 0.18),
        CGColor(red: 0.15, green: 0.40, blue: 0.85, alpha: 0.08)
    ] as CFArray
    if let glassGrad = CGGradient(colorsSpace: colorSpace, colors: glassGlow, locations: [0.0, 0.6, 1.0]) {
        ctx.drawRadialGradient(glassGrad,
                               startCenter: lensCenter, startRadius: 10,
                               endCenter: lensCenter, endRadius: lensRadius,
                               options: [])
    }

    // Magnified Stave Lines inside Lens
    ctx.setLineWidth(5.5)
    ctx.setLineCap(.round)
    ctx.setStrokeColor(CGColor(red: 0.12, green: 0.32, blue: 0.70, alpha: 0.55))
    for i in -2...2 {
        let ly = lensCenter.y + CGFloat(i) * 28
        ctx.move(to: CGPoint(x: lensCenter.x - 155, y: ly))
        ctx.addLine(to: CGPoint(x: lensCenter.x + 155, y: ly))
    }
    ctx.strokePath()

    // Big Magnified Glowing Double Notes inside Lens
    func drawMagnifiedNote(at pt: CGPoint, height: CGFloat = 95) {
        ctx.saveGState()
        ctx.translateBy(x: pt.x, y: pt.y)
        ctx.rotate(by: -24 * .pi / 180.0)
        let headRect = CGRect(x: -24, y: -18, width: 48, height: 36)
        // Note Head Drop Glow
        ctx.setShadow(offset: CGSize(width: 0, height: 2), blur: 14, color: CGColor(red: 0.15, green: 0.65, blue: 1.0, alpha: 0.75))
        ctx.setFillColor(CGColor(red: 0.04, green: 0.38, blue: 0.92, alpha: 1.0))
        ctx.fillEllipse(in: headRect)
        ctx.restoreGState()

        // Note Stem
        ctx.saveGState()
        ctx.setLineWidth(8.5)
        ctx.setLineCap(.round)
        ctx.setShadow(offset: CGSize(width: 0, height: 2), blur: 10, color: CGColor(red: 0.15, green: 0.65, blue: 1.0, alpha: 0.60))
        ctx.setStrokeColor(CGColor(red: 0.04, green: 0.38, blue: 0.92, alpha: 1.0))
        ctx.move(to: CGPoint(x: pt.x + 19, y: pt.y))
        ctx.addLine(to: CGPoint(x: pt.x + 19, y: pt.y + height))
        ctx.strokePath()
        ctx.restoreGState()
    }

    let note1Pos = CGPoint(x: lensCenter.x - 48, y: lensCenter.y - 32)
    let note2Pos = CGPoint(x: lensCenter.x + 44, y: lensCenter.y - 8)
    drawMagnifiedNote(at: note1Pos, height: 98)
    drawMagnifiedNote(at: note2Pos, height: 98)

    // Beaming Bar across the two magnified notes
    ctx.saveGState()
    ctx.setLineWidth(15.0)
    ctx.setLineCap(.round)
    ctx.setShadow(offset: CGSize(width: 0, height: 2), blur: 12, color: CGColor(red: 0.15, green: 0.65, blue: 1.0, alpha: 0.65))
    ctx.setStrokeColor(CGColor(red: 0.04, green: 0.38, blue: 0.92, alpha: 1.0))
    ctx.move(to: CGPoint(x: note1Pos.x + 19, y: note1Pos.y + 98))
    ctx.addLine(to: CGPoint(x: note2Pos.x + 19, y: note2Pos.y + 98))
    ctx.strokePath()
    ctx.restoreGState()

    // Diagonal Glass Lens Specular Reflection (Curved shine)
    let reflectionColors = [
        CGColor(red: 1.0, green: 1.0, blue: 1.0, alpha: 0.50),
        CGColor(red: 1.0, green: 1.0, blue: 1.0, alpha: 0.08),
        CGColor(red: 1.0, green: 1.0, blue: 1.0, alpha: 0.0)
    ] as CFArray
    if let reflGrad = CGGradient(colorsSpace: colorSpace, colors: reflectionColors, locations: [0.0, 0.45, 1.0]) {
        ctx.drawLinearGradient(reflGrad,
                               start: CGPoint(x: lensCenter.x - 90, y: lensCenter.y + 120),
                               end: CGPoint(x: lensCenter.x + 50, y: lensCenter.y - 60),
                               options: [])
    }

    ctx.restoreGState() // Glass clip

    guard let image = ctx.makeImage() else {
        fatalError("Failed to make CGImage")
    }
    return image
}

func savePNG(image: CGImage, path: String) {
    let url = URL(fileURLWithPath: path) as CFURL
    guard let dest = CGImageDestinationCreateWithURL(url, "public.png" as CFString, 1, nil) else {
        fatalError("Failed to create CGImageDestination for: \(path)")
    }
    CGImageDestinationAddImage(dest, image, nil)
    guard CGImageDestinationFinalize(dest) else {
        fatalError("Failed to finalize PNG write: \(path)")
    }
    print("Generated: \(path)")
}

let scriptDir = URL(fileURLWithPath: CommandLine.arguments[0]).deletingLastPathComponent().path
let rootDir = (scriptDir as NSString).deletingLastPathComponent
let appIconDir = "\(rootDir)/Sources/ScoreFinderApp/Resources/Assets.xcassets/AppIcon.appiconset"

try? FileManager.default.createDirectory(atPath: appIconDir, withIntermediateDirectories: true)

let icon = createIOSIconImage()
let outputPath = "\(appIconDir)/AppIcon-1024.png"
savePNG(image: icon, path: outputPath)
print("Successfully generated 1024x1024 iOS AppIcon at: \(outputPath)")
