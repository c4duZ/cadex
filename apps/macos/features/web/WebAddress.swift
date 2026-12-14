import AppKit
import CoreImage

/// The Cadex Web's address on this Mac, and its QR code for the phone's
/// camera (docs/spec/web.md, Ligar e abrir): the MagicDNS name when the
/// tailnet has one, the 100.x otherwise.
public enum WebAddress {
    /// `http://<name>:47102/`.
    public static func url(host: String, port: UInt16 = WebServer.port) -> String {
        "http://\(host):\(port)/"
    }

    /// The link the phone is given, always the same for the same settings and Mac: the page on the
    /// phone's home screen is bound to its exact origin (scheme, name, port), and so are its
    /// notices; a link that was http before Serve answered and https after, or the 100.x one day
    /// and the name another, left a home-screen app that no longer opened (the owner, 2026-12-14).
    /// With HTTPS on and a MagicDNS name, the https one whether Serve is up yet or not; else the
    /// http one by the name, or by the 100.x on a tailnet with no names.
    public static func phoneLink(https: Bool, dnsName: String, ip: String, port: UInt16, httpsPort: Int) -> String {
        if https, !dnsName.isEmpty { return "https://" + dnsName + (httpsPort == 443 ? "" : ":\(httpsPort)") + "/" }
        return url(host: dnsName.isEmpty ? ip : dnsName, port: port)
    }

    /// The QR code of `text`, about `side` points wide, black on white with the quiet border the
    /// readers need; nil if CoreImage cannot make one. A bitmap made once, at twice the points for a
    /// Retina screen: the CoreImage image it was (NSCIImageRep) was worked out again at every
    /// drawing, with a GPU context, 6 ms a drawing and the app from 6 to 215 MB in a test
    /// (2026-12-14), each time the status bar's Phone card opened. The last one is kept: the card
    /// opens on every pass of the pointer (one per size: the card's and the big one's).
    @MainActor
    public static func qrImage(_ text: String, side: CGFloat = 220) -> NSImage? {
        if let kept = codes[side], kept.text == text { return kept.image }
        guard let filter = CIFilter(name: "CIQRCodeGenerator") else { return nil }
        filter.setValue(Data(text.utf8), forKey: "inputMessage")
        filter.setValue("M", forKey: "inputCorrectionLevel")
        guard let code = filter.outputImage, code.extent.width > 0,
              let modules = CIContext(options: [.useSoftwareRenderer: true, .cacheIntermediates: false]).createCGImage(code, from: code.extent)
        else { return nil }
        // Whole points per module: a blurred module is a code the camera misses.
        let points = Int(max(1, (side / CGFloat(modules.width)).rounded(.down))) * modules.width
        let pixels = points * 2
        guard let bitmap = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: pixels, pixelsHigh: pixels, bitsPerSample: 8,
                                            samplesPerPixel: 1, hasAlpha: false, isPlanar: false, colorSpaceName: .deviceWhite,
                                            bytesPerRow: 0, bitsPerPixel: 0),
              let context = NSGraphicsContext(bitmapImageRep: bitmap) else { return nil }
        context.cgContext.interpolationQuality = .none
        context.cgContext.draw(modules, in: CGRect(x: 0, y: 0, width: pixels, height: pixels))
        bitmap.size = NSSize(width: points, height: points)
        let image = NSImage(size: bitmap.size)
        image.addRepresentation(bitmap)
        codes[side] = (text, image)
        return image
    }

    @MainActor private static var codes: [CGFloat: (text: String, image: NSImage)] = [:]
}
