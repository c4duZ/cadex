import AppKit
import Icons
import Machines
import Menus
import SSH
import StatusBar
import Strings
import UILooks
import Worktrees

/// The Machines item: did one go down, and which is free for a task? One item where SSH and
/// Tailscale were two and the environment a third (the owner, 2026-12-25). The bar only names it: a
/// machine down is an ordinary day. Nothing is read until the card opens.
extension WindowSession {
    func makeMachinesItem() -> StatusItem {
        let label = StatusLabel(icon: .hardDrives, tip: T("Your other machines", "As suas outras máquinas"))
        label.text = T("Machines", "Máquinas")
        let card = attachCard(to: label) { [weak self] close in self?.machinesCard(close: close) ?? NSView() }
        machinesWorker.onChange = { [weak card] in card?.refresh() }
        var tokens: (UUID, UUID)?
        card.onOpenChange = { [weak self, weak card] open in
            if open {
                SSHLoads.shared.onChange = { card?.refresh() }
                tokens = (SSHController.shared.watch { card?.refresh() },
                          MachinesController.shared.watch { [weak self] in self?.readLoads(); card?.refresh() })
                self?.readLoads()
            } else if let (ssh, tailnet) = tokens {
                SSHController.shared.stop(ssh)
                MachinesController.shared.stop(tailnet)
                tokens = nil
                self?.machinesWorker.forgetProblem()
            }
        }
        return StatusItem(id: "machines", title: T("Machines", "Máquinas"),
                          subtitle: T("Your devices on Tailscale and your SSH servers: which are up, which is free",
                                      "Os seus aparelhos no Tailscale e os seus servidores SSH: quais estão no ar, qual está livre"),
                          icon: .hardDrives, side: .right, view: label)
    }

    /// A machine as the card says it, whatever way leads to it.
    struct CardMachine {
        var name: String
        /// What ssh is given; empty when Cadex does not know with which user.
        var destination: String
        var ssh: SSHHost?
        var tailnet: Machine?
        var isUp: Bool?
        var isTesting = false
        var down = ""
        var load: SSHLoad?
        var isReading = false
    }

    /// The servers of ~/.ssh/config, then the tailnet's machines that are not one of them. A phone runs
    /// no task and takes no ssh: it is not listed.
    func cardMachines() -> [CardMachine] {
        let ssh = SSHController.shared, tailnet = MachinesController.shared.status
        var others = (tailnet?.isRunning == true ? tailnet?.others ?? [] : []).filter { !["ios", "android", "tvos"].contains($0.os.lowercased()) }
        var out: [CardMachine] = ssh.hosts.map { host in
            let names = Set([host.hostName, host.alias].map { $0.lowercased() })
            let same = others.firstIndex { !names.isDisjoint(with: [$0.name, $0.dnsName, $0.ip].map { $0.lowercased() }) }
            var machine = CardMachine(name: host.alias, destination: host.alias, ssh: host)
            if let same { machine.tailnet = others.remove(at: same) }
            switch ssh.reach[host.alias] ?? .unknown {
            case .up: machine.isUp = true
            case .down:
                machine.isUp = false
                machine.down = T("down", "fora do ar") + (ssh.lastUp[host.alias].map { T(" for ", " há ") + Self.ago($0) } ?? "")
            case .testing: machine.isTesting = true
            case .proxied, .unknown: break
            }
            return machine
        }
        let users = settings.store.settings.machines.users
        out += others.map { machine in
            CardMachine(name: machine.name, destination: users[machine.address].map { $0 + "@" + machine.address } ?? "", tailnet: machine, isUp: machine.online,
                        down: T("off", "desligada") + (machine.lastSeen.map { T(" for ", " há ") + Self.ago($0) } ?? ""))
        }
        for i in out.indices {
            out[i].load = SSHLoads.shared.loads[out[i].destination]
            out[i].isReading = SSHLoads.shared.reading.contains(out[i].destination)
        }
        return out
    }

    /// Load and disk of the ones up, by the owner's own key (docs/adr/0052-status-bar-answers.md).
    private func readLoads(force: Bool = false) {
        guard SSHController.shared.pings else { return }
        SSHLoads.shared.read(cardMachines().filter { $0.isUp != false && !$0.destination.isEmpty && $0.ssh?.proxy == nil }.map(\.destination), force: force)
    }

    /// The one to send a task to: up, read and with nothing to do.
    static func free(_ machines: [CardMachine]) -> CardMachine? { machines.first { $0.isUp == true && $0.load?.isFree == true } }

    static func machinesSentence(_ machines: [CardMachine]) -> String {
        guard !machines.isEmpty else { return T("No machine yet. An SSH host or Tailscale shows up here.", "Nenhuma máquina ainda. Um host SSH ou o Tailscale aparece aqui.") }
        var said: [String] = []
        if machines.allSatisfy({ $0.isUp == true }) { said.append(T("All up.", "Tudo no ar.")) }
        if let free = free(machines) { said.append(T("\(free.name) is free for a task.", "\(free.name) está livre para uma tarefa.")) }
        if let full = machines.first(where: { $0.isUp != false && $0.load?.isFull == true }) {
            said.append(T("The disk of \(full.name) is filling up.", "O disco de \(full.name) está enchendo."))
        }
        if said.isEmpty {
            if machines.contains(where: { $0.isTesting || $0.isReading }) { return T("Measuring…", "Medindo…") }
            let up = machines.filter { $0.isUp == true }.count
            return T("\(up) of \(machines.count) up.", "\(up) de \(machines.count) no ar.")
        }
        return said.joined(separator: " ")
    }

    private func row(_ machine: CardMachine) -> StatusCard.Row {
        let value: String, warn = machine.isUp != false && machine.load?.isFull == true
        if machine.isTesting || (machine.isReading && machine.load == nil) { value = T("measuring…", "medindo…")
        } else if machine.isUp == false { value = machine.down
        } else if let load = machine.load {
            value = load.isFull || !load.isFree ? load.disk.map { T("disk \($0)%", "disco \($0)%") } ?? T("busy", "ocupada") : T("free", "livre")
        } else { value = machine.isUp == true ? T("up", "no ar") : "" }
        let known = machine.isUp == true && !machine.isTesting
        var row = StatusCard.Row(machine.name, value: value, dot: known ? DesignTokens.Color.stateDone : DesignTokens.Color.textTertiary.withAlphaComponent(0.5), warn: warn)
        if let host = machine.ssh {
            row.action = { [weak self] in self?.connectSSH(host.alias) }
            row.buttons = [.init(.pencilSimple, tip: T("Edit \(host.alias)", "Editar \(host.alias)"), stays: false) { [weak self] in self?.editSSHHost(host.alias) }]
        } else if let other = machine.tailnet, other.online {
            row.action = { [weak self] in self?.connectMachine(other, askUser: false) }
        }
        return row
    }

    func machinesCard(close: @escaping () -> Void) -> NSView {
        let machines = cardMachines()
        var blocks: [StatusCard.Block] = [.header(T("Machines", "Máquinas")), .say(Self.machinesSentence(machines))]
        for (title, whose, list) in [("Tailscale", T("your devices", "seus aparelhos"), machines.filter { $0.ssh == nil }),
                                     ("SSH", T("your servers", "seus servidores"), machines.filter { $0.ssh != nil })] where !list.isEmpty {
            blocks += [.section(title, columns: [whose]), .rows(list.map(row))]
        }
        if let status = MachinesController.shared.status, !status.isRunning { blocks.append(.note(MachineWords.stateText(status.state))) }
        var actions: [StatusCard.Action] = []
        if let free = Self.free(machines) {
            actions.append(.init(T("New task on \(free.name)…", "Nova tarefa em \(free.name)…")) { [weak self] in
                self?.showNewTask(machine: RunTarget(label: free.name, destination: free.destination))
            })
        }
        if machines.isEmpty {
            actions.append(.init(T("New host…", "Novo host…"), primary: true, run: act("ssh.add-host")))
        } else {
            actions.append(machinesWorker.action(T("Test again", "Testar de novo"), key: "test", running: T("Testing…", "Testando…"), done: T("Tested", "Testado"),
                                                 again: T("Test again", "Testar de novo")) { [weak self] in await self?.testMachines(); return nil })
        }
        return StatusCard.build(blocks + [.actions(actions)], close: close)
    }

    /// Every machine again, until each answered (at most 15 s).
    private func testMachines() async {
        SSHController.shared.testNow()
        MachinesController.shared.refresh()
        readLoads(force: true)
        for _ in 0..<50 {
            try? await Task.sleep(for: .milliseconds(300))
            if !cardMachines().contains(where: { $0.isTesting || $0.isReading }) { return }
        }
    }
}
