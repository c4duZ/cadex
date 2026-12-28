import AppKit
import Carbon.HIToolbox

/// A key the agent presses in another app (docs/spec/computer-use.md), with
/// browser_press's names: "Enter", "ArrowDown", "Meta+s", "Shift+Tab".
struct ComputerUseKey: Equatable {
    enum Refusal: Error, Equatable {
        case unknown(String)
        /// Quits the app or belongs to the system, not to the app's window.
        case kept
    }

    /// A named key's code, or nil for a character, found in the keyboard's layout when sent.
    let code: CGKeyCode?
    let character: String
    let flags: CGEventFlags

    private static let named: [String: Int] = [
        "enter": kVK_Return, "return": kVK_Return, "tab": kVK_Tab, "escape": kVK_Escape, "esc": kVK_Escape, "space": kVK_Space,
        "backspace": kVK_Delete, "delete": kVK_ForwardDelete, "home": kVK_Home, "end": kVK_End, "pageup": kVK_PageUp, "pagedown": kVK_PageDown,
        "arrowup": kVK_UpArrow, "arrowdown": kVK_DownArrow, "arrowleft": kVK_LeftArrow, "arrowright": kVK_RightArrow,
    ]
    private static let modifiers: [String: CGEventFlags] = [
        "meta": .maskCommand, "cmd": .maskCommand, "command": .maskCommand, "control": .maskControl, "ctrl": .maskControl,
        "alt": .maskAlternate, "option": .maskAlternate, "shift": .maskShift,
    ]

    static func parse(_ text: String) -> Result<ComputerUseKey, Refusal> {
        // "Meta++" is Meta and the plus key.
        var parts = text.components(separatedBy: "+")
        if text.hasSuffix("+") { parts = parts.dropLast(2) + ["+"] }
        guard let last = parts.popLast(), !last.isEmpty else { return .failure(.unknown(text)) }
        var flags: CGEventFlags = []
        for part in parts {
            guard let flag = modifiers[part.lowercased()] else { return .failure(.unknown(part)) }
            flags.insert(flag)
        }
        let code = last == " " ? kVK_Space : named[last.lowercased()]
        guard code != nil || last.count == 1 else { return .failure(.unknown(last)) }
        if code == nil, last != last.lowercased() { flags.insert(.maskShift) }
        let key = ComputerUseKey(code: code.map { CGKeyCode($0) }, character: code == nil ? last.lowercased() : "", flags: flags)
        return key.isKept ? .failure(.kept) : .success(key)
    }

    /// Quit and log out (⌘Q with anything, ⌃⌘Q locks), the app switcher,
    /// Spotlight and input sources, Force Quit, screenshots, Mission Control.
    private var isKept: Bool {
        let command = flags.contains(.maskCommand), control = flags.contains(.maskControl)
        if command, character == "q" { return true }
        if command, flags.contains(.maskShift), ["3", "4", "5", "6", "#", "$", "%", "^"].contains(character) { return true }
        guard let code = code.map(Int.init) else { return false }
        if command, [kVK_Tab, kVK_Space, kVK_Escape].contains(code) { return true }
        return control && [kVK_Space, kVK_UpArrow, kVK_DownArrow, kVK_LeftArrow, kVK_RightArrow].contains(code)
    }

    /// The key that gives a character in the current layout, and whether with
    /// Shift: an app reads ⌘S by the key, and S is elsewhere on Dvorak or AZERTY.
    @MainActor
    static func find(_ character: String) -> (code: CGKeyCode, shift: Bool)? {
        guard let source = TISCopyCurrentASCIICapableKeyboardLayoutInputSource()?.takeRetainedValue(),
              let raw = TISGetInputSourceProperty(source, kTISPropertyUnicodeKeyLayoutData) else { return nil }
        let data = Unmanaged<CFData>.fromOpaque(raw).takeUnretainedValue() as Data
        return data.withUnsafeBytes { bytes in
            guard let layout = bytes.bindMemory(to: UCKeyboardLayout.self).baseAddress else { return nil }
            for shift in [false, true] {
                for code in 0..<UInt16(128) {
                    var dead: UInt32 = 0, length = 0
                    var units = [UniChar](repeating: 0, count: 4)
                    let status = UCKeyTranslate(layout, code, UInt16(kUCKeyActionDown), shift ? UInt32(shiftKey >> 8) : 0, UInt32(LMGetKbdType()),
                                                OptionBits(kUCKeyTranslateNoDeadKeysMask), &dead, units.count, &length, &units)
                    if status == noErr, length > 0, String(utf16CodeUnits: units, count: length) == character { return (code, shift) }
                }
            }
            return nil
        }
    }

    /// To that app's process only, as typing (ComputerUseInput.type). False: the layout has no such key.
    @MainActor
    func send(to pid: pid_t) -> Bool {
        var flags = flags
        var code = code
        if code == nil, let found = Self.find(character) {
            code = found.code
            if found.shift { flags.insert(.maskShift) }
        }
        guard let code else { return false }
        let source = CGEventSource(stateID: .hidSystemState)
        for down in [true, false] {
            guard let event = CGEvent(keyboardEventSource: source, virtualKey: code, keyDown: down) else { return false }
            // Set, not added: what the owner holds down is not part of the agent's key.
            event.flags = flags
            event.postToPid(pid)
        }
        return true
    }
}
