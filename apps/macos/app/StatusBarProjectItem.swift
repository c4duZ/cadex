import AppKit
import Icons
import Menus
import SourceControl
import StatusBar
import Strings
import UILooks

/// What git says of the project beyond its status: the lines changed, and the commits only this Mac
/// has. Read off the main thread a moment after each status, only while the item or its card shows.
struct ProjectWork: Equatable {
    var root = ""
    var files = 0
    var added = 0
    var removed = 0
    /// The oldest commit not sent yet.
    var waitingSince: Date?
    var onGitHub = false

    /// " 5 files changed, 120 insertions(+), 34 deletions(-)".
    mutating func read(shortstat: String) {
        for part in shortstat.split(separator: ",") {
            guard let number = part.split(separator: " ").first.flatMap({ Int($0) }) else { continue }
            if part.contains("file") { files = number } else if part.contains("insertion") { added = number } else if part.contains("deletion") { removed = number }
        }
    }
}

/// The Project item, "portfolio · main ↑2 · +120 −34": what is left to deliver? Its card sends and
/// pulls in place, and opens the review.
extension WindowSession {
    func makeProjectItem() -> StatusItem {
        let label = StatusLabel(icon: .folder, tip: T("The project and what is left to send", "O projeto e o que falta enviar"))
        // Room for two tab titles: a long branch is cut, not pushing the bar (owner, 2026-10-22).
        label.maxTextWidth = UILooks.pt(DesignTokens.Tab.maxTitle) * 2
        let card = attachCard(to: label) { [weak self] close in self?.projectCard(close: close) ?? NSView() }
        projectCard = card
        projectWorker.onChange = { [weak card] in card?.refresh() }
        card.onOpenChange = { [weak self] open in if open { self?.readProjectWork() } else { self?.projectWorker.forgetProblem() } }
        projectLabel = label
        let item = StatusItem(id: "project", title: T("Project", "Projeto"),
                              subtitle: T("The project, its branch, the commits to send ↑ and to pull ↓ and the lines changed",
                                          "O projeto, o branch, os commits a enviar ↑ e a baixar ↓ e as linhas mudadas"),
                              icon: .folder, side: .left, view: label)
        item.onVisible = { [weak self] visible in if visible { self?.git?.refresh() } }
        projectItem = item
        return item
    }

    /// The project's line, as either changes: the branch from git, the name when the folder changes
    /// (showLocation), with the branch last read.
    func showProject(branch: SourceControlController.Branch?) {
        lastBranch = branch
        showProjectWords()
        if projectItem?.isVisible == true { readProjectWork() }
    }

    static func lines(_ work: ProjectWork) -> String {
        [work.added > 0 ? "+\(work.added)" : nil, work.removed > 0 ? "−\(work.removed)" : nil].compactMap { $0 }.joined(separator: " ")
    }

    /// A burst of statuses (an agent saving files) reads once, at its end.
    func readProjectWork() {
        projectWorkTimer?.invalidate()
        let timer = Timer(timeInterval: 0.6, repeats: false) { [weak self] _ in
            MainActor.assumeIsolated { self?.readProjectWorkNow() }
        }
        RunLoop.main.add(timer, forMode: .common)
        projectWorkTimer = timer
    }

    private func readProjectWorkNow() {
        let root = folder.root, ahead = lastBranch?.ahead ?? 0
        guard lastBranch != nil else { return }
        Task { [weak self] in
            var work = ProjectWork(root: root)
            let git = ["-C", root, "--no-optional-locks"]
            work.read(shortstat: await Self.output("/usr/bin/git", git + ["diff", "--shortstat", "HEAD"]) ?? "")
            // Files git does not follow yet have no lines to count, but are work all the same.
            let new = await Self.output("/usr/bin/git", git + ["ls-files", "--others", "--exclude-standard"]) ?? ""
            work.files += new.split(separator: "\n").count
            if ahead > 0, let times = await Self.output("/usr/bin/git", git + ["log", "@{upstream}..HEAD", "--format=%ct"]) {
                work.waitingSince = times.split(separator: "\n").last.flatMap { TimeInterval($0) }.map(Date.init(timeIntervalSince1970:))
            }
            work.onGitHub = await Self.output("/usr/bin/git", git + ["remote", "get-url", "origin"])?.contains("github.com") == true
            guard let self, self.folder.root == root, work != self.projectWork else { return }
            self.projectWork = work
            self.showProjectWords()
        }
    }

    /// The words alone, without asking git again.
    private func showProjectWords() {
        let root = folder.root
        var parts = [TitleBarView.location(of: root).project]
        if let branch = lastBranch {
            parts.append(Self.branchText(branch))
            if projectWork.root == root, projectWork.added + projectWork.removed > 0 { parts.append(Self.lines(projectWork)) }
        }
        projectLabel?.text = parts.joined(separator: " · ")
        projectCard?.refresh()
    }

    /// "main ↑2 ↓1".
    static func branchText(_ branch: SourceControlController.Branch) -> String {
        branch.name + (branch.ahead > 0 ? " ↑\(branch.ahead)" : "") + (branch.behind > 0 ? " ↓\(branch.behind)" : "")
    }

    static func commits(_ count: Int) -> String { count == 1 ? T("1 commit", "1 commit") : "\(count) commits" }

    /// The card's sentence; true: amber, because sending will be refused until you pull.
    static func projectSentence(_ branch: SourceControlController.Branch, _ work: ProjectWork) -> (String, Bool) {
        let server = work.onGitHub ? T("GitHub", "O GitHub") : T("The server", "O servidor")
        if branch.behind > 0 {
            let news = T("\(server) has \(commits(branch.behind)) you do not have.", "\(server) tem \(commits(branch.behind)) que você não tem.")
            guard branch.ahead > 0 else { return (news, false) }
            return (news + T(" Pull before sending your \(branch.ahead).", " Baixe antes de enviar \(branch.ahead == 1 ? "o seu" : "os seus \(branch.ahead)")."), true)
        }
        if branch.ahead > 0 {
            let ready = branch.ahead == 1 ? T("1 commit ready", "1 commit pronto") : T("\(branch.ahead) commits ready", "\(branch.ahead) commits prontos")
            return (ready + T(", only on this Mac", ", só neste Mac") + (work.waitingSince.map { T(" for ", " há ") + ago($0) } ?? "") + ".", false)
        }
        if !branch.tracked { return (T("This branch is only on this Mac.", "Este branch só existe neste Mac."), false) }
        return (work.files > 0 ? T("Every commit is sent. The changes below are not in one yet.", "Os commits foram todos enviados. As mudanças abaixo ainda não estão em nenhum.")
                               : T("Everything is sent.", "Tudo enviado."), false)
    }

    func projectCard(close: @escaping () -> Void) -> NSView {
        let root = folder.root
        let name = TitleBarView.location(of: root).project
        guard let branch = lastBranch else {
            return StatusCard.build([.header(name), .say(T("This folder has no git repository.", "Esta pasta não tem repositório git."))], close: close)
        }
        let work = projectWork.root == root ? projectWork : ProjectWork(root: root)
        let (words, warn) = Self.projectSentence(branch, work)
        var blocks: [StatusCard.Block] = [.header(name, detail: branch.name), .say(words, warn: warn)]
        if work.files > 0 {
            var row = StatusCard.Row(T("Review the changes", "Revisar as mudanças"), detail: work.files == 1 ? T("1 file", "1 arquivo") : T("\(work.files) files", "\(work.files) arquivos"),
                                     icon: .gitDiff, action: act("git.review-open"))
            if work.added > 0 { row.parts.append(("+\(work.added)", DesignTokens.Color.accentGreenText)) }
            if work.removed > 0 { row.parts.append(("−\(work.removed)", DesignTokens.Color.accentRedText)) }
            blocks.append(.rows([row]))
        }
        var actions: [StatusCard.Action] = []
        let again = T("Try again", "Tentar de novo")
        // One at work, or just done, keeps its button though the numbers already moved.
        let pulling = projectWorker.phases["pull"] != nil, pushing = projectWorker.phases["push"] != nil
        if pulling || (!pushing && branch.behind > 0) {
            actions.append(projectWorker.action(T("Pull \(Self.commits(branch.behind))", "Baixar \(Self.commits(branch.behind))"), key: "pull", primary: true,
                                                running: T("Pulling…", "Baixando…"), done: T("Pulled", "Baixado"), again: again) { [weak self] in await self?.git?.pullNow() })
        } else if pushing || (branch.ahead > 0 && branch.tracked) {
            actions.append(projectWorker.action(T("Send \(Self.commits(branch.ahead))", "Enviar \(Self.commits(branch.ahead))"), key: "push", primary: true,
                                                running: T("Sending…", "Enviando…"), done: T("Sent", "Enviado"), again: again) { [weak self] in await self?.git?.pushNow() })
        } else if !branch.tracked {
            actions.append(.init(T("Publish the branch…", "Publicar o branch…"), run: act("git.push")))
        }
        actions.append(.init(T("Switch branch…", "Trocar de branch…"), run: act("git.switch-branch")))
        return StatusCard.build(blocks + [.actions(actions)], close: close)
    }
}
