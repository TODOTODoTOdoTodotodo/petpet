import AppKit
import SpriteKit

/// This object is responsible for the menu bar button's face: 👾, or the running first pet, with small CPU and memory
/// numbers beside it. The pet is drawn by swapping one layer's contents, because replacing the button image
/// many times a second costs about twenty times more CPU.
final class StatusRunner: LoadDisplay {
    private static let petSide: CGFloat = 18
    private static let gap: CGFloat = 4
    private static let height: CGFloat = 20
    private static let font = NSFont.monospacedDigitSystemFont(ofSize: 9, weight: .semibold)

    private let button: NSStatusBarButton
    private let pet = PetLayerView(frame: NSRect(x: 0, y: 0, width: petSide, height: petSide))
    private var numbers: LoadNumbers?
    private var isRunning = false
    /// 지금 자른 그림들의 스킨과 동작별 프레임
    private weak var look: PetAppearance?
    private var strips: [AnimationKind: [CGImage]] = [:]
    /// 버튼에 그린 것 (같으면 다시 그리지 않음)
    private var drawnFace = ""
    /// 메뉴 막대 언어
    var language: () -> MenuLanguage = { .english }
    /// 버튼 폭이 바뀜 (주운 물건이 날아갈 자리를 다시 맞춤)
    var onResize: (() -> Void)?

    init(button: NSStatusBarButton) {
        self.button = button
        button.imagePosition = .imageTrailing
        button.imageHugsTitle = true
        pet.isHidden = true
        button.addSubview(pet)
        drawFace()
    }

    func show(_ pose: RunnerPose?, of look: PetAppearance?) {
        if look !== self.look {
            strips = [:]
            self.look = look
        }
        let frames = pose.map { strip(for: $0.kind, of: look as? MacSkin) } ?? []
        if let pose, pose.frame < frames.count {
            pet.show(frames[pose.frame])
        }
        // 그릴 그림이 없으면 👾
        guard isRunning != !frames.isEmpty else { return }
        isRunning = !frames.isEmpty
        drawFace()
    }

    func show(_ numbers: LoadNumbers?) {
        self.numbers = numbers
        drawFace()
    }

    private func strip(for kind: AnimationKind, of skin: MacSkin?) -> [CGImage] {
        if let ready = strips[kind] { return ready }
        let sprites = skin?.strip(for: kind, facing: .east) ?? []
        let images = sprites.compactMap { MacSpriteLoader.premultiplied($0.texture.cgImage()) }
        var cut: [CGImage] = []
        if images.count == sprites.count, let crop = IconCrop(images) {
            cut = zip(images, sprites).compactMap { crop.cut($0, size: crop.side, mirrored: $1.mirrored).cgImage }
        }
        strips[kind] = cut
        return cut
    }

    /// 버튼의 글자와 그림. 보이는 것이 같으면 그대로 둠
    private func drawFace() {
        let words = numbers.map { "\($0.cpuText) \($0.memoryText)" }
        let face = "\(isRunning) \(words ?? "")"
        guard face != drawnFace else { return }
        drawnFace = face
        let width = button.image?.size.width ?? 0
        let hadTitle = !button.title.isEmpty
        button.title = isRunning ? "" : "👾"
        button.image = picture()
        button.setAccessibilityLabel(numbers?.tip(in: language()) ?? "DeskPet")
        pet.isHidden = !isRunning
        if width != button.image?.size.width ?? 0 || hadTitle == isRunning {
            // 버튼 크기는 다음 화면 갱신 때 정해짐
            DispatchQueue.main.async { [weak self] in
                self?.placePet()
                self?.onResize?()
            }
        }
        placePet()
    }

    /// 펫 자리(빈칸)와 수치를 한 장에. 둘 다 없으면 nil
    private func picture() -> NSImage? {
        guard isRunning || numbers != nil else { return nil }
        let labels = ["CPU", "MEM"]
        let values = numbers.map { [$0.cpuText, $0.memoryText] }
        let style: [NSAttributedString.Key: Any] = [.font: Self.font, .foregroundColor: NSColor.black]
        func width(_ text: String) -> CGFloat { ceil((text as NSString).size(withAttributes: style).width) }
        let labelWidth = labels.map(width).max() ?? 0
        // 100%가 들어가는 폭으로 고정
        let numbersWidth = values == nil ? 0 : labelWidth + Self.gap + width("100%")
        let petWidth = isRunning ? Self.petSide : 0
        let space = isRunning && values != nil ? Self.gap : 0
        let image = NSImage(size: NSSize(width: petWidth + space + numbersWidth, height: Self.height), flipped: true) { _ in
            guard let values else { return true }
            for row in 0..<2 {
                let y = CGFloat(row) * Self.height / 2 - 0.5
                (labels[row] as NSString).draw(at: NSPoint(x: petWidth + space, y: y), withAttributes: style)
                let x = petWidth + space + numbersWidth - width(values[row])
                (values[row] as NSString).draw(at: NSPoint(x: x, y: y), withAttributes: style)
            }
            return true
        }
        image.isTemplate = true
        return image
    }

    /// 펫 뷰를 버튼 그림의 왼쪽 빈칸에 맞춤
    private func placePet() {
        guard isRunning, let width = button.image?.size.width else { return }
        let x = ((button.bounds.width - width) / 2).rounded()
        pet.setFrameOrigin(NSPoint(x: x, y: ((button.bounds.height - Self.petSide) / 2).rounded()))
    }
}

/// This object is responsible for showing one pixel-sharp picture inside the menu bar button while letting clicks through to it.
private final class PetLayerView: NSView {
    override init(frame: NSRect) {
        super.init(frame: frame)
        wantsLayer = true
        layerContentsRedrawPolicy = .never
        layer?.magnificationFilter = .nearest
        layer?.minificationFilter = .nearest
        layer?.contentsGravity = .resizeAspect
    }

    required init?(coder: NSCoder) { nil }

    override func hitTest(_ point: NSPoint) -> NSView? { nil }

    func show(_ image: CGImage) {
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        layer?.contents = image
        CATransaction.commit()
    }
}

private extension PremultipliedImage {
    var cgImage: CGImage? {
        guard let provider = CGDataProvider(data: Data(bgra) as CFData) else { return nil }
        let layout = CGBitmapInfo(rawValue: CGImageAlphaInfo.premultipliedFirst.rawValue | CGBitmapInfo.byteOrder32Little.rawValue)
        return CGImage(width: width, height: height, bitsPerComponent: 8, bitsPerPixel: 32, bytesPerRow: width * 4,
                       space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: layout, provider: provider,
                       decode: nil, shouldInterpolate: false, intent: .defaultIntent)
    }
}
