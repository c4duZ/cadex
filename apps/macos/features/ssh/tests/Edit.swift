import Checks
import Foundation
@testable import SSH

// Editing ~/.ssh/config from the form (docs/spec/ssh.md, Editar os hosts): only the Host line and
// the form's keys change; comments, other keys and the indent stay.

let editSample = """
# VPS one.
Host vps-one
    HostName 10.0.0.1
    User root
    IdentityFile ~/.ssh/one
    ForwardAgent yes

# Production.
# Two comment lines.
Host bkdg-vps
    HostName 31.97.0.1
    User root

Host pc
  HostName desk.local
  Port 2222
"""

@MainActor
let editChecks: [(name: String, body: Checks.Body)] = [
    ("the form reads a block: its names and keys", {
        let fields = SSHConfigEdit.fields(of: "vps-one", in: editSample)
        expect(fields?.names == ["vps-one"] && fields?.hostName == "10.0.0.1" && fields?.user == "root")
        expect(fields?.identityFile == "~/.ssh/one" && fields?.port == "")
        expect(SSHConfigEdit.fields(of: "nope", in: editSample) == nil)
    }),
    ("renaming keeps the old name as an alias: only the Host line changes", {
        var fields = SSHConfigEdit.fields(of: "bkdg-vps", in: editSample)!
        fields.names = ["vps-fba", "bkdg-vps"]
        let out = SSHConfigEdit.replacing("bkdg-vps", with: fields, in: editSample)!
        expect(out == editSample.replacingOccurrences(of: "Host bkdg-vps", with: "Host vps-fba bkdg-vps"), out)
        let hosts = SSHConfigEdit.fields(of: "vps-fba", in: out)
        expect(hosts?.names == ["vps-fba", "bkdg-vps"])
    }),
    ("a key changed in place, one emptied goes, a new one after the last key, with the block's indent", {
        var fields = SSHConfigEdit.fields(of: "pc", in: editSample)!
        fields.port = ""
        fields.user = "cadu"
        fields.hostName = "desk.tail.ts.net"
        let out = SSHConfigEdit.replacing("pc", with: fields, in: editSample)!
        expect(out.hasSuffix("Host pc\n  HostName desk.tail.ts.net\n  User cadu"), out)
        var one = SSHConfigEdit.fields(of: "vps-one", in: editSample)!
        one.identityFile = "~/My Keys/one"
        let quoted = SSHConfigEdit.replacing("vps-one", with: one, in: editSample)!
        expect(quoted.contains("    IdentityFile \"~/My Keys/one\"\n    ForwardAgent yes"), "a path with a space quoted, the other key kept")
        expect(quoted.contains("# Production.\n# Two comment lines.\nHost bkdg-vps"), "the next block's comments stay its own")
    }),
    ("a new host goes at the end after a blank line; to an empty file, alone", {
        var fields = SSHHostFields()
        fields.names = ["new"]
        fields.hostName = "1.2.3.4"
        fields.user = "me"
        expect(SSHConfigEdit.adding(fields, to: editSample).hasSuffix("  Port 2222\n\nHost new\n    HostName 1.2.3.4\n    User me\n"))
        expect(SSHConfigEdit.adding(fields, to: "") == "Host new\n    HostName 1.2.3.4\n    User me\n")
    }),
    ("removing takes the block and the comments right above it, and no double blank line stays", {
        let out = SSHConfigEdit.removing("bkdg-vps", from: editSample)!
        expect(!out.contains("bkdg") && !out.contains("Production"), out)
        expect(out.contains("    ForwardAgent yes\n\nHost pc"), out)
        let last = SSHConfigEdit.removing("pc", from: editSample + "\n")!
        expect(last.hasSuffix("    User root\n"), "\(last.debugDescription)")
    }),
    ("writing: the old file in config.cadex-backup, its permissions kept, a link followed and kept", {
        let home = NSTemporaryDirectory() + "cadex-ssh-write-\(UUID().uuidString)"
        defer { try? fm.removeItem(atPath: home) }
        let dotfiles = home + "/dotfiles/ssh_config"
        write(dotfiles, "Host old\n")
        try? fm.setAttributes([.posixPermissions: 0o600], ofItemAtPath: dotfiles)
        try? fm.createDirectory(atPath: home + "/.ssh", withIntermediateDirectories: true)
        try? fm.createSymbolicLink(atPath: home + "/.ssh/config", withDestinationPath: dotfiles)
        try SSHConfigFile.write("Host new\n", to: home + "/.ssh/config")
        expect(SSHConfigFile.text(at: dotfiles) == "Host new\n", "the file the link points to changed")
        expect((try? fm.destinationOfSymbolicLink(atPath: home + "/.ssh/config")) == dotfiles, "the link is still a link")
        expect(SSHConfigFile.text(at: home + "/.ssh/config.cadex-backup") == "Host old\n")
        expect((try? fm.attributesOfItem(atPath: dotfiles))?[.posixPermissions] as? Int == 0o600)
        let fresh = home + "/none/.ssh/config"
        try SSHConfigFile.write("Host a\n", to: fresh)
        expect((try? fm.attributesOfItem(atPath: fresh))?[.posixPermissions] as? Int == 0o600, "a new file is 0600")
        expect((try? fm.attributesOfItem(atPath: home + "/none/.ssh"))?[.posixPermissions] as? Int == 0o700, "a new ~/.ssh is 0700")
    }),
    ("the form's problems: a name, not another host's, no patterns, a real port", {
        var fields = SSHHostFields()
        expect(SSHConfigEdit.problem(fields, taken: []) != nil, "no name")
        fields.names = ["a"]
        expect(SSHConfigEdit.problem(fields, taken: []) == nil)
        expect(SSHConfigEdit.problem(fields, taken: ["a"]) != nil, "another host's")
        fields.names = ["a*"]
        expect(SSHConfigEdit.problem(fields, taken: []) != nil, "a pattern")
        fields.names = ["a"]
        fields.port = "70000"
        expect(SSHConfigEdit.problem(fields, taken: []) != nil, "the port")
    }),
]
