import AppKit
import Strings
import UniformTypeIdentifiers

/// A kind of notice and its sound in one popup (docs/spec/agents.md, Notificações): "Don't notify",
/// no sound, the system's alert, macOS's sounds, or a file of yours (.aiff, .wav, .caf: what macOS
/// plays in a notification). Picking a sound plays it, so you hear what you chose.
@MainActor
enum NoticeSound {
    static let chooseFile = "choose-file"
    static let off = "off"

    static func item(_ store: SettingsStore, _ title: String, _ notify: SettingPath<Bool>, _ sound: SettingPath<String>) -> SettingsItem {
        let normal = SettingsItem.defaults
        let now: @MainActor () -> String = { store.settings[keyPath: notify] ? store.settings[keyPath: sound] : off }
        return SettingsItem(title: title, words: "notify avisar notification notificação sound som",
                            value: { now() }, changed: { now() != (normal[keyPath: notify] ? normal[keyPath: sound] : off) },
                            reset: {
                                store.update {
                                    $0[keyPath: notify] = normal[keyPath: notify]
                                    $0[keyPath: sound] = normal[keyPath: sound]
                                }
                            }, control: {
                                popup(now()) { value in
                                    SettingsItem.save(store) {
                                        $0[keyPath: notify] = value != off
                                        if value != off { $0[keyPath: sound] = value }
                                    }
                                }
                            })
    }

    static func options(selected: String) -> [(title: String, value: String)] {
        var options: [(title: String, value: String)] = [(T("Don't Notify", "Não avisar"), off), (T("No Sound", "Sem som"), "none"), (T("Default", "Padrão"), "default")]
        options += systemSounds().map { ($0, $0) }
        if selected.hasPrefix("/") { options.append(((selected as NSString).lastPathComponent, selected)) }
        options.append((T("Choose File…", "Escolher arquivo…"), chooseFile))
        return options
    }

    /// The sounds macOS ships, by name ("Basso" … "Tink").
    static func systemSounds(folder: String = "/System/Library/Sounds") -> [String] {
        ((try? FileManager.default.contentsOfDirectory(atPath: folder)) ?? [])
            .filter { $0.hasSuffix(".aiff") }.map { String($0.dropLast(5)) }.sorted()
    }

    private static func popup(_ selected: String, picked: @escaping (String) -> Void) -> NSPopUpButton {
        var shown: NSPopUpButton?
        let control = SettingsPage.popup(options(selected: selected), selected: selected) { value in
            guard value == chooseFile else {
                play(value)
                return picked(value)
            }
            let panel = NSOpenPanel()
            panel.allowedContentTypes = [.aiff, .wav, .init(filenameExtension: "caf")].compactMap { $0 }
            panel.message = T("A short sound: macOS plays up to 30 seconds of it.", "Um som curto: o macOS toca até 30 segundos dele.")
            guard panel.runModal() == .OK, let url = panel.url else {
                // Cancelled: back to what was chosen.
                shown?.selectItem(at: options(selected: selected).firstIndex { $0.value == selected } ?? 0)
                return
            }
            play(url.path)
            picked(url.path)
        }
        shown = control
        return control
    }

    /// The sound now, as it will play.
    static func play(_ value: String) {
        switch value {
        case "none", off: return
        case "default": NSSound.beep()
        default:
            let path = value.hasPrefix("/") ? value : "/System/Library/Sounds/\(value).aiff"
            NSSound(contentsOfFile: path, byReference: true)?.play()
        }
    }
}
