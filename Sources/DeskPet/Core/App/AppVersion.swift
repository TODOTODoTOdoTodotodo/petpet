import Foundation

/// This object is responsible for DeskPet's own version — the one number both platforms show and compare with
/// published releases (the macOS Info.plist takes it from here when packaging) — and for ordering version
/// strings like `1.3`, `v1.10` or `1.3.1` by their numbers.
enum AppVersion {
    /// 지금 판 번호. 릴리스 준비 때 이 값만 올림 (`scripts/package_app.sh`가 읽음)
    static let current = "1.3"

    /// candidate가 base보다 새 판인지. 숫자로 읽을 수 없으면 false
    static func isNewer(_ candidate: String, than base: String) -> Bool {
        guard let new = numbers(candidate), let old = numbers(base) else { return false }
        for index in 0..<max(new.count, old.count) {
            let (a, b) = (index < new.count ? new[index] : 0, index < old.count ? old[index] : 0)
            if a != b { return a > b }
        }
        return false
    }

    /// 앞의 v를 뗀 판 번호 ("v1.4" → "1.4"). 숫자·점 말고 다른 글자가 있으면 nil
    static func normalized(_ text: String) -> String? {
        var trimmed = text.trimmingCharacters(in: .whitespaces)
        if trimmed.first == "v" || trimmed.first == "V" { trimmed.removeFirst() }
        return numbers(trimmed) == nil ? nil : trimmed
    }

    private static func numbers(_ text: String) -> [Int]? {
        let trimmed = text.hasPrefix("v") || text.hasPrefix("V") ? String(text.dropFirst()) : text
        let parts = trimmed.split(separator: ".", omittingEmptySubsequences: false)
        guard !parts.isEmpty, parts.count <= 4 else { return nil }
        let values = parts.compactMap { part in part.allSatisfy(\.isASCII) ? Int(part) : nil }
        return values.count == parts.count && values.allSatisfy { $0 >= 0 } ? values : nil
    }
}
