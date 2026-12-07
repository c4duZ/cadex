import Foundation

/// Reads and writes ~/.ssh/config for the host form (docs/spec/ssh.md, Editar os hosts): the file as
/// it was goes to `config.cadex-backup` first (the last one only), the permissions stay (ssh refuses
/// a config others can write), and a link (dotfiles) is followed, so the file it points to changes
/// and the link stays: an atomic write would put a file in the link's place.
public enum SSHConfigFile {
    /// The main config, the only file the form writes.
    @MainActor public static var path: String { SSHController.shared.config }

    public static func text(at path: String) -> String {
        (try? String(contentsOfFile: path, encoding: .utf8)) ?? ""
    }

    /// `text` into `path`, after the backup. Makes ~/.ssh (0700) and the file (0600) when missing.
    public static func write(_ text: String, to path: String) throws {
        let manager = FileManager.default
        let real = (path as NSString).resolvingSymlinksInPath
        let folder = (real as NSString).deletingLastPathComponent
        if !manager.fileExists(atPath: folder) {
            try manager.createDirectory(atPath: folder, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
        }
        var permissions = 0o600
        if manager.fileExists(atPath: real) {
            permissions = (try? manager.attributesOfItem(atPath: real))?[.posixPermissions] as? Int ?? permissions
            let backup = path + ".cadex-backup"
            try? manager.removeItem(atPath: backup)
            try manager.copyItem(atPath: real, toPath: backup)
        }
        try text.write(toFile: real, atomically: true, encoding: .utf8)
        try manager.setAttributes([.posixPermissions: permissions], ofItemAtPath: real)
    }
}
