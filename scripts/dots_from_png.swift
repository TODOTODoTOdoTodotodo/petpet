// This script is responsible for turning a region of a CC0 pixel-art PNG into DeskPet's text dot rows
// (one character per pixel, "." for transparent) with an exact color palette, so scenery art lives in code
// and every platform draws it the same way. It never blends colors: each source pixel becomes one dot, or with
// --half each 2x2 block becomes the dot its most common color picks.
//
// 사용법:
//   swift scripts/dots_from_png.swift <png> <x> <y> <w> <h> [--frames N] [--clear RRGGBB] [--erase x,y,w,h]... [--trim] [--half] [--preview PNG] [--name NAME]
//   - x y w h: 왼쪽 위 기준 자를 영역 (픽셀). --frames N이면 그 영역을 가로로 N칸 나눈 프레임들
//   - --clear: 투명으로 볼 배경색 (불투명 배경 타일셋용)
//   - --erase: 원본 좌표의 사각형을 투명으로 (옆에 붙은 덤불, 다리 같은 것을 뺄 때, 여러 번 가능)
//   - --trim: 모든 프레임에 공통인 빈 테두리를 잘라냄
//   - --half: 2x2 칸을 한 칸으로 (가장 많은 색, 같으면 불투명, 그중 어두운 색. 외곽선을 살리기 위함)
//   - --preview out.png: 첫 장을 4배로 그린 확인용 PNG
// 출력: Swift 배열 리터럴 (frames, palette)
import Foundation
import ImageIO
import CoreGraphics

let args = CommandLine.arguments
guard args.count >= 6, let x0 = Int(args[2]), let y0 = Int(args[3]), let w = Int(args[4]), let h = Int(args[5]) else {
    FileHandle.standardError.write("usage: dots_from_png.swift <png> <x> <y> <w> <h> [--frames N] [--clear RRGGBB] [--trim] [--half] [--preview PNG] [--name NAME]\n".data(using: .utf8)!)
    exit(1)
}
func option(_ name: String) -> String? {
    args.firstIndex(of: name).flatMap { $0 + 1 < args.count ? args[$0 + 1] : nil }
}
let frameCount = option("--frames").flatMap(Int.init) ?? 1
let clear = option("--clear").flatMap { UInt32($0, radix: 16) }
let trim = args.contains("--trim")
let name = option("--name") ?? "art"
let half = args.contains("--half")
let preview = option("--preview")
let erased: [(Int, Int, Int, Int)] = args.indices.filter { args[$0] == "--erase" && $0 + 1 < args.count }.compactMap { index in
    let parts = args[index + 1].split(separator: ",").compactMap { Int($0) }
    return parts.count == 4 ? (parts[0], parts[1], parts[2], parts[3]) : nil
}

guard let source = CGImageSourceCreateWithURL(URL(fileURLWithPath: args[1]) as CFURL, nil),
      let cg = CGImageSourceCreateImageAtIndex(source, 0, nil) else {
    FileHandle.standardError.write("cannot read \(args[1])\n".data(using: .utf8)!)
    exit(1)
}
// 원본 픽셀을 그대로 RGBA로 받음
let width = cg.width, height = cg.height
var bytes = [UInt8](repeating: 0, count: width * height * 4)
let space = CGColorSpaceCreateDeviceRGB()
let context = CGContext(data: &bytes, width: width, height: height, bitsPerComponent: 8, bytesPerRow: width * 4,
                        space: space, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
context.interpolationQuality = .none
context.draw(cg, in: CGRect(x: 0, y: 0, width: width, height: height))

/// 그 픽셀의 색 (투명이면 nil)
func color(_ x: Int, _ y: Int) -> UInt32? {
    if erased.contains(where: { x >= $0.0 && x < $0.0 + $0.2 && y >= $0.1 && y < $0.1 + $0.3 }) { return nil }
    let i = (y * width + x) * 4
    let a = bytes[i + 3]
    guard a >= 128 else { return nil }
    let rgb = UInt32(bytes[i]) << 16 | UInt32(bytes[i + 1]) << 8 | UInt32(bytes[i + 2])
    return rgb == clear ? nil : rgb
}

let frameWidth = w / frameCount
var minX = frameWidth, minY = h, maxX = -1, maxY = -1
for f in 0..<frameCount {
    for y in 0..<h {
        for x in 0..<frameWidth where color(x0 + f * frameWidth + x, y0 + y) != nil {
            minX = min(minX, x); maxX = max(maxX, x); minY = min(minY, y); maxY = max(maxY, y)
        }
    }
}
let box = trim && maxX >= 0 ? (minX, minY, maxX - minX + 1, maxY - minY + 1) : (0, 0, frameWidth, h)

/// 결과 한 칸의 색. --half면 2x2 칸에서 가장 많은 색 (같으면 불투명, 그중 어두운 색)
func dot(_ f: Int, _ x: Int, _ y: Int) -> UInt32? {
    let sx = x0 + f * frameWidth + box.0, sy = y0 + box.1
    guard half else { return color(sx + x, sy + y) }
    var tally: [UInt32?: Int] = [:]
    for dy in 0..<2 {
        for dx in 0..<2 where 2 * x + dx < box.2 && 2 * y + dy < box.3 {
            tally[color(sx + 2 * x + dx, sy + 2 * y + dy), default: 0] += 1
        }
    }
    func darkness(_ rgb: UInt32?) -> Int {
        guard let rgb else { return -1 }
        return 765 - Int(rgb >> 16 & 0xFF) - Int(rgb >> 8 & 0xFF) - Int(rgb & 0xFF)
    }
    return tally.max { lhs, rhs in
        lhs.value != rhs.value ? lhs.value < rhs.value : darkness(lhs.key) < darkness(rhs.key)
    }?.key ?? nil
}
let outWidth = half ? (box.2 + 1) / 2 : box.2
let outHeight = half ? (box.3 + 1) / 2 : box.3

let keys = Array("abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789#$%&*+=?@")
var palette: [UInt32: Character] = [:]
var frames: [[String]] = []
for f in 0..<frameCount {
    var rows: [String] = []
    for y in 0..<outHeight {
        var row = ""
        for x in 0..<outWidth {
            guard let rgb = dot(f, x, y) else { row.append("."); continue }
            if palette[rgb] == nil {
                guard palette.count < keys.count else { fatalError("too many colors") }
                palette[rgb] = keys[palette.count]
            }
            row.append(palette[rgb]!)
        }
        rows.append(row)
    }
    frames.append(rows)
}

print("// \(name): \(outWidth)x\(outHeight)\(half ? " (half)" : ""), \(frameCount) frame(s), \(palette.count) colors, source offset (\(x0 + box.0), \(y0 + box.1))")
print("static let \(name)Frames: [[String]] = [")
for rows in frames {
    print("    [")
    for row in rows { print("        \"\(row)\",") }
    print("    ],")
}
print("]")
let entries = palette.sorted { $0.value < $1.value }.map { "\"\($0.value)\": 0x\(String(format: "%06X", $0.key))" }
print("static let \(name)Palette: [Character: UInt32] = [\(entries.joined(separator: ", "))]")

// 확인용 PNG: 첫 장을 한 칸 4px로
if let preview, let rows = frames.first {
    let scale = 4
    let lookup = Dictionary(uniqueKeysWithValues: palette.map { ($0.value, $0.key) })
    let out = CGContext(data: nil, width: outWidth * scale, height: outHeight * scale, bitsPerComponent: 8, bytesPerRow: 0,
                        space: space, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
    for (y, row) in rows.enumerated() {
        for (x, key) in row.enumerated() {
            guard let rgb = lookup[key] else { continue }
            out.setFillColor(red: CGFloat(rgb >> 16 & 0xFF) / 255, green: CGFloat(rgb >> 8 & 0xFF) / 255, blue: CGFloat(rgb & 0xFF) / 255, alpha: 1)
            out.fill(CGRect(x: x * scale, y: (outHeight - 1 - y) * scale, width: scale, height: scale))
        }
    }
    let url = URL(fileURLWithPath: preview) as CFURL
    if let image = out.makeImage(), let destination = CGImageDestinationCreateWithURL(url, "public.png" as CFString, 1, nil) {
        CGImageDestinationAddImage(destination, image, nil)
        CGImageDestinationFinalize(destination)
    }
    // 스크립트로 돌릴 때 끝정리에서 CoreGraphics가 멈추는 일을 피함
    fflush(stdout)
    _exit(0)
}
