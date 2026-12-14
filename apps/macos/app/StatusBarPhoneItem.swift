import AppKit
import Menus
import StatusBar
import Strings
import UILooks
import Web

/// "Phone" in the status bar: the Cadex Web's link for the phone, which lived only in ⌘K (the owner,
/// 2026-12-14: "sinto falta de ser mostrado em algum lugar"). The pointer over it shows the QR code
/// small with the link; the click runs web.show-address, the code big with the link under it and
/// Copy; off or with no tailnet, the card and the click say why.
extension WindowSession {
    func makePhoneItem() -> StatusItem {
        let label = StatusLabel(icon: .deviceMobile, tip: T("Open Cadex on your phone", "Abrir o Cadex no celular"))
        label.text = T("Phone", "Celular")
        let card = attachCard(to: label) { [weak self] close in self?.phoneCard(close: close) ?? NSView() }
        label.onClick = { [weak self] in
            card.close()
            _ = self?.commands.run("web.show-address")
        }
        return StatusItem(id: "phone", title: T("Phone", "Celular"),
                          subtitle: T("The Cadex Web's link and QR code for your phone", "O link e o QR code do Cadex Web para o celular"),
                          icon: .deviceMobile, side: .right, view: label)
    }

    /// The code small and the link; or why there is none.
    private func phoneCard(close: @escaping () -> Void) -> NSView {
        var blocks: [StatusCard.Block] = [.header(T("Phone", "Celular"), detail: "Cadex Web")]
        if let link = WebWiring.link, let code = WebAddress.qrImage(link, side: 150) {
            blocks.append(.picture(code, caption: link))
            if settings.store.settings.web.https, !WebWiring.httpsProblem.isEmpty {
                blocks.append(.note(T("HTTPS is not up yet: ", "O HTTPS ainda não subiu: ") + WebWiring.httpsProblem, warn: true))
            }
            blocks += [
                       .note(T("Point the phone's camera at it, with Tailscale on in the phone. Click for a bigger code.",
                               "Aponte a câmera do celular, com o Tailscale ligado nele. Clique para o código maior."))]
        } else if !settings.store.settings.web.enabled {
            blocks.append(.note(T("The Cadex Web is off. Click to turn it on.", "O Cadex Web está desligado. Clique para ligar.")))
        } else {
            blocks.append(.note(T("Waiting for the tailnet: is Tailscale running and logged in?",
                                  "Esperando a tailnet: o Tailscale está rodando e com login?"), warn: true))
        }
        return StatusCard.build(blocks, close: close)
    }
}
