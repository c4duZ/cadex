import AppKit
import CCadex
import MetalKit
import TempImages

/// The terminal on screen: draws the session with Metal, sends keys and
/// pasted text to it, and resizes it with the view. It draws into a
/// TerminalCanvas that exists only while it is in a window.
@MainActor
public final class TerminalView: NSView {
    /// Space between the window edge and the text, in points.
    private static let paddingPoints: CGFloat = 8
    /// The room the terminal keeps around its text itself: the pane's box takes it off its own
    /// padding so the text sits where the mockup has it (plan 28 phase B).
    public static var innerPadding: CGFloat { paddingPoints }
    /// The scrollbar of the Pane mockup, with the marks (TerminalScrollbar.swift); the pane places it.
    public let scrollbar = TerminalScrollbar()
    /// Its agent left a conversation for another by /resume (TerminalConversation.swift).
    var switchedConversation = false
    /// The cursor's row on the screen at the last frame: where a mark goes.
    var lastCursorRow = 0
    /// A card at the pane's foot (the agent's permission, plan 28 phase D), from the app; the pane
    /// layout places it. Setting it asks the layout again.
    /// A bar across the pane's foot, the terminal above it (a race's lane: Review, Pick winner).
    public var footBar: NSView? {
        didSet {
            guard footBar !== oldValue else { return }
            oldValue?.removeFromSuperview()
            superview?.needsLayout = true
        }
    }

    public var footCard: NSView? {
        didSet {
            guard footCard !== oldValue else { return }
            oldValue?.removeFromSuperview()
            superview?.needsLayout = true
        }
    }

    public private(set) var session: TerminalSession?
    var renderer: TerminalRenderer?
    /// Over Claude's foot pinned while the history scrolls (TerminalFootDivider).
    public internal(set) var footDivider: NSView?
    /// The owner's message held at the top while the history scrolls (TerminalMessageStrip).
    public internal(set) var messageStrip: NSView?
    var heldMessage: (top: Int, message: OwnerMessage)?
    /// Runs a registered command by id (ADR 0005): the divider's "Back to bottom". Set by the tabs.
    public var runCommand: ((String) -> Bool)?
    let device = MTLCreateSystemDefaultDevice()
    /// The Metal surface, only while in a window (TerminalCanvas.swift).
    var canvas: TerminalCanvas?
    /// Opaque unless a background image shows through (applyAppearance).
    private var canvasOpaque = true
    private var lastSize: (cols: UInt16, rows: UInt16) = (0, 0)
    /// The size a phone asked for while it looks at this terminal (TerminalPhone.swift).
    var phoneSize: (cols: UInt16, rows: UInt16)?
    /// The pending size of an agent's terminal while the window is resized (resizeSession).
    private var resizeSettle: Timer?
    var markedText = NSAttributedString()
    /// Left Option as Meta (Option+B goes to the shell as Meta+B) instead of
    /// typing ∫. Off by default (docs/spec/terminal.md, Teclado).
    var optionAsMeta: Bool { TerminalPreferences.current.optionAsMeta }
    /// Copy on select (docs/spec/terminal.md): off by default, so hovering,
    /// clicking or selecting never replaces what is on the clipboard.
    var copyOnSelect: Bool { TerminalPreferences.current.copyOnSelect }
    /// Scroll and drag state (TerminalMouse.swift).
    var mouse = MouseState()
    /// Created on the first ⌘F (TerminalFind.swift).
    var findBar: TerminalFindBar?
    /// Bell flash and cursor blink (TerminalSignals.swift).
    var signals = SignalState()

    /// The shell exited. Whoever holds the view (a tab, a pane) closes it;
    /// without a handler the window closes.
    public var onShellExit: (() -> Void)?
    /// New output arrived; tabs refresh the folder in their title.
    public var onActivity: (() -> Void)?
    /// The program set the title (OSC 0/2); without a handler it goes to
    /// the window.
    public var onProgramTitle: ((String) -> Void)?
    /// The view took the keyboard focus (a click on a pane, for example).
    public var onFocus: (() -> Void)?
    /// "Abrir no preview" was clicked for a local server's address (the
    /// offer shows only when this is set).
    public var onOpenPreview: ((String) -> Void)?
    /// The command the shell runs and the last one (TerminalCommand.swift).
    public internal(set) var command = TerminalCommand()
    var commandSeq: UInt32 = 0
    var previewOffer: TerminalOffer?
    /// "Restart" on an agent that quit runs this (the app's agents.restart).
    public var onRestartAgent: (() -> Void)?
    /// Opens a file in the app (a pasted image's tag was clicked): the
    /// path, and beside (true), in a new tab (false) or as the setting says
    /// (nil). Without it the tags stay text.
    public var onOpenFile: ((String, Bool?) -> Void)?
    /// Which pasted file each "[Image #N]" tag stands for (TerminalPastedImages.swift).
    var pastedImages = PastedImageLinks()
    var pastedImageMatchScheduled = false
    var imageHover: PastedImageHover?

    /// The terminal daemon's name for this shell (TerminalKeep.swift); nil
    /// on a pty of its own. Saved with the spaces to take it back.
    public private(set) var keptID: String?
    /// What waits to be typed until the shell is ready (TerminalTypeAhead.swift).
    var pendingTyping: [String] = []
    var lastOutputAt: Date?
    var typingCheck: Timer?
    let openedAt = Date()

    /// `keep`: the daemon may keep it (the main window's terminals);
    /// `keptID`: the name to take back.
    public init(frame: CGRect, cwd: String? = nil, keep: Bool = false, keptID: String? = nil) {
        super.init(frame: frame)
        scrollbar.terminal = self
        let scale = window?.backingScaleFactor ?? NSScreen.main?.backingScaleFactor ?? 2
        if let device {
            if let atlas = Self.preferredAtlas(device: device, scale: scale) {
                renderer = TerminalRenderer(device: device, atlas: atlas, pixelFormat: .bgra8Unorm)
                renderer?.takesFirstRow = { [weak self] top in self?.holdMessage(over: top) ?? false }
            }
        }
        let size = gridSize()
        let opened = Self.openSession(cols: size.cols, rows: size.rows, cwd: cwd, keep: keep, keptID: keptID)
        session = opened.session
        self.keptID = opened.keptID
        session?.onOutput = { [weak self] in
            self?.noteOutputForTyping()
            self?.needsDisplay = true
            self?.refreshFindCounts()
            self?.matchPastedImagesSoon()
            self?.onActivity?()
        }
        session?.onExit = { [weak self] _ in
            guard let self else { return }
            if let handler = self.onShellExit { handler() } else { self.window?.close() }
        }
        session?.onLocalURL = { [weak self] url in
            self?.offerPreview(url)
            self?.noteServed(url)
        }
        session?.onNotification = { [weak self] title, body in self?.programNotified(title: title, body: body) }
        connectSignals()
        followAppearance()
        followPreferences()
        registerForDraggedTypes([.fileURL])
        Self.cleanPastedImagesOnce()
    }

    /// The atlas of the preferred font at `scale`, shared by the terminals
    /// that use the same (TerminalGPU.swift).
    static func preferredAtlas(device: MTLDevice, scale: CGFloat) -> GlyphAtlas? {
        let key = (TerminalPreferences.current.fontKey + ["\(scale)"]).joined(separator: "\u{1}")
        return TerminalGPU.atlas(device, key: key) { preferredFont(scale: scale) }
    }

    static func preferredFont(scale: CGFloat) -> TerminalFont {
        let preferences = TerminalPreferences.current
        return TerminalFont(family: preferences.fontFamily, pointSize: preferences.fontSize, scale: scale,
                            typesetting: Typesetting(lineHeight: preferences.lineHeight, letterSpacing: preferences.letterSpacing,
                                                     features: preferences.fontFeatures))
    }

    /// Font and cursor follow the preferences live; the rest is read when
    /// needed (TerminalPreferences.swift).
    private func followPreferences() {
        applyCursorPreference()
        var fontKey = TerminalPreferences.current.fontKey
        NotificationCenter.default.addObserver(forName: TerminalPreferences.didChange, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated {
                guard let self else { return }
                self.applyCursorPreference()
                // Only a font change redraws the glyphs (the atlas is made
                // again); the minimum contrast is a uniform of the shader.
                if TerminalPreferences.current.fontKey != fontKey {
                    fontKey = TerminalPreferences.current.fontKey
                    if let device = self.device, let atlas = Self.preferredAtlas(device: device, scale: self.scale) { self.renderer?.setAtlas(atlas) }
                    self.lastSize = (0, 0)
                    self.resizeSession()
                }
                self.needsDisplay = true
            }
        }
    }

    private func applyCursorPreference() {
        let preferences = TerminalPreferences.current
        session?.setCursor(shape: preferences.cursorShape.rawValue, blink: preferences.cursorBlink)
        renderer?.minimumContrast = Float(preferences.minimumContrast)
    }

    /// Takes the current theme colors now and whenever they change.
    private func followAppearance() {
        applyAppearance()
        NotificationCenter.default.addObserver(forName: TerminalAppearance.didChange, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.applyAppearance() }
        }
    }

    private func applyAppearance() {
        guard let appearance = TerminalAppearance.current else { return }
        session?.setColors(appearance)
        renderer?.selectionColor = appearance.selection
        renderer?.claudePalette = ClaudeDress.Palette(appearance)
        renderer?.backgroundAlpha = appearance.backgroundAlpha
        renderer?.glass = appearance.glass
        // Opaque unless a background image shows through: an opaque layer
        // costs less to composite.
        canvasOpaque = appearance.backgroundAlpha >= 1
        canvas?.layer?.isOpaque = canvasOpaque
        needsDisplay = true
    }

    /// Pasted images older than a week go away once per app launch.
    private static var cleanedPastedImages = false
    private static func cleanPastedImagesOnce() {
        guard !cleanedPastedImages else { return }
        cleanedPastedImages = true
        DispatchQueue.global(qos: .utility).async { TempImageStore.pastes.removeOld() }
    }

    @available(*, unavailable)
    required init(coder: NSCoder) { fatalError("TerminalView is created in code") }

    public override var acceptsFirstResponder: Bool { true }

    // MARK: Drawing

    /// Asks the canvas for a frame; nothing to do while there is none (the
    /// tab is hidden), as showing again draws the current screen.
    public override var needsDisplay: Bool {
        get { canvas?.needsDisplay ?? false }
        set { if newValue { canvas?.needsDisplay = true } }
    }

    func drawFrame(in canvas: TerminalCanvas, synchronously: Bool) {
        guard let renderer, let session, let drawable = canvas.currentDrawable else { return }
        // A Claude pane: the screen's bottom too while scrolled, its foot pinned (ClaudeFootPin).
        session.setWantBottom(runsClaude)
        guard let frame = session.currentFrame() else { return }
        let padding = Float(Self.paddingPoints * scale)
        dropMovedLink()
        updateBlink(programWantsBlink: frame.pointee.cursor_blinking)
        let overlay = DrawOverlay(linkCells: hoveredLinkCells, hideCursor: !signals.cursorShown, flash: isFlashing,
                                  dressClaude: agentStatus != nil)
        renderer.draw(frame.pointee, bottom: session.bottomFrame()?.pointee, padding: SIMD2(padding, padding), in: drawable, size: canvas.drawableSize,
                      overlay: overlay, synchronously: synchronously,
                      history: { [weak session] top in session?.historyFrame(top: top) })
        let shown = frame.pointee
        lastCursorRow = Int(shown.cursor_y)
        placeFootDivider()
        placeMessageStrip()
        scrollbar.update(total: Int(shown.scroll_total), offset: Int(shown.scroll_offset), rows: Int(shown.rows))
        // A synchronized update (DEC 2026) held the last frame: look again
        // when the hold runs out, in case the program never ends it.
        let held = session.holdRemainingMs
        if held > 0 {
            DispatchQueue.main.asyncAfter(deadline: .now() + .milliseconds(Int(held) + 1)) { [weak self] in self?.needsDisplay = true }
        }
    }

    /// In a window: a new canvas, under the find bar and the hovers, with
    /// its first frame drawn before it shows. Out of one: the canvas goes.
    func placeCanvas() {
        guard window != nil else {
            canvas?.removeFromSuperview()
            canvas = nil
            renderer?.releaseFrames()
            session?.releaseFrames()
            return
        }
        guard canvas == nil, let device else { return }
        let canvas = TerminalCanvas(terminal: self, device: device)
        canvas.frame = bounds
        canvas.layer?.isOpaque = canvasOpaque
        addSubview(canvas, positioned: .below, relativeTo: nil)
        self.canvas = canvas
        canvas.drawFirstFrame()
    }

    public override func setFrameSize(_ newSize: NSSize) {
        super.setFrameSize(newSize)
        resizeSession()
    }

    public override func viewDidChangeBackingProperties() {
        super.viewDidChangeBackingProperties()
        // Moved to a screen with another scale: rasterize glyphs for it, or
        // they are scaled and blurry. Only then: this also runs when the
        // view comes back to a window (its tab shown again), where a new
        // 16 MB atlas and every glyph drawn again bought nothing (2026-10-21).
        if renderer?.metrics.scale != scale, let device, let atlas = Self.preferredAtlas(device: device, scale: scale) { renderer?.setAtlas(atlas) }
        resizeSession()
    }

    private var scale: CGFloat { window?.backingScaleFactor ?? 2 }

    /// The top of a screen row in points from the view's top, and the cursor's row: a card at the
    /// pane's foot stays over the agent's input box, which sits on the cursor's row (plan 33 E).
    public func rowTop(_ row: Int) -> CGFloat {
        // Where the dressing drew the row (ClaudeDress.toFoot moves Claude's screen down to the foot).
        let moved = renderer?.lastShift.flatMap { $0.indices.contains(row) ? $0[row].dy : nil } ?? 0
        return Self.paddingPoints + CGFloat(max(row + moved, 0)) * CGFloat(renderer?.metrics.height ?? 1) / scale
    }

    public var cursorRow: Int { lastCursorRow }

    /// Points to cells for the current size, font and screen.
    var geometry: TerminalGeometry {
        let m = renderer?.metrics
        return TerminalGeometry(
            viewSize: bounds.size, scale: scale, padding: Self.paddingPoints,
            cellWidth: m.map { Int($0.width) } ?? 1, cellHeight: m.map { Int($0.height) } ?? 1,
            cols: Int(lastSize.cols), rows: Int(lastSize.rows))
    }

    private func gridSize() -> (cols: UInt16, rows: UInt16) {
        if let phoneSize { return phoneSize }
        guard let m = renderer?.metrics else { return (80, 24) }
        let pad = Self.paddingPoints * 2 * scale
        let cols = Int((bounds.width * scale - pad) / CGFloat(m.width))
        let rows = Int((bounds.height * scale - pad) / CGFloat(m.height))
        return (UInt16(clamping: max(cols, 1)), UInt16(clamping: max(rows, 1)))
    }

    func resizeSession() {
        guard session != nil, renderer != nil else { return }
        let size = gridSize()
        if size == lastSize { return }
        // An agent gets the size once it settles: Claude Code redraws at every width it is told, and a
        // window dragged wider left the box's rules, wrapped lines and the status line of each step on
        // screen, which the dressing then did not recognise (the owner, 2026-11-20). A shell follows
        // at once, as before.
        resizeSettle?.invalidate()
        guard agentStatus != nil, lastSize != (0, 0) else { return applySize(size) }
        let timer = Timer(timeInterval: Self.agentResizeSettle, repeats: false) { [weak self] _ in
            MainActor.assumeIsolated { if let self { self.applySize(self.gridSize()) } }
        }
        RunLoop.main.add(timer, forMode: .common)
        resizeSettle = timer
    }

    /// How long the size stays still before an agent gets it.
    static let agentResizeSettle: TimeInterval = 0.15

    private func applySize(_ size: (cols: UInt16, rows: UInt16)) {
        guard let session, let m = renderer?.metrics, size != lastSize else { return }
        lastSize = size
        session.resize(cols: size.cols, rows: size.rows, cellWidth: UInt16(m.width), cellHeight: UInt16(m.height))
        needsDisplay = true
    }

    // MARK: Keyboard

    public override func keyDown(with event: NSEvent) {
        if previewOffer?.isRestart == true { offerRestart(false) }
        restartBlink()
        hideImageHover()
        mouse.caretPlacement &+= 1  // a correction after a click would move the caret off what is typed now
        // A dead key is waiting (´ before e): the input system decides what
        // Backspace, Escape or the next letter do with it.
        if hasMarkedText() {
            interpretKeyEvents([event])
            return
        }
        // The typed text selected (⌘A, the clicks): Delete clears it, a letter replaces it.
        if replaceSelectedText(event) { return }
        // Return to an agent: a message sent, a mark on the scrollbar (the Pane mockup).
        if event.keyCode == 36 || event.keyCode == 76, !event.modifierFlags.contains(.shift), agentStatus != nil {
            scrollbar.mark(cursorRow: lastCursorRow, needs: false)
        }
        switch KeyEncoding.route(keyCode: event.keyCode, modifiers: event.modifierFlags, optionAsMeta: optionAsMeta) {
        case .macEditing(let bytes):
            session?.write(bytes)
        case .core(let key, let mods):
            sendToCore(event, key: key, mods: mods)
        case .text:
            // ⌘ with a key no command took (⌘J): not text for the shell.
            if event.modifierFlags.contains(.command) { return }
            interpretKeyEvents([event])
        }
    }

    /// The core needs the text without Ctrl and Option applied (Ctrl+C is
    /// "c", Meta+B is "b") and the key without Shift, for the kitty protocol.
    private func sendToCore(_ event: NSEvent, key: UInt16, mods: UInt8) {
        let isText = key == UInt16(CADEX_KEY_NONE)
        let text = isText ? event.characters(byApplyingModifiers: event.modifierFlags.intersection([.shift, .capsLock])) ?? "" : ""
        let unshifted = isText ? event.characters(byApplyingModifiers: [])?.unicodeScalars.first?.value ?? 0 : 0
        session?.key(key, mods: mods, text: text, unshifted: unshifted)
    }

    /// Only Mac-style line editing (⌘← ⌘→ ⌘⌫ ⌘⌦) is handled here: it is input
    /// for the shell, not an app action. Every other ⌘ shortcut is a command
    /// (ADR 0005), run by the Shortcuts dispatcher before this view sees it.
    public override func performKeyEquivalent(with event: NSEvent) -> Bool {
        guard event.modifierFlags.contains(.command), window?.firstResponder === self else {
            return super.performKeyEquivalent(with: event)
        }
        if case .macEditing(let editing) = KeyEncoding.route(keyCode: event.keyCode, modifiers: event.modifierFlags, optionAsMeta: optionAsMeta) {
            session?.write(editing)
            return true
        }
        return super.performKeyEquivalent(with: event)
    }

    /// ⌘C: only the selection, and only when there is one; without it the
    /// clipboard keeps what it had (docs/spec/terminal.md).
    func copySelection() {
        // An agent's paragraph copies as one line, as it was written (agent_copy.zig, 2026-12-03).
        guard let text = session?.selectedText(agent: agentStatus != nil) else { return }
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(text, forType: .string)
    }
}
