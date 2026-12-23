import Foundation
import WinSDK

/// This object is responsible for turning a pet's standing picture into the small notification-area icon: it cuts
/// the picture with the crop shared by the motion's frames (`IconCrop`, nearest-neighbor so the pixel art stays sharp)
/// and builds a 32-bit icon with straight alpha (the layout icons use).
enum TrayIcon {
    /// 펫 그림 → 트레이 아이콘. 못 만들면 nil (그때는 기본 앱 아이콘)
    static func make(from image: PremultipliedImage, crop: IconCrop, mirrored: Bool = false) -> HICON? {
        let side = Int(GetSystemMetricsForDpi(SM_CXSMICON, GetDpiForSystem()))
        guard side > 0 else { return nil }
        let pixels = square(image, crop: crop, side: side, mirrored: mirrored)

        var info = BITMAPINFO()
        info.bmiHeader.biSize = DWORD(MemoryLayout<BITMAPINFOHEADER>.size)
        info.bmiHeader.biWidth = LONG(side)
        // 음수 높이: 위쪽 줄부터
        info.bmiHeader.biHeight = -LONG(side)
        info.bmiHeader.biPlanes = 1
        info.bmiHeader.biBitCount = 32
        info.bmiHeader.biCompression = DWORD(BI_RGB)
        var raw: UnsafeMutableRawPointer?
        guard let color = CreateDIBSection(nil, &info, UINT(DIB_RGB_COLORS), &raw, nil, 0), let raw else { return nil }
        pixels.withUnsafeBytes { raw.copyMemory(from: $0.baseAddress!, byteCount: pixels.count) }
        // 알파가 있는 32비트 아이콘은 마스크를 쓰지 않지만 자리는 있어야 함
        let maskBytes = [UInt8](repeating: 0, count: ((side + 15) / 16) * 2 * side)
        guard let mask = CreateBitmap(Int32(side), Int32(side), 1, 1, maskBytes) else {
            _ = DeleteObject(UnsafeMutableRawPointer(color))
            return nil
        }
        var icon = ICONINFO(fIcon: true, xHotspot: 0, yHotspot: 0, hbmMask: mask, hbmColor: color)
        let made = CreateIconIndirect(&icon)
        _ = DeleteObject(UnsafeMutableRawPointer(color))
        _ = DeleteObject(UnsafeMutableRawPointer(mask))
        return made
    }

    /// 잘라 side로 늘린 곧은 알파 BGRA
    private static func square(_ image: PremultipliedImage, crop: IconCrop, side: Int, mirrored: Bool) -> [UInt8] {
        var pixels = crop.cut(image, size: side, mirrored: mirrored).bgra
        for index in stride(from: 0, to: pixels.count, by: 4) {
            let alpha = Int(pixels[index + 3])
            guard alpha > 0 else { continue }
            // 미리 곱한 값 → 곧은 알파
            for channel in 0..<3 {
                pixels[index + channel] = UInt8(min(Int(pixels[index + channel]) * 255 / alpha, 255))
            }
        }
        return pixels
    }
}
