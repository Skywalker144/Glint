import AppKit
import Foundation

let root = URL(fileURLWithPath: FileManager.default.currentDirectoryPath)
let iconURL = root.appendingPathComponent("build/icon.png")
let symbolURL = root.appendingPathComponent("build/menubar-icon.svg")
guard let image = NSImage(contentsOf: iconURL),
      let symbolImage = NSImage(contentsOf: symbolURL) else {
    fatalError("Unable to load build/icon.png or build/menubar-icon.svg")
}

func writePNG(_ image: NSImage, size: Int, to url: URL) throws {
    guard let bitmap = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: size, pixelsHigh: size,
                                       bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true,
                                       isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0),
          let context = NSGraphicsContext(bitmapImageRep: bitmap) else {
        fatalError("Unable to create icon bitmap")
    }
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = context
    context.imageInterpolation = .high
    image.draw(in: NSRect(x: 0, y: 0, width: size, height: size), from: .zero, operation: .copy, fraction: 1)
    NSGraphicsContext.restoreGraphicsState()
    guard let data = bitmap.representation(using: .png, properties: [:]) else {
        fatalError("Unable to encode icon PNG")
    }
    try data.write(to: url)
}

try writePNG(image, size: 256, to: root.appendingPathComponent("Sources/Glint/Resources/AppIcon.png"))
let iconset = URL(fileURLWithPath: CommandLine.arguments[1], isDirectory: true)
for size in [16, 32, 128, 256, 512] {
    try writePNG(image, size: size, to: iconset.appendingPathComponent("icon_\(size)x\(size).png"))
    try writePNG(image, size: size * 2, to: iconset.appendingPathComponent("icon_\(size)x\(size)@2x.png"))
}

guard let pdfData = CFDataCreateMutable(nil, 0), let consumer = CGDataConsumer(data: pdfData) else {
    fatalError("Unable to create icon PDF data")
}
var bounds = CGRect(x: 0, y: 0, width: 18, height: 18)
guard let pdfContext = CGContext(consumer: consumer, mediaBox: &bounds, nil) else {
    fatalError("Unable to create icon PDF context")
}
pdfContext.beginPDFPage(nil)
NSGraphicsContext.saveGraphicsState()
NSGraphicsContext.current = NSGraphicsContext(cgContext: pdfContext, flipped: false)
symbolImage.draw(in: bounds, from: .zero, operation: .sourceOver, fraction: 1)
NSGraphicsContext.restoreGraphicsState()
pdfContext.endPDFPage()
pdfContext.closePDF()
try (pdfData as Data).write(to: root.appendingPathComponent("Sources/Glint/Resources/MenuBarIcon.pdf"))
