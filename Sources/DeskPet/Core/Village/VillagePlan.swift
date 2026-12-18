import Foundation

/// This object is responsible for naming the two kinds of finished work bricks are counted under, which decide
/// the workshop the village builds: AI work leans to the library, hours of use (and later terminal work) to the forge.
enum VillageBranch: String, CaseIterable {
    case library
    case forge
}

/// 마을 건물 하나: 이름, 지어지는 누적 기준, 도트 그림
struct VillageBuilding: Equatable {
    let id: String
    let koreanName: String
    let englishName: String
    /// 처음부터 모은 누적량이 이만큼 넘으면 지어짐 (자원은 쓰지 않음)
    let needs: [VillageResource: Int]
    /// 번갈아 그리는 도트 그림 (한 장이면 멈춘 그림)
    let frames: [[String]]
    let palette: [Character: UInt32]
    /// 도트 한 칸의 화면 크기 (pt)
    var pixel: CGFloat = 3
    /// 한 장을 보여 주는 시간
    var frameTime: TimeInterval = 0.15
    /// 갈래 건물이면 그 갈래 (같은 단계의 다른 후보와 둘 중 하나만 지어짐)
    var branch: VillageBranch? = nil

    func name(in language: MenuLanguage) -> String {
        language == .korean ? koreanName : englishName
    }

    /// 첫 장 도트
    var rows: [String] { frames.first ?? [] }

    /// 화면에 그리는 크기
    var size: CGSize {
        CGSize(width: CGFloat(rows.first?.count ?? 0) * pixel, height: CGFloat(rows.count) * pixel)
    }

    /// 그 시각의 그림. 장마다 id가 달라 두 플랫폼 모두 그림 캐시를 그대로 씀
    func art(at time: TimeInterval) -> ItemKind {
        let index = frames.count > 1 ? Int(max(0, time) / frameTime) % frames.count : 0
        let suffix = frames.count > 1 ? ".\(index)" : ""
        return ItemKind(id: "village.\(id)\(suffix)", englishName: englishName, koreanName: koreanName,
                        rows: frames[index], palette: palette, rarity: .common, weight: 0)
    }

    static func == (lhs: VillageBuilding, rhs: VillageBuilding) -> Bool { lhs.id == rhs.id }
}

/// This object is responsible for the village's building order and the cumulative amounts each one needs
/// (campfire, tent, hut, garden, then a library or a forge) with their art, and for naming the next building after
/// the ones already built: a stage with two candidates offers the one the bricks lean toward.
enum VillagePlan {
    /// 단계마다 후보 (대부분 하나, 일터는 서고와 대장간)
    static let stages: [[VillageBuilding]] = [
        [VillageBuilding(
            id: "campfire", koreanName: "모닥불", englishName: "Campfire", needs: [:],
            frames: VillageArt.campfireFrames, palette: VillageArt.campfirePalette, pixel: 1.5)],
        [VillageBuilding(
            id: "tent", koreanName: "천막", englishName: "Tent", needs: [.wood: 4],
            frames: [["............", ".....k......", "....kck.....", "...kcwck....", "...kcwck....", "..kccwcck...",
                   "..kccdcck...", ".kcccdccck..", ".kccddccck..", "kcccddcccck.", "kkkkkkkkkkk.", "............"]],
            palette: ["k": 0x5A4632, "c": 0xE8D7B0, "w": 0xFFF6DE, "d": 0x7A5C3E])],
        [VillageBuilding(
            id: "hut", koreanName: "오두막", englishName: "Hut", needs: [.wood: 12, .brick: 8],
            frames: VillageArt.cottageFrames, palette: VillageArt.cottagePalette, pixel: 1)],
        [VillageBuilding(
            id: "garden", koreanName: "꽃밭", englishName: "Garden", needs: [.wood: 24, .flower: 10, .decor: 5],
            frames: [["............", ".y...p...y..", "yoy.pop.yoy.", ".y...p...y..", ".g.g.g.g.g..", "gggggggggggg",
                   "kkkkkkkkkkkk", "............"]],
            palette: ["y": 0xFFE066, "o": 0xF08A24, "p": 0xF27BA5, "g": 0x4E9A3A, "k": 0x6B4A2E])],
        [VillageBuilding(
            id: "library", koreanName: "서고", englishName: "Library", needs: workshopNeeds,
            frames: VillageArt.libraryFrames, palette: VillageArt.libraryPalette, pixel: 1, branch: .library),
         VillageBuilding(
            id: "forge", koreanName: "대장간", englishName: "Forge", needs: workshopNeeds,
            frames: VillageArt.forgeFrames, palette: VillageArt.forgePalette, pixel: 1, branch: .forge)],
    ]

    /// 일터 (4단계) 누적 기준
    static let workshopNeeds: [VillageResource: Int] = [.wood: 50, .brick: 60]

    /// 모든 후보 건물 (순서대로)
    static var buildings: [VillageBuilding] { stages.flatMap { $0 } }

    /// 아직 안 지은 첫 단계의 후보 가운데 그 갈래 쪽 (갈래가 없는 단계면 그 건물, 다 지었으면 nil)
    static func next(after built: [String], leaning: VillageBranch = .library) -> VillageBuilding? {
        guard let stage = stages.first(where: { !$0.contains { built.contains($0.id) } }) else { return nil }
        return stage.first { $0.branch == leaning } ?? stage.first
    }
}
