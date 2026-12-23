import AppKit
import Strings
import UILooks

/// The form of the "Edit project" sheet (plan 36 phase B; docs/adr/0038-rail-and-side-column.md):
/// the name, the picture (an image of the Mac, or an emoji, or the letter), the color, and when
/// creating, the folder. The app shows it in the frame's sheet and applies what it says.
@MainActor
public final class ProjectEditForm: NSView {
    typealias NT = DesignTokens.NewTask
    public let nameField = NSTextField()
    let emojiField = NSTextField()
    /// The sidebar's size and the pages'.
    private let small = ProjectPreview(size: DesignTokens.WorkSidebar.Avatar.size, radius: DesignTokens.WorkSidebar.Avatar.radius)
    private let large = ProjectPreview()
    private let smallName = FrameField.text("")
    let picture: ProjectPictureEditor
    /// Anything the avatar shows changed (the app draws it in the sidebar while the sheet is open).
    public var onChange: (() -> Void)?
    private let folderLabel = FrameField.text("")
    private var swatches: [(name: String?, view: ColorSwatch)] = []
    public private(set) var color: String?
    public private(set) var folder: String?

    /// `colors`: the work colors by name and how they look; `picture`: the current one's original and crop;
    /// `folder`: nil edits, a path (or "") creates and shows the folder row.
    public init(name: String, color: String?, colors: [(name: String, color: NSColor)], picture current: (image: CGImage, crop: PictureCrop)?, emoji: String?,
                folder: String?) {
        self.color = color
        self.folder = folder
        let previews = NSStackView(views: [small, smallName, large])
        previews.spacing = UILooks.pt(DesignTokens.WorkSidebar.Row.gap)
        previews.setCustomSpacing(UILooks.pt(DesignTokens.NewTask.Frame.inset), after: smallName)
        picture = ProjectPictureEditor(image: current?.image, crop: current?.crop ?? PictureCrop(), previews: previews)
        super.init(frame: .zero)
        nameField.stringValue = name
        nameField.placeholderString = T("The project's name", "O nome do projeto")
        emojiField.stringValue = emoji ?? ""
        emojiField.placeholderString = T("Emoji", "Emoji")
        emojiField.target = self
        emojiField.action = #selector(emojiChanged)
        nameField.delegate = self
        emojiField.delegate = self
        var rows: [NSView] = [FrameField.labeled(T("Name", "Nome"), FrameField.field(nameField)), pictureRow(), emojiRow(), colorRow(colors)]
        if let folder {
            folderLabel.stringValue = folder.isEmpty ? T("No folder chosen", "Nenhuma pasta escolhida") : folder
            let choose = DesignButton.make(T("Choose…", "Escolher…"), .secondary) { [weak self] in self?.chooseFolder() }
            rows.append(FrameField.labeled(T("Folder", "Pasta"), line([folderLabel, choose])))
        }
        let column = FrameField.column(rows, gap: NT.Frame.labelTop)
        addSubview(column)
        NSLayoutConstraint.activate([
            column.topAnchor.constraint(equalTo: topAnchor), column.bottomAnchor.constraint(equalTo: bottomAnchor),
            column.leadingAnchor.constraint(equalTo: leadingAnchor), column.trailingAnchor.constraint(equalTo: trailingAnchor),
        ])
        for row in rows { row.widthAnchor.constraint(equalTo: column.widthAnchor).isActive = true }
        picture.onChange = { [weak self] in self?.refreshPreview() }
        refreshPreview()
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("ProjectEditForm is created in code") }

    public var emoji: String { emojiField.stringValue.trimmingCharacters(in: .whitespaces) }

    /// The picture on Save: as it was, taken away, or this image cut this way.
    public enum Picture { case kept, removed, new(CGImage, PictureCrop) }
    public var chosenPicture: Picture {
        guard picture.changed else { return .kept }
        return picture.image.map { .new($0, picture.crop) } ?? .removed
    }
    /// The picture as the avatar draws it now; nil: the emoji or the letters.
    public var shownPicture: CGImage? { picture.rendered }

    private func pictureRow() -> NSView {
        FrameField.labeled(T("Picture", "Imagem"), picture)
    }

    private func emojiRow() -> NSView {
        emojiField.widthAnchor.constraint(equalToConstant: UILooks.pt(DesignTokens.Rail.width)).isActive = true
        return FrameField.labeled(T("Emoji, when there is no picture", "Emoji, quando não há imagem"), line([FrameField.field(emojiField)]))
    }

    private func colorRow(_ colors: [(name: String, color: NSColor)]) -> NSView {
        let all: [(String?, NSColor?)] = [(nil, nil)] + colors.map { ($0.name, $0.color) }
        swatches = all.map { name, color in
            let swatch = ColorSwatch(color: color, tip: name ?? T("No color", "Sem cor"))
            swatch.onPress = { [weak self] in
                self?.color = name
                self?.refreshPreview()
            }
            return (name, swatch)
        }
        return FrameField.labeled(T("Color", "Cor"), line(swatches.map(\.view)))
    }

    private func line(_ views: [NSView]) -> NSView {
        let stack = NSStackView(views: views)
        stack.orientation = .horizontal
        stack.alignment = .centerY
        stack.spacing = UILooks.pt(NT.Option.gap)
        return stack
    }

    private func chooseFolder() {
        let panel = NSOpenPanel()
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        guard let window else { return }
        panel.beginSheetModal(for: window) { [weak self] response in
            MainActor.assumeIsolated {
                guard response == .OK, let path = panel.url?.path, let self else { return }
                self.folder = path
                self.folderLabel.stringValue = path
                if self.nameField.stringValue.isEmpty { self.nameField.stringValue = (path as NSString).lastPathComponent }
                self.refreshPreview()
            }
        }
    }

    @objc private func emojiChanged() { refreshPreview() }

    /// The avatar as the sidebar and the pages will show it, and the app told (its sidebar shows it too).
    func refreshPreview() {
        let swatch = swatches.first { $0.name == color }?.view.color
        let letter = nameField.stringValue.first { $0.isLetter || $0.isNumber }.map { String($0).uppercased() } ?? "•"
        for preview in [small, large] {
            preview.show(picture: picture.rendered, mark: emoji.isEmpty ? letter : emoji, emoji: !emoji.isEmpty, color: swatch)
        }
        smallName.stringValue = nameField.stringValue
        picture.square.ground = swatch ?? DesignTokens.Rail.Tile.bg
        for (name, view) in swatches { view.chosen = name == color }
        onChange?()
    }
}

extension ProjectEditForm: NSTextFieldDelegate {
    public func controlTextDidChange(_ notification: Notification) { refreshPreview() }
}
