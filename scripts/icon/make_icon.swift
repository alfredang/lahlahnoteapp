import AppKit
import ImageIO
import UniformTypeIdentifiers

// Renders the LahLah Note icon in the LahLah family style (same paper, white disc and ember ring
// as LahLah Card, PDF, Sketch, Voice and Video), with a notepad in the centre.
//
// Usage (from the repo root): swift scripts/icon/make_icon.swift [android repo]
// Writes the iPhone/iPad/Mac icon, then the Android and Play Store art when that repo exists.

let space = CGColorSpace(name: CGColorSpace.sRGB)!
func color(_ r: CGFloat, _ g: CGFloat, _ b: CGFloat, _ a: CGFloat = 1) -> CGColor {
    CGColor(colorSpace: space, components: [r, g, b, a])!
}
let ink = color(0.11, 0.106, 0.098)
let ember = color(0.91, 0.455, 0.231)
let white = color(1, 1, 1)

enum Style {
    case square      // opaque, full bleed: App Store, Play Store, website
    case layer       // no paper, inside Android's adaptive-icon safe area
    case monochrome  // the layer as one colour, for Android's themed icons
}

/// App Store icons must have no alpha channel.
func render(size: Int, style: Style) -> CGImage {
    let alpha: CGImageAlphaInfo = style == .square ? .noneSkipLast : .premultipliedLast
    let context = CGContext(data: nil, width: size, height: size, bitsPerComponent: 8, bytesPerRow: 0,
                            space: space, bitmapInfo: alpha.rawValue)!
    // Everything is drawn on a 1024 grid, origin at the bottom left.
    context.scaleBy(x: CGFloat(size) / 1024, y: CGFloat(size) / 1024)

    if style == .square {
        let paper = CGGradient(colorsSpace: space,
                               colors: [color(0.985, 0.978, 0.958), color(0.925, 0.912, 0.878)] as CFArray,
                               locations: [0, 1])!
        context.drawLinearGradient(paper, start: CGPoint(x: 0, y: 1024), end: CGPoint(x: 1024, y: 0), options: [])
    } else {
        context.translateBy(x: 512, y: 512)
        context.scaleBy(x: 0.74, y: 0.74)
        context.translateBy(x: -512, y: -512)
    }

    let mono = style == .monochrome
    let accent = mono ? ink : ember
    let centre = CGPoint(x: 512, y: 512)
    let radius: CGFloat = 390

    // The white disc with a soft shadow, then the ember ring.
    if !mono {
        context.saveGState()
        context.setShadow(offset: CGSize(width: 0, height: -14 * CGFloat(size) / 1024),
                          blur: 40 * CGFloat(size) / 1024, color: color(0, 0, 0, 0.2))
        context.setFillColor(white)
        context.addArc(center: centre, radius: radius, startAngle: 0, endAngle: .pi * 2, clockwise: false)
        context.fillPath()
        context.restoreGState()
    }
    context.setStrokeColor(accent)
    context.setLineWidth(52)
    context.addArc(center: centre, radius: radius - 26, startAngle: 0, endAngle: .pi * 2, clockwise: false)
    context.strokePath()

    // The notepad: an ink page with an ember binding strip along the top.
    let page = CGRect(x: 338, y: 272, width: 348, height: 448)
    let pagePath = CGPath(roundedRect: page, cornerWidth: 52, cornerHeight: 52, transform: nil)
    context.saveGState()
    context.addPath(pagePath)
    context.clip()
    context.setFillColor(accent)
    context.fill(CGRect(x: page.minX, y: 612, width: page.width, height: 108))
    context.restoreGState()
    context.setStrokeColor(ink)
    context.setLineWidth(34)
    context.addPath(pagePath)
    context.strokePath()

    // Three binding rings over the top edge, each with a gap around it so it reads at small sizes.
    for x in [CGFloat(425), 512, 599] {
        let ring = CGPath(roundedRect: CGRect(x: x - 16, y: 670, width: 32, height: 104),
                          cornerWidth: 16, cornerHeight: 16, transform: nil)
        if !mono {
            context.setStrokeColor(white)
            context.setLineWidth(20)
            context.addPath(ring)
            context.strokePath()
        }
        context.setFillColor(ink)
        context.addPath(ring)
        context.fillPath()
    }

    // The written lines, the last one still being written.
    context.setFillColor(ink)
    for bar in [CGRect(x: 408, y: 524, width: 208, height: 34),
                CGRect(x: 408, y: 446, width: 208, height: 34),
                CGRect(x: 408, y: 368, width: 124, height: 34)] {
        context.addPath(CGPath(roundedRect: bar, cornerWidth: 15, cornerHeight: 15, transform: nil))
        context.fillPath()
    }
    return context.makeImage()!
}

func png(_ image: CGImage) -> Data {
    let data = NSMutableData()
    let destination = CGImageDestinationCreateWithData(data, UTType.png.identifier as CFString, 1, nil)!
    CGImageDestinationAddImage(destination, image, nil)
    CGImageDestinationFinalize(destination)
    return data as Data
}

func write(_ data: Data, to path: String) {
    let url = URL(fileURLWithPath: path)
    try! FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
    try! data.write(to: url)
    print("Wrote \(path)")
}

/// The 1024x500 Google Play feature graphic: the icon's disc beside the name.
func featureGraphic() -> CGImage {
    let context = CGContext(data: nil, width: 1024, height: 500, bitsPerComponent: 8, bytesPerRow: 0,
                            space: space, bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)!
    let paper = CGGradient(colorsSpace: space,
                           colors: [color(0.985, 0.978, 0.958), color(0.925, 0.912, 0.878)] as CFArray,
                           locations: [0, 1])!
    context.drawLinearGradient(paper, start: CGPoint(x: 0, y: 500), end: CGPoint(x: 1024, y: 0), options: [])
    // The layer keeps the disc inside the middle 58% of its square, so draw it larger than it looks.
    context.interpolationQuality = .high
    context.draw(render(size: 1024, style: .layer), in: CGRect(x: -70, y: -30, width: 560, height: 560))
    func line(_ text: String, font: String, size: CGFloat, color: CGColor, y: CGFloat) {
        let string = NSAttributedString(string: text, attributes: [
            .font: NSFont(name: font, size: size)!, .foregroundColor: NSColor(cgColor: color)!])
        context.textPosition = CGPoint(x: 440, y: y)
        CTLineDraw(CTLineCreateWithAttributedString(string), context)
    }
    line("LahLah Note", font: "HelveticaNeue-Bold", size: 82, color: ink, y: 252)
    line("Handwriting notes, sketches & diagrams", font: "HelveticaNeue", size: 29, color: color(0.36, 0.35, 0.33), y: 194)
    return context.makeImage()!
}

// iOS rounds the icon itself, so it is an opaque square.
write(png(render(size: 1024, style: .square)), to: "Resources/Assets.xcassets/AppIcon.appiconset/AppIcon-1024.png")

let arguments = CommandLine.arguments.dropFirst()
let android = arguments.first ?? "../../Android/lahlahnoteapp"
if FileManager.default.fileExists(atPath: android) {
    let drawable = "\(android)/app/src/main/res/drawable-nodpi"
    write(png(render(size: 432, style: .layer)), to: "\(drawable)/ic_launcher_foreground.png")
    write(png(render(size: 432, style: .monochrome)), to: "\(drawable)/ic_launcher_monochrome.png")
    write(png(render(size: 512, style: .square)), to: "\(android)/store/assets/icon-512.png")
    write(png(featureGraphic()), to: "\(android)/store/assets/feature-1024x500.png")
}
