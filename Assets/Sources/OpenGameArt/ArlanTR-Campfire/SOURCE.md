# Campfire pixel art animated (ArlanTR)

- 출처: https://opengameart.org/content/campfire-pixel-art-animated (2026-12-14 내려받음, `campfire-sprite-sheet.png` 963 B, 128x32)
- 라이선스: **CC0 1.0** (OpenGameArt 페이지의 License(s) 표기)
- 출처 표시: "Campfire pixel art animated" by ArlanTR, https://opengameart.org/users/arlantr (CC0라 의무는 아님)
- 쓰는 곳: 마을 모닥불. 32x32 칸 4장을 빈 테두리를 잘라 25x22로 옮겨 `Sources/DeskPet/Core/Village/VillageArt.swift`의 `campfireFrames`에 넣음
  - `swift scripts/dots_from_png.swift campfire-sprite-sheet.png 0 0 128 32 --frames 4 --trim --name campfire`
