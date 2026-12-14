import AppKit
import CommandPalette
import Machines
import Strings
import Web

/// The Cadex Web (docs/spec/web.md, plan 41): the listener on this Mac's
/// tailnet address (web.port, 47102), for the owner's devices (WhoIs, the
/// machines feature's TailnetListener), each connection handed to the web
/// feature; with web.https, also the loopback port the owner's `tailscale
/// serve` passes the phone's HTTPS to (ADR 0044). On with web.enabled and
/// machines.tailscale; until the tailnet answers (Tailscale starting, logged
/// out), it tries again every 30 s.
@MainActor
enum WebWiring {
    struct Config: Equatable {
        var enabled = false
        var port = 47_102
        var https = false
        var httpsPort = 8443
    }

    static let listener: TailnetListener = {
        let listener = TailnetListener()
        listener.onAccepted = { WebServer.shared.accept($0) }
        return listener
    }()
    static let loopback: WebLoopback = {
        let loopback = WebLoopback()
        loopback.onAccepted = { WebServer.shared.accept($0, viaServe: true) }
        return loopback
    }()
    private(set) static var config = Config()
    static var enabled: Bool { config.enabled }
    static var port: UInt16 { UInt16(clamping: config.port) }
    /// This Mac's name on the tailnet (MagicDNS, else the 100.x); empty while not listening.
    private(set) static var host = ""
    /// This Mac's 100.x and its tailnet user, for the local servers' ports (WebOpenWiring.swift).
    private(set) static var ip = ""
    private(set) static var owner = ""
    /// The HTTPS address once `tailscale serve` took it, or why not.
    private(set) static var httpsURL = ""
    private(set) static var httpsProblem = ""
    /// What Cadex served for the HTTPS, to undo only that (ADR 0030).
    private static var served: TailnetShare?
    private static var retry: Timer?
    static let retryEvery: TimeInterval = 30

    static var isListening: Bool { listener.isListening && !host.isEmpty }
    /// This Mac's MagicDNS name, empty on a tailnet without names.
    private(set) static var dnsName = ""
    /// The link the phone opens, the same whatever Serve answered (WebAddress.phoneLink); nil while
    /// not listening. Serve not up is said beside it (httpsProblem), never by another link.
    static var link: String? {
        guard isListening else { return nil }
        return WebAddress.phoneLink(https: config.https, dnsName: dnsName, ip: ip, port: port, httpsPort: config.httpsPort)
    }

    /// From settings: web.* with machines.tailscale on.
    static func apply(_ next: Config) {
        guard next != config else { return }
        let before = config
        config = next
        if !next.enabled || next.port != before.port { stopAll() }
        if !next.https || !next.enabled || next.port != before.port || next.httpsPort != before.httpsPort { stopHTTPS() }
        if next.enabled { listen() }
    }

    private static func stopAll() {
        retry?.invalidate()
        retry = nil
        listener.stop()
        host = ""
        ip = ""
        dnsName = ""
        WebForwards.stopAll()
        WebServer.shared.closeAll()
    }

    /// Finds this Mac on the tailnet and listens there; `done` says whether it is listening.
    static func listen(_ done: ((Bool) -> Void)? = nil) {
        MachinesController.shared.selfOnTailnet { me in
            guard config.enabled else { return done?(false) ?? () }
            guard let me, listener.isListening || listener.start(ip: me.ip, owner: me.ownerID, port: port) else {
                scheduleRetry()
                return done?(false) ?? ()
            }
            host = me.address
            ip = me.ip
            dnsName = me.dnsName
            owner = me.ownerID
            WebServer.shared.ownerLogin = me.owner
            retry?.invalidate()
            retry = nil
            if config.https, served == nil { startHTTPS() }
            done?(true)
        }
    }

    /// The loopback port, then `tailscale serve` on web.httpsPort to it.
    private static func startHTTPS() {
        let local = config.port + 1
        guard loopback.isListening || loopback.start(port: UInt16(clamping: local)) else {
            httpsProblem = "Port \(local) on this Mac is taken; change web.port."
            return
        }
        let share = TailnetShare(httpsPort: config.httpsPort, localPort: local, isPublic: false)
        served = share
        Task {
            switch await MachinesController.shared.serve(localPort: share.localPort, httpsPort: share.httpsPort) {
            case .success(let url):
                httpsURL = url
                httpsProblem = ""
            case .failure(.message(let words)):
                served = nil
                httpsURL = ""
                httpsProblem = words
            }
        }
    }

    private static func stopHTTPS() {
        loopback.stop()
        httpsURL = ""
        httpsProblem = ""
        guard let share = served else { return }
        served = nil
        Task { _ = await MachinesController.shared.stopSharing(share) }
    }

    private static func scheduleRetry() {
        guard retry == nil else { return }
        retry = Timer.scheduledTimer(withTimeInterval: retryEvery, repeats: true) { _ in
            MainActor.assumeIsolated { if config.enabled, !isListening { listen() } }
        }
    }
}

extension WindowSession {
    func webCommands() -> [Command] {
        WebCommands.all(.init(isOn: { WebWiring.enabled },
                              toggle: { [weak self] in self?.settings.store.update { $0.web.enabled.toggle() } },
                              showAddress: { [weak self] in self?.showWebAddress() }))
    }

    /// web.show-address: the link and its QR code, with Copy; without the
    /// tailnet, why not.
    func showWebAddress() {
        // Off, the listener never starts and the answer read "not on a tailnet": say it is off, and
        // turn it on with one click (the bar's Phone item leads here, 2026-12-14).
        guard settings.store.settings.web.enabled else { return askToTurnWebOn() }
        guard settings.store.settings.machines.tailscale else {
            return webAlert(T("The Cadex Web needs Tailscale", "O Cadex Web precisa do Tailscale"),
                            T("Settings › Machines and SSH › Tailnet machines is off.",
                              "Configurações › Máquinas e SSH › Máquinas da tailnet está desligado."), url: nil)
        }
        WebWiring.listen { [weak self] listening in
            guard let self else { return }
            guard listening else {
                return self.webAlert(T("This Mac is not on a tailnet", "Este Mac não está numa tailnet"),
                                     T("Is Tailscale running and logged in? Cadex tries again every 30 s.",
                                       "O Tailscale está rodando e com login? O Cadex tenta de novo a cada 30 s."), url: nil)
            }
            self.webAlert(T("Open on your phone", "Abra no celular"),
                          T("With Tailscale on in the phone, point its camera at the code, open the link and, in Safari, Share › Add to Home Screen.",
                            "Com o Tailscale ligado no celular, aponte a câmera para o código, abra o link e, no Safari, Compartilhar › Adicionar à Tela de Início."),
                          url: WebWiring.link)
        }
    }

    private func askToTurnWebOn() {
        let alert = NSAlert()
        alert.messageText = T("The Cadex Web is off", "O Cadex Web está desligado")
        alert.informativeText = T("Turn it on to open Cadex on your phone, through your tailnet: only your own devices.",
                                  "Ligue para abrir o Cadex no celular, pela sua tailnet: só os seus aparelhos.")
        alert.addButton(withTitle: T("Turn On", "Ligar"))
        alert.addButton(withTitle: T("Cancel", "Cancelar"))
        alert.beginSheetModal(for: window) { [weak self] response in
            guard let self, response == .alertFirstButtonReturn else { return }
            _ = self.commands.run("web.toggle")
            // The listener starts with the setting; the address comes once it answers.
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) { [weak self] in self?.showWebAddress() }
        }
    }

    private func webAlert(_ title: String, _ words: String, url: String?) {
        let alert = NSAlert()
        alert.messageText = title
        alert.informativeText = words
        // The code big, the link under it (the owner, 2026-12-14: the link came above the code).
        if let url, let image = WebAddress.qrImage(url, side: 280) {
            alert.accessoryView = Self.codeAndLink(image, url)
            alert.addButton(withTitle: T("Copy Link", "Copiar link"))
        }
        alert.addButton(withTitle: T("Done", "Pronto"))
        perfAnswer(alert, accept: false)
        alert.beginSheetModal(for: window) { response in
            guard let url, response == .alertFirstButtonReturn else { return }
            NSPasteboard.general.clearContents()
            NSPasteboard.general.setString(url, forType: .string)
        }
    }

    /// The QR code with its link under it, selectable, as the alert's accessory (sized by hand: an
    /// alert lays its accessory out by its frame).
    private static func codeAndLink(_ image: NSImage, _ url: String) -> NSView {
        let width = max(image.size.width, 300)
        let picture = NSImageView(frame: NSRect(x: (width - image.size.width) / 2, y: 28, width: image.size.width, height: image.size.height))
        picture.image = image
        let link = NSTextField(labelWithString: url)
        link.isSelectable = true
        link.alignment = .center
        link.lineBreakMode = .byTruncatingMiddle
        link.frame = NSRect(x: 0, y: 0, width: width, height: 20)
        let box = NSView(frame: NSRect(x: 0, y: 0, width: width, height: image.size.height + 28))
        box.addSubview(picture)
        box.addSubview(link)
        return box
    }
}
