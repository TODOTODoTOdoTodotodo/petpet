import Foundation

/// This object is responsible for keeping saved bytes in macOS `UserDefaults` (the collection in `treasury.v1`,
/// the village in `village.v1`), moving an unreadable copy to the matching `.broken` key instead of deleting it.
final class UserDefaultsTreasuryArchive: TreasuryArchive {
    private let defaults: UserDefaults
    private let key: String
    private let brokenKey: String

    /// name: 키 앞부분 (`treasury` → `treasury.v1`, `treasury.broken`)
    init(defaults: UserDefaults = .standard, name: String = "treasury") {
        self.defaults = defaults
        key = "\(name).v1"
        brokenKey = "\(name).broken"
    }

    func loadData() -> Data? { defaults.data(forKey: key) }

    func save(_ data: Data) { defaults.set(data, forKey: key) }

    func setAside(_ data: Data) {
        defaults.set(data, forKey: brokenKey)
        defaults.removeObject(forKey: key)
    }
}
