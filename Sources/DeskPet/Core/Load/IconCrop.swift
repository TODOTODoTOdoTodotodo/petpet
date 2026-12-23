import Foundation

/// This object is responsible for cutting a pet's frames to one shared square for a small icon: wide enough for every
/// frame of the motion, centered on them, with the lowest pixel on the bottom edge, so the icon never jitters.
struct IconCrop: Equatable {
    /// 정사각형 왼쪽 위 (그림 픽셀, 위에서 아래). 그림 밖일 수 있음
    let originX: Int
    let originY: Int
    let side: Int

    /// 보이는 픽셀이 없으면 nil
    init?(_ images: [PremultipliedImage]) {
        var left = Int.max, top = Int.max, right = -1, bottom = -1
        for image in images {
            for y in 0..<image.height {
                for x in 0..<image.width where image.bgra[(y * image.width + x) * 4 + 3] > 0 {
                    left = min(left, x); right = max(right, x)
                    top = min(top, y); bottom = max(bottom, y)
                }
            }
        }
        guard right >= left, bottom >= top else { return nil }
        side = max(right - left, bottom - top) + 1
        originX = left - (side - (right - left + 1)) / 2
        // 발이 아이콘 바닥에 닿게 아래를 맞춤
        originY = bottom + 1 - side
    }

    /// 정사각형을 size×size 칸으로 옮긴 그림 (가장 가까운 점, 미리 곱한 알파)
    func cut(_ image: PremultipliedImage, size: Int, mirrored: Bool = false) -> PremultipliedImage {
        var pixels = [UInt8](repeating: 0, count: size * size * 4)
        for row in 0..<size {
            let y = originY + (row * 2 + 1) * side / (size * 2)
            guard y >= 0, y < image.height else { continue }
            for column in 0..<size {
                let offset = (column * 2 + 1) * side / (size * 2)
                let x = originX + (mirrored ? side - 1 - offset : offset)
                guard x >= 0, x < image.width else { continue }
                let source = (y * image.width + x) * 4, target = (row * size + column) * 4
                for channel in 0..<4 { pixels[target + channel] = image.bgra[source + channel] }
            }
        }
        return PremultipliedImage(width: size, height: size, bgra: pixels)
    }
}
