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

    /// The QR code of `text`, `side` points wide, black on white with the
    /// quiet border the readers need; nil if CoreImage cannot make one.
    @MainActor
    public static func qrImage(_ text: String, side: CGFloat = 220) -> NSImage? {
        guard let filter = CIFilter(name: "CIQRCodeGenerator") else { return nil }
        filter.setValue(Data(text.utf8), forKey: "inputMessage")
        filter.setValue("M", forKey: "inputCorrectionLevel")
        guard let code = filter.outputImage, code.extent.width > 0 else { return nil }
        // Whole-pixel scale: a blurred module is a code the camera misses.
        let scale = max(1, (side / code.extent.width).rounded(.down))
        let scaled = code.transformed(by: CGAffineTransform(scaleX: scale, y: scale))
        let representation = NSCIImageRep(ciImage: scaled)
        let image = NSImage(size: representation.size)
        image.addRepresentation(representation)
        return image
    }
}
