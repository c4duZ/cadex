import ApplicationServices
import CoreGraphics
import Darwin
import Foundation

/// One of an app's windows, for the agent to choose (docs/spec/computer-use.md).
@MainActor
struct ComputerUseWindow {
    /// The system's window number: the same for the accessibility API and the picture.
    let id: CGWindowID
    let title: String
    let frame: CGRect
    var isFront = false
    var isMinimized = false
    /// Nil: the accessibility API does not give it (it lists only the windows
    /// of the Space the owner sees), so it cannot be read nor acted in.
    let node: (any ComputerUseNode)?

    var line: String {
        var line = "- " + ComputerUseTree.quoted(ComputerUseTree.clip(title)) + " [w\(id)]"
        line += " \(Int(frame.width))x\(Int(frame.height)) at \(Int(frame.minX)),\(Int(frame.minY))"
        if isFront { line += " [front]" }
        if isMinimized { line += " [minimized]" }
        if node == nil { line += " [another Space: cannot be read]" }
        return line
    }

    /// "w123", "123" or "[w123]", as the agent copies it from the list.
    static func number(_ text: String) -> CGWindowID? {
        CGWindowID(text.trimmingCharacters(in: CharacterSet(charactersIn: "[]w# ")))
    }

    /// The app's windows: the accessibility API's, the front one first, then
    /// those only the window server knows. Without a title those are left
    /// out: Chrome keeps many invisible ones (21 windows, 2026-12-14).
    static func all(pid: pid_t) -> [ComputerUseWindow] {
        let front = AXNode.frontWindow(pid: pid)
        var nodes = AXNode.windows(pid: pid)
        if let front, !nodes.contains(where: { $0.isSame(front) }) { nodes.append(front) }
        var found: [ComputerUseWindow] = nodes.compactMap { node in
            guard let id = node.windowID else { return nil }
            return ComputerUseWindow(id: id, title: node.title, frame: node.frame ?? .zero, isFront: front.map(node.isSame) ?? false,
                                     isMinimized: node.isMinimized, node: node)
        }
        found = found.filter(\.isFront) + found.filter { !$0.isFront }
        let known = Set(found.map(\.id))
        let listed = CGWindowListCopyWindowInfo([.optionAll, .excludeDesktopElements], kCGNullWindowID) as? [[String: Any]] ?? []
        for info in listed where info[kCGWindowOwnerPID as String] as? pid_t == pid && info[kCGWindowLayer as String] as? Int == 0 {
            guard let id = info[kCGWindowNumber as String] as? CGWindowID, !known.contains(id),
                  let title = info[kCGWindowName as String] as? String, !title.isEmpty,
                  let bounds = info[kCGWindowBounds as String] as? NSDictionary, let frame = CGRect(dictionaryRepresentation: bounds),
                  frame.width > 40, frame.height > 40 else { continue }
            found.append(ComputerUseWindow(id: id, title: title, frame: frame, node: nil))
        }
        return found
    }
}

extension AXNode {
    /// The windows the accessibility API gives: this Space's, and the minimized.
    static func windows(pid: pid_t) -> [AXNode] {
        AXNode(AXUIElementCreateApplication(pid)).elements(kAXWindowsAttribute)
    }

    /// The window's number. The accessibility API has no public way to it, and
    /// frame and title do not tell two full-screen windows apart; looked up by
    /// name, so a macOS without the function gives nil instead of not opening.
    var windowID: CGWindowID? {
        typealias Get = @convention(c) (AXUIElement, UnsafeMutablePointer<CGWindowID>) -> AXError
        guard let symbol = dlsym(UnsafeMutableRawPointer(bitPattern: -2), "_AXUIElementGetWindow") else { return nil }
        var id: CGWindowID = 0
        return unsafeBitCast(symbol, to: Get.self)(element, &id) == .success && id != 0 ? id : nil
    }
}
