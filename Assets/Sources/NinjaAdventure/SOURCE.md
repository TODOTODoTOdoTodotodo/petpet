# Ninja Adventure (Pixel-boy & AAA)

- 출처: https://pixel-boy.itch.io/ninja-adventure-asset-pack (2026-11-18 사용자가 직접 내려받음, `Ninja Adventure - Asset Pack.zip` 89 MB)
- 라이선스: **CC0 1.0**. 제작자 itch.io 페이지와 팩 안의 `LICENSE.txt`(CC0 전문, 여기 그대로 복사)·`README.md` 모두 CC0, 출처 표시는 "필요 없지만 고마움"
- 출처 표시: "Ninja Adventure" by Pixel-boy and AAA — https://pixel-boy.itch.io/ninja-adventure-asset-pack
- 여기에는 DeskPet이 쓰는 캐릭터의 동작 PNG만 둠. 시트는 열 = 방향(아래·위·왼쪽·오른쪽), 줄 = 프레임
  - NinjaGreen: 새 애니메이션 세트(`CharacterAnimated`, 32x32 칸에 16px 캐릭터, 오르기·공격 포함)
  - Skeleton·Samurai·Princess·Knight: 기본 세트(`Character/*/SeparateAnim`, 16x16 칸)
  - DemonCyclop (2026-11-30, 레이드 몬스터): `Actor/Boss/DemonCyclop`의 `Idle.png`(5)·`Walk.png`(6)·`Hit.png`(3), 50x50 칸 가로 줄. 정면 그림이라 방향 반전 없이 씀. 스킨은 `Assets/Bosses/DemonCyclop.import.json`으로 `Assets/Bosses/DemonCyclop`에 만듦(맞음 동작은 `swing_attack` 칸). 같은 팩 zip(사용자가 2026-11-18 받은 것)에서 꺼냄
  - GiantFrog, GiantSpirit, GiantFlam (2026-12-02, 레이드 몬스터 추가): 같은 zip의 `Actor/Boss`에서 꺼냄
    - GiantFrog: 팩의 `GiantFrog2`(빨간 개구리) `Idle.png`(5), `Jump.png`(6, 걷기로 씀), `Hit.png`(3), 40x40 칸
    - GiantSpirit, GiantFlam: `Idle.png`(5, 걷기에도 씀), `Hit.png`(3), 50x50 칸에서 [1, 1, 48, 48]만 씀
    - 모두 정면 그림. 스킨은 `Assets/Bosses/<이름>.import.json`으로 `Assets/Bosses/<이름>`에 만듦
- 위에서 내려다보는 그림이라 왼쪽을 보는 열만 쓰고 2배로 키움. 오르기·매달리기는 뒷모습 열. 스킨은 `Assets/Rigs/<이름>.import.json`으로 `SpriteForge import`가 만듦
