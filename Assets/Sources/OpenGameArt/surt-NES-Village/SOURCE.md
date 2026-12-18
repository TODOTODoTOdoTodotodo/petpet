# Simple NES-like Village Tiles (surt)

- 출처: https://opengameart.org/content/simple-nes-like-village-tiles (2026-12-14 내려받음, `village.png` 29,802 B, 1024x1024)
- 라이선스: **CC0 1.0** (OpenGameArt 페이지의 License(s) 표기)
- 출처 표시: "Simple NES-like Village Tiles" by surt, https://opengameart.org/users/surt (CC0라 의무는 아님)
- 쓰는 곳: 마을 오두막. 시트 아래 예시 장면의 초가집(원본 좌표 40,816부터 144x96)을 파란 배경과 옆 덤불, 다리를 빼고 옮겨 `VillageArt.swift`의 `cottageFrames`에 넣음
  - `swift scripts/dots_from_png.swift village.png 36 816 154 96 --clear 699EFC --erase 36,893,12,19 --erase 176,890,14,22 --trim --name cottage`
- 마을 일터(2026-12-18): 빨간 지붕 집 두 채를 `--half`로 절반 크기로 옮겨 `forgeFrames`(굴뚝과 연기, 칼 간판, 계단과 나무를 뺌)와 `libraryFrames`(풍향계, 오른쪽 간판과 풀을 뺌)에 넣음. 명령은 `VillageArt.swift` 머리 주석
- 교회는 쓰지 않음 (종교 상징)
