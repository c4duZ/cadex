import Foundation

/// `layout.json` beside settings.json: what the owner changed of the panes' look (PaneLook). On
/// first use the app writes it with only a note, and the whole default in `layout.default.json`,
/// read-only, rewritten each start so it follows the app; the owner's file keeps only what they
/// set (the tiling spec, 2026-12-06). CADEX_LAYOUT_FILE points elsewhere (tests, perf).
@MainActor
enum PaneLookFile {
    private static var cache: (date: Date?, look: PaneLook)?

    static var file: URL {
        if let path = ProcessInfo.processInfo.environment["CADEX_LAYOUT_FILE"], !path.isEmpty {
            return URL(fileURLWithPath: path)
        }
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        return base.appendingPathComponent("Cadex/layout.json")
    }

    /// The look now: read again only when the file's date changed.
    static var current: PaneLook {
        let date = (try? FileManager.default.attributesOfItem(atPath: file.path))?[.modificationDate] as? Date
        if let cache, cache.date == date { return cache.look }
        let look = read()
        cache = (date, look)
        return look
    }

    private static func read() -> PaneLook {
        guard let data = try? Data(contentsOf: file) else { return PaneLook() }
        guard let json = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any] else {
            NSLog("layout.json: não é um objeto JSON; valem os padrões")
            return PaneLook()
        }
        let (look, problems) = PaneLook.parse(json)
        problems.forEach { NSLog("layout.json: %@", $0) }
        return look
    }

    /// The note file on first use and the defaults beside it.
    static func prepare() {
        let manager = FileManager.default
        let folder = file.deletingLastPathComponent()
        try? manager.createDirectory(at: folder, withIntermediateDirectories: true)
        if !manager.fileExists(atPath: file.path) {
            let note = """
            {
              "_leia": "Os painéis em mosaico. Copie para cá só o que quiser mudar de layout.default.json (o padrão, só leitura). Vale no próximo ⌘D ou troca de foco."
            }

            """
            try? note.write(to: file, atomically: true, encoding: .utf8)
        }
        let defaults = folder.appendingPathComponent("layout.default.json")
        try? manager.setAttributes([.posixPermissions: 0o644], ofItemAtPath: defaults.path)
        try? defaultText.write(to: defaults, atomically: true, encoding: .utf8)
        try? manager.setAttributes([.posixPermissions: 0o444], ofItemAtPath: defaults.path)
    }

    /// Every key with its default and range (docs/spec/tabs.md, "Mosaico").
    static let defaultText = """
    {
      "_leia": "O padrão de cada ajuste dos painéis. Só leitura: copie para layout.json o que quiser mudar.",
      "mainShare": 0.55,
      "mainShareWide": 0.4,
      "twoColumnsFrom": 5,
      "pageShare": 0.5,
      "focusLine": 1.5,
      "focusColor": "",
      "focusOpacity": 0.55,
      "restAlpha": 0.78,
      "gap": 10,
      "gapsShowDesktop": false,
      "paneOpacity": 0.9,
      "_faixas": "mainShare, mainShareWide e pageShare 0.2–0.8; twoColumnsFrom 3–12; focusLine 0–6 pt; focusColor \\"#rrggbb\\" (vazio: a cor de destaque do tema); focusOpacity 0–1; restAlpha 0.2–1; gap 0–40 pt; paneOpacity 0.3–1"
    }

    """
}
