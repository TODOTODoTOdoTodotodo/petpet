import Foundation

/// 한 무대에 그릴 펫 하나의 모습 (전역 좌표)
struct PetDrawing<Frame> {
    let id: String
    let frame: SpriteFrame<Frame>
    /// 스프라이트 칸의 전역 좌표 사각형
    let rect: CGRect
    /// 있으면 숨쉬듯 세로로 들썩이는 위상
    let breathPhase: Double?
    let speech: Speech?
    /// 스킬 도약 꼬리 입자 스타일
    let trail: SkillStyle?
    /// 발 위치와 몸 높이 (입자 위치용)
    let foot: CGPoint
    let bodyHeight: CGFloat
    /// 말풍선 꼬리가 가리킬 머리 위 지점
    let speechAnchor: CGPoint
    /// 불투명도 (모니터 건너가기)
    var alpha: CGFloat = 1
    /// rect 안에서 위아래를 뒤집어 그림 (거꾸로 빼꼼)
    var upsideDown = false
    /// 이 높이(전역 y)보다 위는 그리지 않음
    var hiddenAbove: CGFloat?
    /// 쓰고 있는 모자와 자리
    var hat: (kind: HatKind, frame: HatFrame)?
    /// 앞손에 든 물건과 자리 (Lv.4)
    var held: (kind: ItemKind, rect: CGRect)?
    /// 몸을 돌려 그리는 각도 (공중제비)
    var rotation: CGFloat = 0
    /// 걸을 때 반짝 발자국 (Lv.5)
    var sparkles = false
    /// 발자국 색 단계 (0 기본, 1 분홍, 2 금색)
    var sparkleTier = 0

    /// rect 중 그려지는 아래쪽 비율 (0이면 다 가려짐)
    var shownShare: CGFloat {
        guard let hiddenAbove else { return 1 }
        return min(max((hiddenAbove - rect.minY) / rect.height, 0), 1)
    }
}

/// 한 무대에 그릴 레이드 몬스터 (전역 좌표)
struct BossDrawing<Frame> {
    let frame: SpriteFrame<Frame>
    /// 스프라이트 칸의 전역 좌표 사각형 (떨림·쿵 높이 포함)
    let rect: CGRect
    let alpha: CGFloat
    /// 머리 위 두 줄 체력바
    let health: HealthBarDrawing
}

/// 두 줄 체력바: 어두운 바탕 위에 따라 줄어드는 흰 띠, 그 위에 바로 줄어드는 빨간 바
struct HealthBarDrawing: Equatable {
    /// 바 전체 사각형 (전역 좌표)
    let rect: CGRect
    /// 빨간 바·흰 띠 비율 (0~1)
    let health: CGFloat
    let trailing: CGFloat
    let alpha: CGFloat

    /// 바탕·흰 띠·빨간 바 색 (0xRRGGBB)
    static let backColor: UInt32 = 0x2A1E24
    static let trailColor: UInt32 = 0xFFFFFF
    static let healthColor: UInt32 = 0xE0383A
    /// 바 높이, 몸 위 간격, 가장 짧은 폭 (pt)
    static let height: CGFloat = 8
    static let gap: CGFloat = 12
    static let minimumWidth: CGFloat = 120
    /// 바탕 테두리 두께 (안쪽 바가 이만큼 들어감)
    static let inset: CGFloat = 1.5

    /// 안쪽 바 하나의 사각형 (fraction만큼 왼쪽부터)
    func fill(_ fraction: CGFloat) -> CGRect {
        let inner = rect.insetBy(dx: Self.inset, dy: Self.inset)
        return CGRect(x: inner.minX, y: inner.minY, width: inner.width * min(max(fraction, 0), 1), height: inner.height)
    }
}

/// 한 무대에 그릴 무기 하나 (전역 좌표)
struct ProjectileDrawing {
    let id: String
    let kind: ProjectileKind
    let center: CGPoint
    let rotation: CGFloat
    /// 도트 한 칸 크기
    let scale: CGFloat
    /// 닿은 뒤 반짝임 진행 (0~1). 날아가는 중이면 nil
    let burst: Double?
    /// 포인터를 빗나갔는지 (반짝임 대신 먼지)
    let missed: Bool

    init(_ projectile: Projectile) {
        missed = projectile.missed
        id = projectile.id
        kind = projectile.kind
        center = projectile.position
        rotation = projectile.rotation
        scale = projectile.scale
        burst = projectile.burstProgress
    }
}

/// 한 무대에 그릴 물건 하나 (전역 좌표)
struct ItemDrawing {
    let id: String
    let kind: ItemKind
    /// 그림 사각형
    let rect: CGRect
    let alpha: CGFloat
    /// 드문 물건의 반짝임, 또는 클릭했을 때의 반짝임 세기 (0이면 없음)
    let sparkle: CGFloat
    /// 드문 물건이 메뉴바로 날아가며 반짝임 꼬리를 남기는지
    let trail: Bool
    /// 펫 뒤에 그리는지 (마을 건물)
    var behind = false

    init(_ item: DroppedItem, clock: TimeInterval) {
        id = item.id
        kind = item.kind
        rect = item.rect
        alpha = item.isBlinkedOut ? 0.15 : CGFloat(1 - 0.4 * (item.flightProgress ?? 0))
        let flash = CGFloat(item.flashLeft / DroppedItem.flashTime)
        let rare = item.kind.rarity == .rare && item.flightProgress == nil ? CGFloat(0.35 + 0.35 * sin(clock * 5)) : 0
        sparkle = max(flash, rare)
        trail = item.kind.rarity == .rare && item.isFlying
    }

    /// 마을 건물, 펫이 머리에 인 자원처럼 반짝이지 않는 그림. behind: 펫 뒤에 그림
    init(id: String, kind: ItemKind, rect: CGRect, behind: Bool = false) {
        self.behind = behind
        self.id = id
        self.kind = kind
        self.rect = rect
        alpha = 1
        sparkle = 0
        trail = false
    }

    /// 구겨 던진 알림 뭉치
    init(_ note: CrumpledNotice) {
        id = note.id
        kind = .crumpledNotice
        rect = note.rect
        alpha = 1
        sparkle = 0
        trail = false
    }
}
