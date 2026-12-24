// Turns simulator captures into App Store screenshots.
//
//   xcrun swift AppStore/compose_screenshots.swift <folder of captures>
//
// Reads 2752 x 2064 PNG files named below. Writes a flattened copy of each to Screenshots/plain and a
// captioned version to Screenshots/captioned. Neither has an alpha channel, which App Store Connect rejects.
import AppKit

let captions = [
    ("01-ask", "Ask your own notes", "Every answer shows the notes it came from."),
    ("02-notes", "Write anything down", "Titles and tags are there when you want them."),
    ("03-channel", "Keep a topic to itself", "Limit a conversation to the notes you choose."),
    ("04-word-cloud", "See what keeps coming up", "Tap a word to find the notes behind it."),
    ("05-search", "Find it again in seconds", "Search every title and every word."),
    ("06-dark", "Made for quiet evenings", "Light and dark, portrait and landscape."),
    ("07-privacy", "Your notes stay on your iPad", "No account. No ads. No tracking.")
]
let size = CGSize(width: 2752, height: 2064)
let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent().appending(path: "Screenshots")
let captures = URL(fileURLWithPath: CommandLine.arguments[1], isDirectory: true)

func render(to url: URL, _ draw: (CGContext) -> Void) throws {
    let context = CGContext(
        data: nil, width: Int(size.width), height: Int(size.height), bitsPerComponent: 8, bytesPerRow: 0,
        space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue
    )!
    context.interpolationQuality = .high
    NSGraphicsContext.current = NSGraphicsContext(cgContext: context, flipped: false)
    draw(context)
    let png = NSBitmapImageRep(cgImage: context.makeImage()!).representation(using: .png, properties: [:])!
    try png.write(to: url)
}

/// Draws one centred line of text with its top edge `top` pixels below the top of the image.
func draw(_ text: String, font: NSFont, alpha: CGFloat, top: CGFloat) {
    let line = NSAttributedString(
        string: text, attributes: [.font: font, .foregroundColor: NSColor.white.withAlphaComponent(alpha)]
    )
    let bounds = line.size()
    line.draw(at: CGPoint(x: (size.width - bounds.width) / 2, y: size.height - top - bounds.height))
}

for (name, title, subtitle) in captions {
    let source = captures.appending(path: name + ".png")
    guard let image = NSImage(contentsOf: source)?.cgImage(forProposedRect: nil, context: nil, hints: nil),
          image.width == Int(size.width), image.height == Int(size.height) else {
        fatalError("\(source.path) is missing or is not 2752 x 2064")
    }
    try render(to: root.appending(path: "plain/\(name).png")) { context in
        context.draw(image, in: CGRect(origin: .zero, size: size))
    }
    try render(to: root.appending(path: "captioned/\(name).png")) { context in
        let colors = [NSColor(srgbRed: 0.15, green: 0.38, blue: 0.39, alpha: 1).cgColor,
                      NSColor(srgbRed: 0.07, green: 0.20, blue: 0.24, alpha: 1).cgColor]
        let gradient = CGGradient(colorsSpace: CGColorSpace(name: CGColorSpace.sRGB)!, colors: colors as CFArray, locations: nil)!
        context.drawLinearGradient(gradient, start: CGPoint(x: size.width, y: size.height), end: .zero, options: [])

        draw(title, font: .systemFont(ofSize: 124, weight: .bold), alpha: 1, top: 92)
        draw(subtitle, font: .systemFont(ofSize: 62, weight: .regular), alpha: 0.82, top: 258)

        let screen = CGRect(x: 0, y: 0, width: size.width * 0.78, height: size.height * 0.78)
            .offsetBy(dx: size.width * 0.11, dy: 60)
        let frame = CGPath(roundedRect: screen, cornerWidth: 46, cornerHeight: 46, transform: nil)
        context.saveGState()
        context.setShadow(offset: CGSize(width: 0, height: -12), blur: 70, color: NSColor.black.withAlphaComponent(0.45).cgColor)
        context.addPath(frame)
        context.setFillColor(.black)
        context.fillPath()
        context.restoreGState()
        context.addPath(frame)
        context.clip()
        context.draw(image, in: screen)
    }
    print("Composed \(name)")
}
