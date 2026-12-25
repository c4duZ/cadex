import AppKit
import Icons
import Menus
import StatusBar
import Strings
import UILooks
import Web

/// The Phone item: can I answer from afar? Its card says whether a phone uses Cadex (the Cadex Web,
/// docs/spec/web.md) and turns it on and off in place; the QR code is in a sheet, only to add a
/// device (the card had a code and no button, 2026-12-14 to 2026-12-25).
extension WindowSession {
    func makePhoneItem() -> StatusItem {
        let label = StatusLabel(icon: .qrCode, tip: T("Cadex on your phone", "O Cadex no celular"))
        label.text = T("Phone", "Celular")
        let card = attachCard(to: label) { [weak self] close in self?.phoneCard(close: close) ?? NSView() }
        phoneWorker.onChange = { [weak card] in card?.refresh() }
        card.onOpenChange = { [weak self] open in if !open { self?.phoneWorker.forgetProblem() } }
        return StatusItem(id: "phone", title: T("Phone", "Celular"),
                          subtitle: T("Whether a phone uses Cadex, and the code to add one", "Se um telefone usa o Cadex, e o código para ligar outro"),
                          icon: .qrCode, side: .right, view: label)
    }

    private func phoneCard(close: @escaping () -> Void) -> NSView {
        let header = StatusCard.Block.header(T("Phone", "Celular"))
        guard settings.store.settings.web.enabled, phoneWorker.phases["on"] == nil else {
            return StatusCard.build([header, .say(T("Answer the agents from anywhere, on your phone.", "Responda aos agentes de qualquer lugar, pelo telefone.")),
                                     .actions([phoneWorker.action(T("Turn on", "Ligar"), key: "on", primary: true, running: T("Turning on…", "Ligando…"), done: T("On", "Ligado"),
                                                                  again: T("Try again", "Tentar de novo")) { [weak self] in await self?.turnPhoneOn() }])], close: close)
        }
        var blocks = [header]
        let off = StatusCard.Action(T("Turn off", "Desligar"), stays: true) { [weak self] in
            _ = self?.commands.run("web.toggle")
            self?.phoneWorker.onChange()
        }
        guard WebWiring.isListening else {
            blocks += [.say(phoneOff(), warn: true), .actions([off])]
            return StatusCard.build(blocks, close: close)
        }
        let last = WebServer.shared.lastPhone
        let device = last.map { $0.device.isEmpty ? T("Your phone", "Seu telefone") : T("Your \($0.device)", "Seu \($0.device)") }
        if let device, WebServer.shared.count > 0 {
            blocks.append(.say(T("\(device) is using Cadex now.", "\(device) está usando o Cadex agora.")))
        } else if let device, let last {
            blocks.append(.say(T("\(device) is linked to Cadex. Used \(Self.ago(last.at)) ago.", "\(device) está ligado ao Cadex. Usado há \(Self.ago(last.at)).")))
        } else {
            blocks.append(.say(T("On, with no phone linked yet.", "Ligado, ainda sem nenhum telefone.")))
        }
        if settings.store.settings.web.https, !WebWiring.httpsProblem.isEmpty {
            blocks.append(.note(T("HTTPS is not up yet: ", "O HTTPS ainda não subiu: ") + WebWiring.httpsProblem, warn: true))
        }
        blocks.append(.actions([.init(last == nil ? T("Link a phone…", "Ligar um telefone…") : T("Link another device…", "Ligar outro aparelho…"),
                                      primary: last == nil, run: act("web.show-address")), off]))
        return StatusCard.build(blocks, close: close)
    }

    /// Why a Cadex Web that is on has no address.
    private func phoneOff() -> String {
        guard settings.store.settings.machines.tailscale else {
            return T("The phone comes in through Tailscale, and Settings › Machines and SSH has it off.",
                     "O telefone entra pelo Tailscale, e ele está desligado em Configurações › Máquinas e SSH.")
        }
        return T("Waiting for Tailscale: is it running and logged in on this Mac?", "Esperando o Tailscale: ele está rodando e com login neste Mac?")
    }

    /// On, and up to 8 s for the address; what is missing when there is none (it stays on and keeps trying).
    private func turnPhoneOn() async -> String? {
        if !settings.store.settings.web.enabled { _ = commands.run("web.toggle") }
        for _ in 0..<40 {
            if WebWiring.isListening { return nil }
            try? await Task.sleep(for: .milliseconds(200))
        }
        return phoneOff()
    }
}
