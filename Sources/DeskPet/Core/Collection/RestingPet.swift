import Foundation

/// This object is responsible for describing one pet that is away from the desktop but kept in the collection:
/// who it is, the character it last wore, how grown it is and since when it has been resting.
struct RestingPet: Equatable {
    let keeperID: String
    /// 마지막으로 입은 캐릭터 (기록에 없으면 nil)
    let look: String?
    let name: String?
    let hearts: Int
    /// 쉬러 간 날 (yyyy-MM-dd)
    let since: String

    var level: Int { Treasury.level(forHearts: hearts) }

    /// 최근에 쉬러 간 날부터, 같은 날이면 ❤️가 많은 순
    static func listOrder(_ one: RestingPet, _ other: RestingPet) -> Bool {
        if one.since != other.since { return one.since > other.since }
        if one.hearts != other.hearts { return one.hearts > other.hearts }
        return one.keeperID < other.keeperID
    }
}
