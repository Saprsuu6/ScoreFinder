import Cocoa
import CoreGraphics

func createIconImage(size: CGFloat) -> NSImage {
    let img = NSImage(size: NSSize(width: size, height: size))
    img.lockFocus()
    guard let ctx = NSGraphicsContext.current?.cgContext else {
        img.unlockFocus()
        return img
    }

    // Scale context so we can work in a virtual 1024x1024 coordinate space
    let scale = size / 1024.0
    ctx.scaleBy(x: scale, y: scale)

    // Clear background
    ctx.clear(CGRect(x: 0, y: 0, width: 1024, height: 1024))

    // 1. macOS Squircle Background Tile
    // Standard macOS squircle: 824x824 centered in 1024x1024 (bounds: 100, 100 to 924, 924)
    let tileRect = CGRect(x: 100, y: 100, width: 824, height: 824)
    let cornerRadius: CGFloat = 185.0
    let tilePath = CGPath(roundedRect: tileRect, cornerWidth: cornerRadius, cornerHeight: cornerRadius, transform: nil)

    // Squircle Drop Shadow
    ctx.saveGState()
    ctx.setShadow(offset: CGSize(width: 0, height: -22), blur: 36, color: CGColor(red: 0, green: 0, blue: 0, alpha: 0.35))
    ctx.addPath(tilePath)
    ctx.setFillColor(CGColor(red: 0.1, green: 0.12, blue: 0.22, alpha: 1.0))
    ctx.fillPath()
    ctx.restoreGState()

    // Squircle Gradient Fill (Vibrant Royal Indigo -> Deep Violet)
    ctx.saveGState()
    ctx.addPath(tilePath)
    ctx.clip()

    let colorSpace = CGColorSpaceCreateDeviceRGB()
    let bgColors = [
        CGColor(red: 0.28, green: 0.40, blue: 0.96, alpha: 1.0), // Royal Blue
        CGColor(red: 0.38, green: 0.24, blue: 0.85, alpha: 1.0), // Indigo Violet
        CGColor(red: 0.20, green: 0.12, blue: 0.52, alpha: 1.0)  // Deep Midnight Purple
    ] as CFArray
    let bgLocations: [CGFloat] = [0.0, 0.55, 1.0]
    if let bgGradient = CGGradient(colorsSpace: colorSpace, colors: bgColors, locations: bgLocations) {
        ctx.drawLinearGradient(bgGradient,
                               start: CGPoint(x: 512, y: 924),
                               end: CGPoint(x: 512, y: 100),
                               options: [])
    }

    // Subtle Radial Glow in squircle top
    let glowColors = [
        CGColor(red: 1.0, green: 1.0, blue: 1.0, alpha: 0.22),
        CGColor(red: 1.0, green: 1.0, blue: 1.0, alpha: 0.0)
    ] as CFArray
    if let glowGradient = CGGradient(colorsSpace: colorSpace, colors: glowColors, locations: [0.0, 1.0]) {
        ctx.drawRadialGradient(glowGradient,
                               startCenter: CGPoint(x: 512, y: 860), startRadius: 20,
                               endCenter: CGPoint(x: 512, y: 700), endRadius: 400,
                               options: [])
    }
    ctx.restoreGState()

    // Squircle Inner Rim Highlight
    ctx.saveGState()
    ctx.addPath(tilePath)
    ctx.setLineWidth(4.0)
    ctx.setStrokeColor(CGColor(red: 1.0, green: 1.0, blue: 1.0, alpha: 0.25))
    ctx.strokePath()
    ctx.restoreGState()

    // 2. Music Score Sheet (Tilted clean white/paper card)
    ctx.saveGState()
    // Center of sheet rotation
    ctx.translateBy(x: 470, y: 530)
    ctx.rotate(by: -6.0 * .pi / 180.0)
    ctx.translateBy(x: -470, y: -530)

    let sheetRect = CGRect(x: 230, y: 240, width: 480, height: 600)
    let sheetPath = CGPath(roundedRect: sheetRect, cornerWidth: 28, cornerHeight: 28, transform: nil)

    // Sheet Drop Shadow
    ctx.saveGState()
    ctx.setShadow(offset: CGSize(width: 0, height: -14), blur: 24, color: CGColor(red: 0.05, green: 0.05, blue: 0.15, alpha: 0.40))
    ctx.addPath(sheetPath)
    ctx.setFillColor(CGColor(red: 0.98, green: 0.98, blue: 0.99, alpha: 1.0))
    ctx.fillPath()
    ctx.restoreGState()

    // Sheet Inner Gradient & Content
    ctx.saveGState()
    ctx.addPath(sheetPath)
    ctx.clip()

    // Paper gradient (subtle warm ivory to pure white)
    let paperColors = [
        CGColor(red: 1.0, green: 1.0, blue: 1.0, alpha: 1.0),
        CGColor(red: 0.95, green: 0.96, blue: 0.98, alpha: 1.0)
    ] as CFArray
    if let paperGradient = CGGradient(colorsSpace: colorSpace, colors: paperColors, locations: [0.0, 1.0]) {
        ctx.drawLinearGradient(paperGradient,
                               start: CGPoint(x: sheetRect.midX, y: sheetRect.maxY),
                               end: CGPoint(x: sheetRect.midX, y: sheetRect.minY),
                               options: [])
    }

    // Top Header bar on score sheet
    let titleBarRect = CGRect(x: 280, y: 760, width: 220, height: 18)
    let titleBarPath = CGPath(roundedRect: titleBarRect, cornerWidth: 9, cornerHeight: 9, transform: nil)
    ctx.setFillColor(CGColor(red: 0.35, green: 0.40, blue: 0.55, alpha: 0.45))
    ctx.addPath(titleBarPath)
    ctx.fillPath()

    // 5-line Staves (Musical Stave 1)
    let staveYStarts: [CGFloat] = [660, 500, 340]
    let lineSpacing: CGFloat = 16.0

    ctx.setLineWidth(3.0)
    ctx.setLineCap(.round)
    ctx.setStrokeColor(CGColor(red: 0.30, green: 0.35, blue: 0.50, alpha: 0.40))

    for startY in staveYStarts {
        for i in 0..<5 {
            let y = startY - CGFloat(i) * lineSpacing
            ctx.move(to: CGPoint(x: 275, y: y))
            ctx.addLine(to: CGPoint(x: 665, y: y))
        }
        ctx.strokePath()
    }

    // Musical Notes on Stave 1
    // Note 1: Quarter note at (340, 628)
    func drawNote(at pt: CGPoint, stemUp: Bool = true, stemHeight: CGFloat = 55) {
        ctx.saveGState()
        ctx.translateBy(x: pt.x, y: pt.y)
        ctx.rotate(by: -20 * .pi / 180.0)
        let headRect = CGRect(x: -12, y: -9, width: 24, height: 18)
        ctx.setFillColor(CGColor(red: 0.18, green: 0.22, blue: 0.35, alpha: 0.85))
        ctx.fillEllipse(in: headRect)
        ctx.restoreGState()

        // Stem
        ctx.saveGState()
        ctx.setLineWidth(4.0)
        ctx.setLineCap(.round)
        ctx.setStrokeColor(CGColor(red: 0.18, green: 0.22, blue: 0.35, alpha: 0.85))
        let stemX = stemUp ? pt.x + 9 : pt.x - 9
        let stemEndY = stemUp ? pt.y + stemHeight : pt.y - stemHeight
        ctx.move(to: CGPoint(x: stemX, y: pt.y))
        ctx.addLine(to: CGPoint(x: stemX, y: stemEndY))
        ctx.strokePath()
        ctx.restoreGState()
    }

    // Draw Beamed Pair Notes on Stave 1
    drawNote(at: CGPoint(x: 350, y: 612), stemUp: true, stemHeight: 52)
    drawNote(at: CGPoint(x: 410, y: 628), stemUp: true, stemHeight: 52)
    // Connecting Beam
    ctx.setLineWidth(7.0)
    ctx.setStrokeColor(CGColor(red: 0.18, green: 0.22, blue: 0.35, alpha: 0.85))
    ctx.move(to: CGPoint(x: 359, y: 664))
    ctx.addLine(to: CGPoint(x: 419, y: 680))
    ctx.strokePath()

    // Single Quarter Note
    drawNote(at: CGPoint(x: 480, y: 644), stemUp: false, stemHeight: 50)
    drawNote(at: CGPoint(x: 550, y: 596), stemUp: true, stemHeight: 52)

    // Stave 2 notes
    drawNote(at: CGPoint(x: 330, y: 468), stemUp: true, stemHeight: 50)
    drawNote(at: CGPoint(x: 400, y: 452), stemUp: true, stemHeight: 50)

    ctx.restoreGState() // End sheet clip
    ctx.restoreGState() // End sheet rotation

    // 3. Magnifying Glass (Search Accent)
    // Placed at bottom-right / center-right of the tile
    ctx.saveGState()
    let lensCenter = CGPoint(x: 610, y: 450)
    let lensRadius: CGFloat = 160.0

    // Handle (Angled downwards to bottom-right: ~ -45 degrees)
    ctx.saveGState()
    let handleAngle = -48.0 * .pi / 180.0
    ctx.translateBy(x: lensCenter.x, y: lensCenter.y)
    ctx.rotate(by: handleAngle)

    // Handle Shadow
    ctx.saveGState()
    ctx.setShadow(offset: CGSize(width: -8, height: -14), blur: 20, color: CGColor(red: 0.05, green: 0.08, blue: 0.2, alpha: 0.45))
    let handleLength: CGFloat = 230
    let handleWidth: CGFloat = 46
    let handleRect = CGRect(x: -handleWidth / 2, y: -(lensRadius + handleLength - 20), width: handleWidth, height: handleLength)
    let handlePath = CGPath(roundedRect: handleRect, cornerWidth: 22, cornerHeight: 22, transform: nil)
    ctx.addPath(handlePath)
    ctx.setFillColor(CGColor(red: 0.15, green: 0.18, blue: 0.32, alpha: 1.0))
    ctx.fillPath()
    ctx.restoreGState()

    // Handle Accent Grip Gradient
    ctx.addPath(handlePath)
    ctx.clip()
    let gripColors = [
        CGColor(red: 0.22, green: 0.28, blue: 0.44, alpha: 1.0),
        CGColor(red: 0.12, green: 0.14, blue: 0.25, alpha: 1.0)
    ] as CFArray
    if let gripGrad = CGGradient(colorsSpace: colorSpace, colors: gripColors, locations: [0.0, 1.0]) {
        ctx.drawLinearGradient(gripGrad,
                               start: CGPoint(x: -handleWidth/2, y: 0),
                               end: CGPoint(x: handleWidth/2, y: 0),
                               options: [])
    }
    // Handle metallic collar near lens
    let collarRect = CGRect(x: -handleWidth/2 - 2, y: -lensRadius - 35, width: handleWidth + 4, height: 35)
    ctx.setFillColor(CGColor(red: 0.4, green: 0.75, blue: 1.0, alpha: 0.9))
    ctx.fill(collarRect)

    ctx.restoreGState() // Handle rotation

    // Lens Ring Drop Shadow
    ctx.saveGState()
    ctx.setShadow(offset: CGSize(width: 0, height: -16), blur: 28, color: CGColor(red: 0.05, green: 0.1, blue: 0.25, alpha: 0.45))
    ctx.addArc(center: lensCenter, radius: lensRadius, startAngle: 0, endAngle: .pi * 2, clockwise: true)
    ctx.setLineWidth(32)
    ctx.setStrokeColor(CGColor(red: 0.2, green: 0.5, blue: 0.95, alpha: 1.0))
    ctx.strokePath()
    ctx.restoreGState()

    // Lens Ring Outer Metallic Gradient Border
    ctx.saveGState()
    let ringPath = CGMutablePath()
    ringPath.addArc(center: lensCenter, radius: lensRadius + 14, startAngle: 0, endAngle: .pi * 2, clockwise: true)
    ringPath.addArc(center: lensCenter, radius: lensRadius - 14, startAngle: 0, endAngle: .pi * 2, clockwise: true)
    ctx.addPath(ringPath)
    ctx.clip(using: .evenOdd)

    let ringColors = [
        CGColor(red: 0.45, green: 0.82, blue: 1.0, alpha: 1.0), // Vivid Cyan
        CGColor(red: 0.18, green: 0.45, blue: 0.95, alpha: 1.0), // Electric Blue
        CGColor(red: 0.10, green: 0.25, blue: 0.75, alpha: 1.0)  // Deep Blue
    ] as CFArray
    if let ringGrad = CGGradient(colorsSpace: colorSpace, colors: ringColors, locations: [0.0, 0.5, 1.0]) {
        ctx.drawLinearGradient(ringGrad,
                               start: CGPoint(x: lensCenter.x - lensRadius, y: lensCenter.y + lensRadius),
                               end: CGPoint(x: lensCenter.x + lensRadius, y: lensCenter.y - lensRadius),
                               options: [])
    }
    ctx.restoreGState()

    // Glass Interior (Magnifying effect inside lens)
    ctx.saveGState()
    ctx.addArc(center: lensCenter, radius: lensRadius - 14, startAngle: 0, endAngle: .pi * 2, clockwise: true)
    ctx.clip()

    // Glass tint
    let glassColors = [
        CGColor(red: 0.85, green: 0.95, blue: 1.0, alpha: 0.35),
        CGColor(red: 0.55, green: 0.80, blue: 1.0, alpha: 0.15)
    ] as CFArray
    if let glassGrad = CGGradient(colorsSpace: colorSpace, colors: glassColors, locations: [0.0, 1.0]) {
        ctx.drawLinearGradient(glassGrad,
                               start: CGPoint(x: lensCenter.x, y: lensCenter.y + lensRadius),
                               end: CGPoint(x: lensCenter.x, y: lensCenter.y - lensRadius),
                               options: [])
    }

    // Magnified golden musical note inside the glass lens!
    // Stave lines inside magnifier
    ctx.setLineWidth(4.5)
    ctx.setStrokeColor(CGColor(red: 0.18, green: 0.32, blue: 0.65, alpha: 0.5))
    for i in -2...2 {
        let ly = lensCenter.y + CGFloat(i) * 26
        ctx.move(to: CGPoint(x: lensCenter.x - 140, y: ly))
        ctx.addLine(to: CGPoint(x: lensCenter.x + 140, y: ly))
    }
    ctx.strokePath()

    // Big Magnified Beam Note (Glowing Cyan/Teal to Electric Blue)
    func drawMagnifiedNote(at pt: CGPoint, height: CGFloat = 85) {
        ctx.saveGState()
        ctx.translateBy(x: pt.x, y: pt.y)
        ctx.rotate(by: -22 * .pi / 180.0)
        let headRect = CGRect(x: -22, y: -16, width: 44, height: 32)
        ctx.setFillColor(CGColor(red: 0.05, green: 0.45, blue: 0.92, alpha: 1.0))
        ctx.fillEllipse(in: headRect)
        ctx.restoreGState()

        // Stem
        ctx.setLineWidth(7.0)
        ctx.setLineCap(.round)
        ctx.setStrokeColor(CGColor(red: 0.05, green: 0.45, blue: 0.92, alpha: 1.0))
        ctx.move(to: CGPoint(x: pt.x + 17, y: pt.y))
        ctx.addLine(to: CGPoint(x: pt.x + 17, y: pt.y + height))
        ctx.strokePath()
    }

    drawMagnifiedNote(at: CGPoint(x: lensCenter.x - 45, y: lensCenter.y - 30), height: 90)
    drawMagnifiedNote(at: CGPoint(x: lensCenter.x + 40, y: lensCenter.y - 8), height: 90)

    // Thick Beaming Bar
    ctx.setLineWidth(13.0)
    ctx.setLineCap(.round)
    ctx.setStrokeColor(CGColor(red: 0.05, green: 0.45, blue: 0.92, alpha: 1.0))
    ctx.move(to: CGPoint(x: lensCenter.x - 45 + 17, y: lensCenter.y - 30 + 90))
    ctx.addLine(to: CGPoint(x: lensCenter.x + 40 + 17, y: lensCenter.y - 8 + 90))
    ctx.strokePath()

    // Glass Reflection Curvature (diagonal white crescent)
    let glassReflectionColors = [
        CGColor(red: 1.0, green: 1.0, blue: 1.0, alpha: 0.45),
        CGColor(red: 1.0, green: 1.0, blue: 1.0, alpha: 0.0)
    ] as CFArray
    if let reflGrad = CGGradient(colorsSpace: colorSpace, colors: glassReflectionColors, locations: [0.0, 1.0]) {
        ctx.drawLinearGradient(reflGrad,
                               start: CGPoint(x: lensCenter.x - 70, y: lensCenter.y + 110),
                               end: CGPoint(x: lensCenter.x + 40, y: lensCenter.y - 40),
                               options: [])
    }

    ctx.restoreGState() // Glass clip

    // Finish
    ctx.restoreGState()
    img.unlockFocus()
    return img
}

func savePNG(image: NSImage, path: String) {
    guard let tiff = image.tiffRepresentation,
          let rep = NSBitmapImageRep(data: tiff),
          let png = rep.representation(using: .png, properties: [:]) else {
        print("Failed to convert image to PNG for \(path)")
        return
    }
    do {
        try png.write(to: URL(fileURLWithPath: path))
    } catch {
        print("Error saving PNG: \(error)")
    }
}

// Generate iconset
let fm = FileManager.default
let scriptDir = URL(fileURLWithPath: CommandLine.arguments[0]).deletingLastPathComponent().path
let rootDir = (scriptDir as NSString).deletingLastPathComponent
let iconsetDir = "\(rootDir)/build/ScoreFinder.iconset"
let resourcesDir = "\(rootDir)/Sources/ScoreFinderApp/Resources"

try? fm.removeItem(atPath: iconsetDir)
try? fm.createDirectory(atPath: iconsetDir, withIntermediateDirectories: true)
try? fm.createDirectory(atPath: resourcesDir, withIntermediateDirectories: true)

let sizes: [(String, CGFloat)] = [
    ("icon_16x16.png", 16),
    ("icon_16x16@2x.png", 32),
    ("icon_32x32.png", 32),
    ("icon_32x32@2x.png", 64),
    ("icon_128x128.png", 128),
    ("icon_128x128@2x.png", 256),
    ("icon_256x256.png", 256),
    ("icon_256x256@2x.png", 512),
    ("icon_512x512.png", 512),
    ("icon_512x512@2x.png", 1024)
]

print("Rendering icons...")
for (name, s) in sizes {
    let img = createIconImage(size: s)
    let filePath = "\(iconsetDir)/\(name)"
    savePNG(image: img, path: filePath)
}

let icnsPath = "\(resourcesDir)/AppIcon.icns"
let task = Process()
task.executableURL = URL(fileURLWithPath: "/usr/bin/iconutil")
task.arguments = ["-c", "icns", iconsetDir, "-o", icnsPath]
do {
    try task.run()
    task.waitUntilExit()
    if task.terminationStatus == 0 {
        print("Successfully created AppIcon.icns at: \(icnsPath)")
    } else {
        print("iconutil failed with code \(task.terminationStatus)")
        exit(1)
    }
} catch {
    print("Failed to run iconutil: \(error)")
    exit(1)
}
