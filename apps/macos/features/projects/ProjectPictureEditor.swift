import AppKit
import Strings
import UILooks
import UniformTypeIdentifiers

/// The picture's part of the "Edit project" sheet (docs/spec/projects.md): the square to cut in, Cut
/// or Whole, the zoom, what shows behind an image with holes, Choose Image… and Remove.
@MainActor
final class ProjectPictureEditor: NSView {
    private(set) var image: CGImage?
    private(set) var crop = PictureCrop()
    /// Another image or another crop than the project's.
    private(set) var changed = false
    var onChange: (() -> Void)?
    let square = PictureCropView()
    let mode = ChoiceSwitch()
    let ground = ChoiceSwitch()
    let slider = NSSlider(value: 1, minValue: PictureCrop.zooms.lowerBound, maxValue: PictureCrop.zooms.upperBound, target: nil, action: nil)
    private let zoomRow = NSStackView()
    private let groundRow = NSStackView()
    private var seesThrough = false

    /// `side`: the previews, under the controls.
    init(image: CGImage?, crop: PictureCrop, previews: NSView) {
        super.init(frame: .zero)
        slider.controlSize = .small
        slider.isContinuous = true
        slider.target = self
        slider.action = #selector(zoomed)
        slider.setAccessibilityLabel(T("Zoom", "Zoom"))
        fill(zoomRow, T("Zoom", "Zoom"), slider)
        fill(groundRow, T("Behind", "Fundo"), ground)
        let choose = DesignButton.make(T("Choose Image…", "Escolher imagem…"), .secondary) { [weak self] in self?.choose() }
        let remove = DesignButton.make(T("Remove", "Tirar"), .secondary) { [weak self] in self?.take(nil) }
        let buttons = NSStackView(views: [choose, remove])
        buttons.spacing = UILooks.pt(DesignTokens.NewTask.Option.gap)
        let controls = NSStackView(views: [mode, zoomRow, groundRow, buttons, previews])
        controls.orientation = .vertical
        controls.alignment = .leading
        controls.spacing = UILooks.pt(DesignTokens.Project.Picture.controlsGap)
        let line = NSStackView(views: [square, controls])
        line.alignment = .top
        line.spacing = UILooks.pt(DesignTokens.NewTask.Frame.inset)
        line.translatesAutoresizingMaskIntoConstraints = false
        addSubview(line)
        NSLayoutConstraint.activate([
            line.topAnchor.constraint(equalTo: topAnchor), line.bottomAnchor.constraint(equalTo: bottomAnchor),
            line.leadingAnchor.constraint(equalTo: leadingAnchor), line.trailingAnchor.constraint(lessThanOrEqualTo: trailingAnchor),
            slider.widthAnchor.constraint(equalToConstant: UILooks.pt(DesignTokens.Project.Picture.zoomWidth)),
        ])
        square.onCrop = { [weak self] in
            guard let self else { return }
            self.set(self.square.crop)
        }
        square.onDropImage = { [weak self] url in self?.pick(url) }
        self.image = image
        self.crop = crop
        seesThrough = image.map(PictureSource.seesThrough) ?? false
        refresh()
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("ProjectPictureEditor is created in code") }

    private func fill(_ row: NSStackView, _ title: String, _ control: NSView) {
        row.spacing = UILooks.pt(DesignTokens.NewTask.Option.gap)
        row.addArrangedSubview(FrameField.text(title))
        row.addArrangedSubview(control)
    }

    /// The picture as the avatar will draw it; nil: the emoji or the letters.
    var rendered: CGImage? { square.rendered }

    /// An image file of the Mac, cut in the middle until the owner moves it.
    func pick(_ url: URL) {
        guard let image = PictureSource.read(url) else { NSSound.beep(); return }
        take(image)
    }

    func take(_ next: CGImage?) {
        image = next
        seesThrough = next.map(PictureSource.seesThrough) ?? false
        set(PictureCrop())
    }

    func set(_ next: PictureCrop) {
        crop = next
        changed = true
        refresh()
        onChange?()
    }

    private func refresh() {
        square.show(image, crop: crop)
        crop = square.crop
        slider.doubleValue = crop.zoom
        mode.isHidden = image == nil
        zoomRow.isHidden = !square.movable
        // An image without holes, cut, covers its square: nothing behind it to choose.
        groundRow.isHidden = image == nil || !(crop.whole || seesThrough)
        mode.show([T("Cut", "Cortar"), T("Whole", "Inteira")], chosen: crop.whole ? 1 : 0) { [weak self] index in
            guard let self else { return }
            var next = self.crop
            next.whole = index == 1
            self.set(next)
        }
        let grounds = PictureCrop.Ground.allCases
        ground.show([T("Project's color", "Cor do projeto"), T("White", "Branco"), T("Black", "Preto")],
                    chosen: grounds.firstIndex(of: crop.ground) ?? 0) { [weak self] index in
            guard let self else { return }
            var next = self.crop
            next.ground = grounds[index]
            self.set(next)
        }
    }

    @objc private func zoomed() {
        var next = crop
        next.zoom = slider.doubleValue
        set(next)
    }

    private func choose() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.image, .pdf]
        panel.canChooseDirectories = false
        guard let window else { return }
        panel.beginSheetModal(for: window) { [weak self] response in
            MainActor.assumeIsolated {
                guard response == .OK, let url = panel.url else { return }
                self?.pick(url)
            }
        }
    }
}
