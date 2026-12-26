import AppKit
import Strings

/// One option of the settings, as words: its name, at most one short line, and how to make its
/// control. A page and the search are lists of these, and a control exists only once its row shows:
/// the search made every section's rows at each letter, 160 to 350 ms of the main thread (measured
/// 2026-12-26; the owner: "configurações têm o mesmo bug que o command K tinha").
@MainActor
struct SettingsItem {
    let title: String
    /// The short line under the name; read again whenever the settings change.
    var detail: @MainActor () -> String? = { nil }
    /// More words the search finds it by, in both languages (the old names too).
    var words = ""
    /// The whole explanation, where one line is not enough: the row's tip, also searched.
    var help: String?
    /// What the row shows: when it changes elsewhere (⌘K, the file), the control is made again.
    var value: @MainActor () -> AnyHashable = { 0 }
    /// Whether the owner changed it, and how it goes back (nil: nothing to go back to).
    var changed: (@MainActor () -> Bool)?
    var reset: (@MainActor () -> Void)?
    /// The whole row is a click (a link, a page inside this one).
    var press: (@MainActor () -> Void)?
    var opensOutside = false
    /// A picture before the name (an account's provider).
    var picture: NSImage?
    var control: @MainActor () -> NSView? = { nil }

    /// Every word typed is in the row's or in its section's name, ignoring case and accents.
    func matches(_ query: String, in section: String) -> Bool {
        let all = [title, detail() ?? "", words, help ?? "", section].joined(separator: " ")
        return query.split(separator: " ").allSatisfy { all.range(of: $0, options: [.caseInsensitive, .diacriticInsensitive]) != nil }
    }

    /// The settings as they come: what "changed" compares with and goes back to.
    static let defaults = Settings()
    /// While a row's own control saves: the row keeps its control (a slider remade under the pointer
    /// jumped back, the owner, 2026-11-27) and only its mark is looked at again.
    private(set) static var saving = false

    static func save(_ store: SettingsStore, _ change: (inout Settings) -> Void) {
        let before = saving
        saving = true
        store.update(change)
        saving = before
    }
}

/// The options under one label, in one box. `more`: folded under "More options".
@MainActor
struct SettingsGroup {
    var title: String?
    var items: [SettingsItem] = []
    /// Something that is no option, in the box's place (the themes' cards, the status bar's items).
    var view: (@MainActor () -> NSView)?
    var more = false

    init(_ title: String? = nil, _ items: [SettingsItem]) {
        self.title = title
        self.items = items
    }

    init(_ title: String? = nil, view: @escaping @MainActor () -> NSView) {
        self.title = title
        self.view = view
    }

    static func more(_ items: [SettingsItem]) -> SettingsGroup {
        var group = SettingsGroup(nil, items)
        group.more = true
        return group
    }
}

typealias SettingPath<Value> = WritableKeyPath<Settings, Value> & Sendable

/// The options that are one key of the file: the control, the mark of what the owner changed and the
/// way back come from the key.
extension SettingsItem {
    static func toggle(_ store: SettingsStore, _ title: String, _ detail: String? = nil, _ path: SettingPath<Bool>,
                       words: String = "", help: String? = nil) -> SettingsItem {
        keyed(store, title, detail, path, words, help) { SettingsPage.toggle(store.settings[keyPath: path]) { on in save(store) { $0[keyPath: path] = on } } }
    }

    /// One of a few values. `after`: what else a choice does (the language asks to reopen).
    static func choice<Value: Hashable & Sendable>(_ store: SettingsStore, _ title: String, _ detail: String? = nil, _ path: SettingPath<Value>,
                                                   _ options: @escaping @MainActor () -> [(title: String, value: Value)], words: String = "", help: String? = nil,
                                                   after: (@MainActor (Value) -> Void)? = nil) -> SettingsItem {
        keyed(store, title, detail, path, words, help, after: after) {
            SettingsPage.popup(options(), selected: store.settings[keyPath: path]) { value in
                guard value != store.settings[keyPath: path] else { return }
                save(store) { $0[keyPath: path] = value }
                after?(value)
            }
        }
    }

    /// A number among the usual ones; one typed in the file joins the list.
    static func number(_ store: SettingsStore, _ title: String, _ detail: String? = nil, _ path: SettingPath<Double>, _ values: [Double],
                       words: String = "", help: String? = nil, after: (@MainActor (Double) -> Void)? = nil,
                       shown: @escaping @MainActor (Double) -> String) -> SettingsItem {
        choice(store, title, detail, path, {
            let now = store.settings[keyPath: path]
            // 0.9 set in steps of 0.05 is 0.9000000000000001 in the file.
            let all = values.contains { abs($0 - now) < 0.0001 } ? values.map { abs($0 - now) < 0.0001 ? now : $0 } : (values + [now]).sorted()
            return all.map { (shown($0), $0) }
        }, words: words, help: help, after: after)
    }

    static func count(_ store: SettingsStore, _ title: String, _ detail: String? = nil, _ path: SettingPath<Int>, _ values: [Int],
                      words: String = "", help: String? = nil, shown: @escaping @MainActor (Int) -> String) -> SettingsItem {
        choice(store, title, detail, path, {
            let now = store.settings[keyPath: path]
            return (values.contains(now) ? values : (values + [now]).sorted()).map { (shown($0), $0) }
        }, words: words, help: help)
    }

    static func slider(_ store: SettingsStore, _ title: String, _ detail: String? = nil, _ path: SettingPath<Double>, _ range: ClosedRange<Double>,
                       format: String, times: Double = 1, step: Double, words: String = "") -> SettingsItem {
        keyed(store, title, detail, path, words, nil) {
            SettingsPage.slider(store.settings[keyPath: path], range: range, format: format, shown: { $0 * times }) { value in
                // Divided, not multiplied: 3 × 0.05 is 0.15000000000000002.
                let parts = (1 / step).rounded()
                save(store) { $0[keyPath: path] = (value * parts).rounded() / parts }
            }
        }
    }

    static func text(_ store: SettingsStore, _ title: String, _ detail: String? = nil, _ path: SettingPath<String>, placeholder: String,
                     words: String = "") -> SettingsItem {
        keyed(store, title, detail, path, words, nil) {
            SettingsPage.text(store.settings[keyPath: path], placeholder: placeholder) { value in
                save(store) { $0[keyPath: path] = value.trimmingCharacters(in: .whitespaces) }
            }
        }
    }

    /// A row with one button.
    static func button(_ title: String, _ detail: String? = nil, _ name: String, words: String = "", help: String? = nil,
                       _ pressed: @escaping @MainActor () -> Void) -> SettingsItem {
        SettingsItem(title: title, detail: { detail }, words: words, help: help, control: { SettingsPage.button(name, pressed) })
    }

    /// A row that opens something: a page inside this one, or a link in the browser.
    static func link(_ title: String, _ detail: String? = nil, words: String = "", outside: Bool = false, _ pressed: @escaping @MainActor () -> Void) -> SettingsItem {
        SettingsItem(title: title, detail: { detail }, words: words, press: pressed, opensOutside: outside)
    }

    private static func keyed<Value: Hashable & Sendable>(_ store: SettingsStore, _ title: String, _ detail: String?, _ path: SettingPath<Value>, _ words: String,
                                                          _ help: String?, after: (@MainActor (Value) -> Void)? = nil,
                                                          control: @escaping @MainActor () -> NSView) -> SettingsItem {
        let normal = defaults[keyPath: path]
        return SettingsItem(title: title, detail: { detail }, words: words, help: help, value: { AnyHashable(store.settings[keyPath: path]) },
                            changed: { store.settings[keyPath: path] != normal },
                            reset: {
                                store.update { $0[keyPath: path] = normal }
                                after?(normal)
                            }, control: control)
    }
}
