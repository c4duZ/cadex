import AppKit
import CommandPalette
import Machines
import Strings
import Web

/// The Cadex Web (docs/spec/web.md, plan 41 A): the listener on this Mac's
/// tailnet address, port 47102, for the owner's devices (WhoIs, the machines
/// feature's TailnetListener), each connection handed to the web feature.
/// On with web.enabled and machines.tailscale; until the tailnet answers
/// (Tailscale starting, logged out), it tries again every 30 s.
@MainActor
enum WebWiring {
    static let listener: TailnetListener = {
        let listener = TailnetListener()
        listener.onAccepted = { WebServer.shared.accept($0) }
        return listener
    }()
    private(set) static var enabled = false
    /// This Mac's name on the tailnet (MagicDNS, else the 100.x); empty while not listening.
    private(set) static var host = ""
    /// This Mac's 100.x and its tailnet user, for the local servers' ports (WebOpenWiring.swift).
    private(set) static var ip = ""
    private(set) static var owner = ""
    private static var retry: Timer?
    static let retryEvery: TimeInterval = 30

    static var isListening: Bool { listener.isListening && !host.isEmpty }

    /// From settings: web.enabled with machines.tailscale on.
    static func apply(enabled on: Bool) {
        guard on != enabled else { return }
        enabled = on
        if on { return listen() }
        retry?.invalidate()
        retry = nil
        listener.stop()
        host = ""
        ip = ""
        WebForwards.stopAll()
        WebServer.shared.closeAll()
    }

    /// Finds this Mac on the tailnet and listens there; `done` says whether it is listening.
    static func listen(_ done: ((Bool) -> Void)? = nil) {
        MachinesController.shared.selfOnTailnet { me in
            guard enabled else { return done?(false) ?? () }
            guard let me, listener.start(ip: me.ip, owner: me.ownerID, port: WebServer.port) else {
                scheduleRetry()
                return done?(false) ?? ()
            }
            host = me.address
            ip = me.ip
            owner = me.ownerID
            retry?.invalidate()
            retry = nil
            done?(true)
        }
    }

    private static func scheduleRetry() {
        guard retry == nil else { return }
        retry = Timer.scheduledTimer(withTimeInterval: retryEvery, repeats: true) { _ in
            MainActor.assumeIsolated { if enabled, !isListening { listen() } }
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
                          url: WebAddress.url(host: WebWiring.host))
        }
    }

    private func webAlert(_ title: String, _ words: String, url: String?) {
        let alert = NSAlert()
        alert.messageText = title
        alert.informativeText = url.map { words + "\n\n" + $0 } ?? words
        if let url, let image = WebAddress.qrImage(url) {
            let view = NSImageView(image: image)
            view.frame = NSRect(origin: .zero, size: image.size)
            alert.accessoryView = view
            alert.addButton(withTitle: T("Copy Link", "Copiar link"))
        }
        alert.addButton(withTitle: T("Done", "Pronto"))
        alert.beginSheetModal(for: window) { response in
            guard let url, response == .alertFirstButtonReturn else { return }
            NSPasteboard.general.clearContents()
            NSPasteboard.general.setString(url, forType: .string)
        }
    }
}
