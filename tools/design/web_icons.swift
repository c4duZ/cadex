// The Cadex Web's home-screen icons (plan 41 F) from docs/cadex-icon.png: the
// macOS icon has a margin, a shadow and its own rounded corners, and the
// iPhone wants a full square it rounds itself. This crops the tile, fills the
// corners with its dark edge and writes the sizes the page names.
//
//   swift tools/design/web_icons.swift
import AppKit

let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
let source = root.appendingPathComponent("docs/cadex-icon.png")
let out = root.appendingPathComponent("apps/macos/features/web/page")
guard let image = NSImage(contentsOf: source), let cg = image.cgImage(forProposedRect: nil, context: nil, hints: nil) else {
    fatalError("cannot read \(source.path)")
}
// The tile inside the 3200 px canvas: measured on the image, 236 to 2966 on both axes (app_icon.sh keeps it there).
let tile = CGRect(x: 236, y: 234, width: 2730, height: 2730)
guard let cropped = cg.cropping(to: tile) else { fatalError("crop") }
for (name, side) in [("icon-180.png", 180), ("icon-192.png", 192), ("icon-512.png", 512)] {
    let space = CGColorSpace(name: CGColorSpace.sRGB)!
    guard let context = CGContext(data: nil, width: side, height: side, bitsPerComponent: 8, bytesPerRow: 0, space: space,
                                  bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue) else { fatalError("context") }
    // The tile's edge color, under its transparent rounded corners.
    context.setFillColor(CGColor(srgbRed: 0x17 / 255, green: 0x19 / 255, blue: 0x1C / 255, alpha: 1))
    context.fill(CGRect(x: 0, y: 0, width: side, height: side))
    context.interpolationQuality = .high
    context.draw(cropped, in: CGRect(x: 0, y: 0, width: side, height: side))
    guard let png = context.makeImage().map({ NSBitmapImageRep(cgImage: $0) })?.representation(using: .png, properties: [:]) else { fatalError("png") }
    try! png.write(to: out.appendingPathComponent(name))
    print("wrote", name)
}
