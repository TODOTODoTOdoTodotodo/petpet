import Foundation
import WinSDK

/// This object is responsible for the tray icon's face: the first pet standing, or running with the CPU load, and
/// CPU and memory numbers in the icon's tooltip. It makes each frame's icon once and destroys them when the pet changes.
final class TrayRunner: LoadDisplay {
    private let tray: TrayMenu
    private weak var look: PetAppearance?
    private var strips: [AnimationKind: [HICON]] = [:]
    /// 평소에 보일, 첫 번째 펫이 서 있는 그림
    private var standing: HICON?
    private weak var standingLook: PetAppearance?
    var language: () -> MenuLanguage = { .english }
    /// 아이콘을 바꾼 횟수와 걸린 시간 (연기 시험 보고서용)
    private(set) var swaps = 0
    private(set) var swapSeconds: TimeInterval = 0

    init(tray: TrayMenu) {
        self.tray = tray
    }

    /// 평소 아이콘을 이 펫으로 (펫이 없으면 기본 앱 아이콘)
    func stand(as look: PetAppearance?) {
        guard look !== standingLook || standing == nil else { return }
        let old = standing
        standing = icons(for: .idle, of: look, onlyFirst: true).first
        standingLook = look
        if strips.isEmpty { tray.update(icon: standing) }
        if let old { _ = DestroyIcon(old) }
    }

    func show(_ pose: RunnerPose?, of look: PetAppearance?) {
        let old = look !== self.look ? strips : [:]
        if look !== self.look {
            strips = [:]
            self.look = look
        }
        var icon = standing
        if let pose {
            let frames = strips[pose.kind] ?? icons(for: pose.kind, of: look, onlyFirst: false)
            strips[pose.kind] = frames
            if pose.frame < frames.count { icon = frames[pose.frame] }
        }
        let start = ProcessInfo.processInfo.systemUptime
        tray.update(icon: icon)
        swapSeconds += ProcessInfo.processInfo.systemUptime - start
        swaps += 1
        // 트레이가 새 그림으로 바뀐 뒤에 옛 그림을 지움
        destroy(old)
    }

    func show(_ numbers: LoadNumbers?) {
        tray.update(tip: numbers?.tip(in: language()) ?? "DeskPet")
    }

    /// 앱을 끌 때 (트레이 아이콘을 내린 뒤)
    func close() {
        destroy(strips)
        strips = [:]
        if let standing { _ = DestroyIcon(standing) }
        standing = nil
    }

    private func destroy(_ old: [AnimationKind: [HICON]]) {
        for icons in old.values {
            for icon in icons { _ = DestroyIcon(icon) }
        }
    }

    private func icons(for kind: AnimationKind, of look: PetAppearance?, onlyFirst: Bool) -> [HICON] {
        var sprites = (look as? WinSkin)?.strip(for: kind, facing: .east) ?? []
        if onlyFirst { sprites = Array(sprites.prefix(1)) }
        let images = sprites.map { $0.texture.image }
        guard let crop = IconCrop(images) else { return [] }
        let made = sprites.compactMap { TrayIcon.make(from: $0.texture.image, crop: crop, mirrored: $0.mirrored) }
        guard made.count == sprites.count else {
            for icon in made { _ = DestroyIcon(icon) }
            return []
        }
        return made
    }
}
