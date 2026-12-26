import CCadex
import Metal
import QuartzCore
import simd

/// One quad for the GPU. Layout matches `Instance` in TerminalShaders.
struct QuadInstance {
    var origin: SIMD2<Float>
    var size: SIMD2<Float>
    var uv: SIMD4<Float>
    var color: SIMD4<Float>
    var kind: UInt32
    /// A glyph's cell background, 0xRRGGBB, for the minimum contrast.
    var background: UInt32 = 0
    // Scalars, not SIMD3: SIMD3<UInt32> is 16 bytes and made the
    // stride 80 instead of the shader.s 64, scrambling every glyph after the
    // first (found 2026-10-19, first run of the app).
    var pad1: UInt32 = 0
    var pad2: UInt32 = 0

    /// Must equal sizeof(Instance) in TerminalShaders.
    static let shaderStride = 64

    static let solid: UInt32 = 0
    static let maskGlyph: UInt32 = 1
    static let colorGlyph: UInt32 = 2
    /// A rounded rectangle (ClaudeDress): uv is the quad's own pixels, pad1 the corner radius and
    /// pad2 the outline's width (0 filled), both as Float bits. A mask glyph's pad1 is the contrast
    /// it keeps over glass (GlassText), as Float bits too; 0 leaves the uniform's.
    static let rounded: UInt32 = 3
}

/// Draws a cadex_terminal_frame with Metal: one instanced draw call.
@MainActor
final class TerminalRenderer {
    let device: MTLDevice
    private let queue: MTLCommandQueue
    private let pipeline: MTLRenderPipelineState
    private(set) var atlas: GlyphAtlas
    private(set) var font: TerminalFont
    private var builder = QuadBuilder()
    /// The theme's selection color; nil tints with the text color.
    var selectionColor: UInt32?
    /// The default background's opacity (TerminalAppearance.backgroundAlpha).
    var backgroundAlpha: Double = 1
    /// The ground behind the text over glass (TerminalAppearance.glass).
    var glass: UInt32?
    /// The WCAG ratio text keeps against its cell (terminal.minimumContrast);
    /// 1 leaves the colors alone. Applied in the vertex shader, once per glyph.
    var minimumContrast: Float = 1

    /// Several frames can be in flight; each writes its own buffer.
    private static let buffersInFlight = 3
    private var buffers: [MTLBuffer?] = Array(repeating: nil, count: buffersInFlight)
    private var bufferIndex = 0
    private let inFlight = DispatchSemaphore(value: buffersInFlight)

    /// The queue and the pipeline are the app's, the atlas is shared by the
    /// terminals with the same font (TerminalGPU.swift).
    init?(device: MTLDevice, atlas: GlyphAtlas, pixelFormat: MTLPixelFormat) {
        guard let queue = TerminalGPU.queue(device),
              let pipeline = TerminalGPU.pipeline(device, pixelFormat: pixelFormat, make: Self.makePipeline)
        else { return nil }
        self.device = device
        self.queue = queue
        self.atlas = atlas
        self.font = atlas.font
        self.pipeline = pipeline
    }

    var metrics: CellMetrics { font.metrics }

    /// The theme's colors for Claude's (ClaudeDress), set with the terminal's colors.
    var claudePalette: ClaudeDress.Palette?
    /// Where the last frame drew each row, from where it was written (ClaudeDress.Plan.shift); nil
    /// when nothing moved. The mouse undoes it: a click lands on the cell Claude wrote.
    private(set) var lastShift: [(dx: Int, dy: Int)]?

    /// The dressing of this frame, while Claude runs in front; `atBottom` for a frame with the
    /// screen's foot pinned over its history (ClaudeFootPin).
    private func dress(_ frame: cadex_terminal_frame, _ overlay: DrawOverlay, atBottom: Bool? = nil) -> ClaudeDress.Plan? {
        guard overlay.dressClaude, let palette = claudePalette, let cells = frame.cells, let text = frame.text else { return nil }
        return ClaudeDress.plan(cells: cells, text: text, cols: Int(frame.cols), rows: Int(frame.rows), palette: palette,
                                atBottom: atBottom ?? (frame.scroll_offset + UInt32(frame.rows) >= frame.scroll_total),
                                // A hidden cursor is not where Claude writes: with ↓ on its "1 shell", it
                                // parks it at the bottom and the foot stayed up with half the pane empty
                                // under it (the owner, 2026-12-15).
                                cursorRow: frame.cursor_visible ? Int(frame.cursor_y) : nil)
    }

    /// The history rows last put over the screen (ClaudeTopFill), asked again only when it scrolls.
    private var topRows: ClaudeTopFill.Rows?

    /// The drawn row where Claude's pinned foot starts while the view is scrolled; nil when nothing
    /// is pinned. A click there goes back to the bottom first (TerminalMouse).
    private(set) var pinnedFrom: Int?

    /// Asked with the history row on the pane's first line while Claude's foot is pinned, nil when it is
    /// not: true when something of the app's takes that line (TerminalMessageStrip), left empty then.
    var takesFirstRow: ((Int?) -> Bool)?

    /// The quads of a frame, with Claude's foot pinned over the history when `bottom` (the screen's
    /// bottom while the view is scrolled) has one.
    private func quads(_ frame: cadex_terminal_frame, bottom: cadex_terminal_frame?, padding: SIMD2<Float>, size: CGSize,
                       overlay: DrawOverlay, history: ((Int) -> UnsafePointer<cadex_terminal_frame>?)?) -> [QuadInstance] {
        let viewSize = SIMD2(Float(size.width), Float(size.height))
        if overlay.dressClaude, let bottom, let palette = claudePalette,
           let pin = ClaudeFootPin.compose(view: frame, bottom: bottom, palette: palette) {
            return pin.with { composite in
                var plan = dress(composite, overlay, atBottom: true)
                lastShift = plan.map(\.shift)
                pinnedFrom = pin.from + (plan.map { $0.shift[pin.from].dy } ?? 0)
                // Scrolled up too, the rows the dress moves down take the history above (the owner,
                // 2026-12-15: the gap came back as soon as he scrolled).
                if let filled = filledTop(composite, scrolled: true, plan: plan, overlay: overlay, history: history, padding: padding, viewSize: viewSize) {
                    return filled
                }
                if takesFirstRow?(Int(composite.scroll_offset)) == true { plan?.clearFirstRow(cols: Int(composite.cols)) }
                return builder.build(frame: composite, atlas: atlas, metrics: font.metrics, padding: padding, viewSize: viewSize,
                                     overlay: overlay, selection: selectionColor, dress: plan, glass: glass)
            }
        }
        let plan = dress(frame, overlay)
        lastShift = plan.map(\.shift)
        pinnedFrom = nil
        _ = takesFirstRow?(nil)
        if let filled = filledTop(frame, scrolled: false, plan: plan, overlay: overlay, history: history, padding: padding, viewSize: viewSize) {
            return filled
        }
        return builder.build(frame: frame, atlas: atlas, metrics: font.metrics, padding: padding, viewSize: viewSize,
                             overlay: overlay, selection: selectionColor, dress: plan, glass: glass)
    }

    /// The rows the dress moved down, filled from the history above the frame's first row
    /// (ClaudeTopFill); nil when nothing moved or there is no history. The mouse keeps the frame's
    /// own plan: a click on those history rows lands nowhere. `scrolled` up, the owner sees any of the
    /// history; at the bottom, only this conversation's (after a /clear).
    private func filledTop(_ frame: cadex_terminal_frame, scrolled: Bool, plan: ClaudeDress.Plan?, overlay: DrawOverlay,
                           history: ((Int) -> UnsafePointer<cadex_terminal_frame>?)?, padding: SIMD2<Float>,
                           viewSize: SIMD2<Float>) -> [QuadInstance]? {
        guard let plan, let history, let moved = plan.shift.first?.dy, moved > 0,
              let key = ClaudeTopFill.key(view: frame, moved: moved),
              let older = topRows?.key == key ? topRows : ClaudeTopFill.rows(for: key, history: history),
              let shown = scrolled ? older : older.sinceBanner(view: frame),
              let fill = ClaudeTopFill.compose(view: frame, older: shown) else { return nil }
        topRows = older
        return fill.with { composite in
            guard var whole = dress(composite, overlay, atBottom: true) else { return [] }
            fill.lift(&whole)
            if scrolled, takesFirstRow?(Int(composite.scroll_offset)) == true { whole.clearFirstRow(cols: Int(composite.cols)) }
            return builder.build(frame: composite, atlas: atlas, metrics: font.metrics, padding: padding, viewSize: viewSize,
                                 overlay: fill.overlay(overlay), selection: selectionColor, dress: whole, glass: glass)
        }
    }

    /// Off the screen: the quads and the GPU buffers go (2 to 6 MB for each hidden terminal, the
    /// owner's app, 2026-12-25); a frame still in flight keeps its own buffer until it is done.
    func releaseFrames() {
        builder = QuadBuilder()
        buffers = Array(repeating: nil, count: Self.buffersInFlight)
        topRows = nil
    }

    /// The display scale or font changed: the atlas for the new one.
    func setAtlas(_ newAtlas: GlyphAtlas) {
        font = newAtlas.font
        atlas = newAtlas
    }

    /// `history`: a screenful of the history from a row (cadex_terminal_history_frame), for the rows
    /// Claude's dress moves down (ClaudeTopFill).
    func draw(_ frame: cadex_terminal_frame, bottom: cadex_terminal_frame? = nil, padding: SIMD2<Float>, in drawable: CAMetalDrawable,
              size: CGSize, overlay: DrawOverlay = DrawOverlay(), synchronously: Bool = false,
              history: ((Int) -> UnsafePointer<cadex_terminal_frame>?)? = nil) {
        let quads = quads(frame, bottom: bottom, padding: padding, size: size, overlay: overlay, history: history)

        inFlight.wait()
        bufferIndex = (bufferIndex + 1) % Self.buffersInFlight
        guard let buffer = buffer(for: quads), let commands = queue.makeCommandBuffer() else {
            inFlight.signal()
            return
        }
        let semaphore = inFlight
        commands.addCompletedHandler { _ in semaphore.signal() }

        encode(quads.count, buffer: buffer, background: frame.background, into: drawable.texture, size: size, commands: commands)
        // With the layer's transaction (a new surface's first frame), the
        // drawable is shown once the work is scheduled, with the frame.
        if synchronously {
            commands.commit()
            commands.waitUntilScheduled()
            drawable.present()
        } else {
            commands.present(drawable)
            commands.commit()
        }
    }

    /// The pass that draws `count` quads of `buffer` over the background, into `texture`.
    private func encode(_ count: Int, buffer: MTLBuffer, background: UInt32, into texture: MTLTexture, size: CGSize, commands: MTLCommandBuffer) {
        let pass = MTLRenderPassDescriptor()
        pass.colorAttachments[0].texture = texture
        pass.colorAttachments[0].loadAction = .clear
        pass.colorAttachments[0].storeAction = .store
        pass.colorAttachments[0].clearColor = Self.clearColor(background, alpha: backgroundAlpha)
        guard let encoder = commands.makeRenderCommandEncoder(descriptor: pass) else { return }
        var uniforms = SIMD4<Float>(Float(size.width), Float(size.height), minimumContrast, 0)
        encoder.setRenderPipelineState(pipeline)
        encoder.setVertexBuffer(buffer, offset: 0, index: 0)
        encoder.setVertexBytes(&uniforms, length: MemoryLayout<SIMD4<Float>>.size, index: 1)
        encoder.setFragmentTexture(atlas.texture, index: 0)
        // No emoji yet: the letters' in its place, never sampled.
        encoder.setFragmentTexture(atlas.colorTexture ?? atlas.texture, index: 1)
        if count > 0 { encoder.drawPrimitives(type: .triangleStrip, vertexStart: 0, vertexCount: 4, instanceCount: count) }
        encoder.endEncoding()
    }

    /// The frame as a picture, drawn the same way into a texture off screen (a window capture does
    /// not get the Metal layer: the test instance's snapshots and the comparisons with the mockups).
    func image(_ frame: cadex_terminal_frame, bottom: cadex_terminal_frame? = nil, padding: SIMD2<Float>, size: CGSize,
               overlay: DrawOverlay = DrawOverlay(), history: ((Int) -> UnsafePointer<cadex_terminal_frame>?)? = nil) -> CGImage? {
        let width = Int(size.width), height = Int(size.height)
        guard width > 0, height > 0 else { return nil }
        let quads = quads(frame, bottom: bottom, padding: padding, size: size, overlay: overlay, history: history)
        let described = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: .bgra8Unorm, width: width, height: height, mipmapped: false)
        described.usage = [.renderTarget]
        described.storageMode = .shared
        let length = max(1, quads.count) * MemoryLayout<QuadInstance>.stride
        guard let texture = device.makeTexture(descriptor: described), let commands = queue.makeCommandBuffer(),
              let buffer = device.makeBuffer(length: length, options: .storageModeShared) else { return nil }
        quads.withUnsafeBytes { bytes in if let base = bytes.baseAddress { buffer.contents().copyMemory(from: base, byteCount: bytes.count) } }
        encode(quads.count, buffer: buffer, background: frame.background, into: texture, size: size, commands: commands)
        commands.commit()
        commands.waitUntilCompleted()
        var pixels = [UInt8](repeating: 0, count: width * height * 4)
        texture.getBytes(&pixels, bytesPerRow: width * 4, from: MTLRegionMake2D(0, 0, width, height), mipmapLevel: 0)
        let info = CGBitmapInfo(rawValue: CGImageAlphaInfo.premultipliedFirst.rawValue | CGBitmapInfo.byteOrder32Little.rawValue)
        guard let provider = CGDataProvider(data: Data(pixels) as CFData) else { return nil }
        return CGImage(width: width, height: height, bitsPerComponent: 8, bitsPerPixel: 32, bytesPerRow: width * 4,
                       space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: info, provider: provider, decode: nil, shouldInterpolate: false,
                       intent: .defaultIntent)
    }

    private func buffer(for quads: [QuadInstance]) -> MTLBuffer? {
        let length = max(1, quads.count) * MemoryLayout<QuadInstance>.stride
        if let existing = buffers[bufferIndex], existing.length >= length {
            quads.withUnsafeBytes { existing.contents().copyMemory(from: $0.baseAddress!, byteCount: $0.count) }
            return existing
        }
        // Grow with headroom so a busy screen does not reallocate every frame.
        let created = device.makeBuffer(length: length * 2, options: .storageModeShared)
        quads.withUnsafeBytes { bytes in
            if let base = bytes.baseAddress { created?.contents().copyMemory(from: base, byteCount: bytes.count) }
        }
        buffers[bufferIndex] = created
        return created
    }

    private static func makePipeline(_ device: MTLDevice, _ pixelFormat: MTLPixelFormat) -> MTLRenderPipelineState? {
        guard let library = try? device.makeLibrary(source: TerminalShaders.source, options: nil) else { return nil }
        let descriptor = MTLRenderPipelineDescriptor()
        descriptor.vertexFunction = library.makeFunction(name: "terminal_vertex")
        descriptor.fragmentFunction = library.makeFunction(name: "terminal_fragment")
        let color = descriptor.colorAttachments[0]!
        color.pixelFormat = pixelFormat
        color.isBlendingEnabled = true
        color.sourceRGBBlendFactor = .one
        color.sourceAlphaBlendFactor = .one
        color.destinationRGBBlendFactor = .oneMinusSourceAlpha
        color.destinationAlphaBlendFactor = .oneMinusSourceAlpha
        return try? device.makeRenderPipelineState(descriptor: descriptor)
    }

    /// Premultiplied, like everything the pipeline blends.
    private static func clearColor(_ rgb: UInt32, alpha: Double) -> MTLClearColor {
        let c = rgba(rgb)
        return MTLClearColor(red: Double(c.x) * alpha, green: Double(c.y) * alpha, blue: Double(c.z) * alpha, alpha: alpha)
    }
}

func rgba(_ rgb: UInt32, alpha: Float = 1) -> SIMD4<Float> {
    SIMD4(Float((rgb >> 16) & 0xFF) / 255, Float((rgb >> 8) & 0xFF) / 255, Float(rgb & 0xFF) / 255, alpha)
}
