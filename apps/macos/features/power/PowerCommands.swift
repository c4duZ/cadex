import CommandPalette
import Strings

/// The power commands (ADR 0005); the title bar's menu runs the same ids.
/// Each shows only when it changes something (owner, 2026-10-20).
public enum PowerCommands {
    @MainActor
    public static func all(_ power: PowerController) -> [Command] {
        func unless(_ mode: PowerController.Mode, _ reason: String) -> @MainActor @Sendable () -> String? {
            { [weak power] in power?.mode == mode ? reason : nil }
        }
        return [
            Command(id: "power.toggle", title: T("Toggle Keep Awake", "Ligar ou desligar o manter acordado"),
                    keywords: ["caffeinate", "amphetamine", "acordado", "awake", "dormir", "sleep", "toggle"], category: .app,
                    // ⇧⌘A went to the Agent card of the home screen (plan 29; the Home mockup).
                    action: .run { [weak power] in power?.toggle() }),
            Command(id: "power.keep-awake", title: T("Keep the Computer Awake", "Manter o computador acordado"),
                    keywords: ["caffeinate", "amphetamine", "dormir", "sleep", "energia", "awake", "power"], category: .app,
                    action: .run { [weak power] in power?.set(.always) }, unavailableReason: { [weak power] in power?.mode == .always && power?.until == nil ? T("Already awake", "Já está acordado") : nil }),
            Command(id: "power.keep-awake-while-running", title: T("Keep Awake While a Program Runs", "Manter acordado com programa rodando"),
                    keywords: ["caffeinate", "amphetamine", "dormir", "sleep", "agente", "build", "awake", "agent", "running"], category: .app,
                    action: .run { [weak power] in power?.set(.running) }, unavailableReason: unless(.running, T("Already set", "Já está assim"))),
            Command(id: "power.keep-awake-hour", title: T("Keep the Computer Awake for 1 Hour", "Manter o computador acordado por 1 hora"),
                    keywords: ["caffeinate", "amphetamine", "dormir", "sleep", "awake", "hour", "hora", "timer"], category: .app,
                    action: .run { [weak power] in power?.keepAwake(for: 3600) }),
            Command(id: "power.allow-sleep", title: T("Let the Computer Sleep", "Deixar o computador dormir"),
                    keywords: ["caffeinate", "amphetamine", "dormir", "sleep", "desligar", "allow sleep"], category: .app,
                    action: .run { [weak power] in power?.set(.off) }, unavailableReason: unless(.off, T("Already allowed to sleep", "Já pode dormir"))),
            // The sudoers rule of the lid on battery, out (docs/adr/0048-lid-closed-on-battery.md).
            Command(id: "power.remove-lid-permission", title: T("Remove the Closed-Lid Permission", "Tirar a permissão da tampa fechada"),
                    keywords: ["lid", "tampa", "pmset", "disablesleep", "sudo", "battery", "bateria"], category: .app,
                    action: .run { [weak power] in power?.removeLidPermission() },
                    unavailableReason: { [weak power] in power?.lidAllowed == true ? nil : T("Not given", "Não foi dada") }),
        ]
    }
}
