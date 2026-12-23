# DeskPet 👾

macOS·Windows 화면 위에 사는 도트 펫.
열어 둔 창 위를 걷고, 오르고, 뛰어내림. 마우스 포인터를 쫓아오고, 물건을 주워 모음.

<!-- 스크린샷·짧은 GIF 자리: 창 위를 걷는 펫, 창 흔들기, 펫 탑, 물건 줍기 -->

## 한눈에 보기

- **창이 곧 지형**
  - 지금 보이는 창의 윗변을 발판, 옆변을 벽으로 씀.
  - 창을 옮기면 펫도 같이 이동함. 창을 닫으면 펫이 떨어짐.
- **포인터를 아는 펫**
  - 메뉴 ▸ 따라갈 곳 ▸ 마우스 포인터로 바꾸면 포인터를 쫓아옴.
  - 닿지 않는 높이면 포인터 자리를 겨냥해 돌멩이·불꽃 등을 던짐. 가끔 빗나가면 😅.
- **창 흔들기**
  - 펫이 올라탄 창을 좌우로 흔들면 펫이 튕겨 나감. 착지 후 잠시 어지러움 💫.
- **펫끼리 놀기**
  - 인사, 티격태격, 펫 탑(최대 4층), 줄 서기 기차놀이.
- **줍고 모으고 키우기**
  - 일하는 동안 가끔 떨어지는 물건, 그것을 줍는 펫.
  - 도감, 모자 8종, 펫마다 쌓이는 친밀도(❤️ Lv.1~6).
- **캐릭터 19종**
  - 펫마다 다른 캐릭터 선택 가능, 최대 10마리.
- **내용은 보지 않음**
  - 키 입력은 횟수만, 창은 위치·크기만 사용.
  - 네트워크는 새 버전 확인(GitHub, 끌 수 있음)만.

## 설치

### macOS

**필요 환경**

- macOS 13 이상
- Apple Silicon Mac (M1 이후). Intel Mac 미지원.

**터미널 한 줄 설치 (추천)**

```bash
curl -fsSL https://raw.githubusercontent.com/TODOTODoTOdoTodotodo/petpet/main/install.sh | bash
```

- 최신 버전을 내려받아 `응용 프로그램` 폴더에 설치 후 바로 실행
- 관리자 암호 불필요. `/Applications`에 쓸 수 없으면 `~/Applications`에 설치
- 같은 줄을 다시 실행하면 최신 버전으로 업데이트
- 스크립트 내용: [`install.sh`](install.sh)

**DMG로 설치**

1. Releases에서 `DeskPet.dmg` 내려받기
2. DMG를 열고 `DeskPet.app`을 `응용 프로그램` 폴더로 끌기
3. 실행 후 메뉴바의 👾 아이콘 확인

**DMG로 설치했는데 처음 실행이 막히는 경우**

Apple 공증을 거치지 않은 앱이라, 브라우저로 받은 경우 처음 한 번 실행이 막힘. 터미널 한 줄 설치는 해당 없음.

1. `DeskPet.app` 한 번 실행 (차단 안내 표시)
2. 시스템 설정 ▸ 개인정보 보호 및 보안
3. 아래쪽 "DeskPet이(가) 차단되었습니다" 옆 **그래도 열기**
4. 다시 실행 후 **열기**

### Windows

**필요 환경**

- Windows 10·11, 64비트 (x64)

**PowerShell 한 줄 설치**

```powershell
irm https://github.com/TODOTODoTOdoTodotodo/petpet/releases/latest/download/install.ps1 | iex
```

- `%LOCALAPPDATA%\Programs\DeskPet`에 설치, 시작 메뉴 바로 가기 추가 후 바로 실행
- 관리자 권한 불필요
- 같은 줄을 다시 실행하면 최신 버전으로 업데이트
- 스크립트 내용: [`install.ps1`](install.ps1)
- 또는 Releases의 `DeskPet-windows.zip`을 풀고 `DeskPet.exe` 실행. 서명 없는 앱이라 브라우저로 받은 경우 SmartScreen 경고 가능 (추가 정보 ▸ 실행)

**macOS와 다른 점**

- 메뉴는 작업 표시줄 알림 영역의 펫 아이콘
- 일정 말풍선 미지원

## 사용법

| 동작 | 결과 |
|---|---|
| 펫 클릭 | ❤️ 하고 깡충 (연달아 3번이면 💢 하고 도망) |
| 펫 끌기 | 집어 옮기기. 놓을 때 손을 휘두르면 던지기 |
| 펫 우클릭 | 캐릭터 바꾸기, 모자, 손에 들 물건, 이름, 쉬러 보내기 |
| 떨어진 물건 클릭 | 가까운 펫이 바로 주우러 감 |
| 메뉴바 👾 | 펫 추가, 쉬는 펫 다시 부르기, 기능 켜고 끄기, 도감, 언어 |

## 기능

### 움직임

- 창 위 걷기, 창 옆면 오르기, 창 끝에서 뛰어내리기
- 앞 창에 가려진 곳은 발판에서 제외
- 여러 모니터 지원. 옆 모니터로 걸어서 이동
- 창을 바꾸면 그 창으로 캐릭터별 스킬 도약(장대높이뛰기, 불꽃 로켓, 칼 도약 등)
- 최대화한 창에서는 윗변 뒤에 숨어 거꾸로 빼꼼
- 창 아랫면에 거꾸로 붙어 다니기
- 펫끼리 겹치지 않음. 길이 막히면 뛰어넘기, 결투, 돌아서기 중 하나
- 앱을 켜면 펫들이 한 마리씩 지금 보는 창 위로 내려와 👋

### 반응

- 입력이 3분 없으면 졸다가 잠듦(Zzz). 입력이 생기면 깜짝 깸
- 빠르게 타이핑하면 펫이 따라 두드림. 아주 빠르면 🔥
- 통화 중(마이크 사용 중)이면 조용히
- 창을 바꾸면 돌아보고, 앱 종류(메신저·메일·영상·개발 도구)에 맞게 한마디

### 놀이

- **펫 탑**: 펫이 다른 펫 머리 위로 올라탐. 최대 4층
- **기차놀이**: 한가한 펫들이 줄줄이 따라 걷기 🚂
- **티격태격**: 마주친 펫끼리 가벼운 대결 ✌️
- **포인터 장난**: 멈춘 포인터를 펫이 들고 달아나, 손대지 않는 동안 계속 들고 다님. 마우스를 움직이거나 키를 누르면 바로 돌려줌. 기본 꺼짐

### 줍기와 도감

- 사용 중 6~18분마다 창 위나 바닥에 물건 하나
- 가장 가까운 펫이 주워 ✨. 드문 물건이면 🌟
- 물건 12종: 흔한 물건 6, 드문 물건 4, 계절 물건 2(12~2월 눈송이, 3~4월 벚꽃)
- 3분 안에 아무도 줍지 않으면 사라짐
- 메뉴 **도감**에서 모은 개수와 처음 찾은 날 확인

### 모자

- 모은 개수로 얻는 모자 8종 (예: 도토리 5개 → 도토리 모자, 별 조각 1개 → 별 모자)
- 얻는 순간 주운 펫이 🎩 하고 바로 씀
- 펫 우클릭 ▸ 모자로 바꾸기. 캐릭터를 바꿔도 유지
- 걷기·점프·잠 자세마다 머리 위치를 따라 모자도 움직임

### 친밀도

펫마다 ❤️가 쌓임. 줄어들지 않음.

| 쌓이는 일 | ❤️ | 하루 최대 |
|---|---|---|
| 30분 함께 있기 (사용 중) | +1 | 16 |
| 쓰다듬기 | +1 | 10 |
| 앱 켤 때 인사 | +1 | 1 |
| 물건 줍기 | +2 | 제한 없음 |
| 활약 (결투 승리, 기관차 도착, 탑 3층, 포인터 장난) | +1 | 5 |

| 레벨 | 필요한 ❤️ | 새로 생기는 것 |
|---|---|---|
| Lv.2 | 10 | 제자리 한 바퀴 ♪ |
| Lv.3 | 30 | 점프 중 공중제비 |
| Lv.4 | 60 | 모은 물건 하나를 손에 들기 |
| Lv.5 | 100 | 반짝 발자국 (❤️ 300 분홍, 500 금색) |
| Lv.6 | 150 | 이름 짓기 (쓰다듬으면 `❤️ 이름`) |

### 마을

주 모니터 바닥 구석에 펫들의 작은 마을이 자람. 모닥불에서 시작해 천막, 오두막, 꽃밭, 일터.

| 자원 | 생기는 때 | 하루 최대 |
|---|---|---|
| 🪵 목재 | 30분 함께 있기 (사용 중) | 16 |
| 🧱 벽돌 | AI 작업 끝남 (일주일 동안 없으면 사용 1시간마다) | 20 |
| 🪨 돌 | 레이드 승리 | 9 |
| 🎀 장식 | 메뉴 ▸ 마을에서 남는 물건 맡기기 (도감 수량은 그대로) | 5 |
| 🌼 꽃 | 5분 넘게 쉬고 돌아오기 | 6 |

- 자원이 생기면 펫이 머리에 이고 마을로 나름. 자원과 건물은 줄지 않음.
- 마을은 그림이라 클릭을 받지 않음. 다음 건물, 모은 양, 얻는 법은 메뉴 ▸ 마을에서 봄.
- 펫이 하루 몇 번 `오두막까지 🧱1` 하고 혼잣말. 통화 중, 레이드 중, 빠르게 타이핑할 때는 조용함.
- 모자마다 맡는 말이 있음 (왕관은 다음 건물, 사탕 핀은 벽돌 등).
- 건물이 완성되면 펫들이 모여 춤춤. 자리를 비우면 오두막, 천막, 모닥불 곁에서 잠.
- 일터는 벽돌이 어디서 왔는지에 따라 서고(AI 작업)나 대장간(사용 시간)이 됨. 펫이 가끔 일하러 감.
- 마을에 맡긴 물건은 도감에 `(맡김 3)`으로 보임.

### 일정 말풍선

- 캘린더 일정 10분 전과 시작 시각, 미리 알림 마감 시각에 말풍선
- 펫을 클릭할 때까지 유지
- 일정이 여러 개면 다른 캐릭터의 전령 펫이 내려와 하나씩 맡음
- 메뉴에서 끄기, 일정 제목 숨기기(화면 공유용)

## 메뉴

| 메뉴 | 내용 | 기본값 |
|---|---|---|
| 따라갈 곳 | 보는 창 / 마우스 포인터 / 없음(알아서 놀기) | 보는 창 |
| 스킬 도약 | 창을 바꾸면 그 창으로 도약 | 켬 |
| 모니터 따라가기 | 보는 모니터로 펫이 건너옴 | 켬 |
| 통화 중 조용히 | 마이크 사용 중이면 조용히 | 켬 |
| Claude 사용량만큼 지침 | 사용량이 많을수록 펫이 지침 (아래 참고) | 켬 |
| AI 작업 알림 | AI 도구가 끝나거나 확인을 기다리면 앱 아이콘 말풍선 (아래 참고) | 켬 |
| Dock 아이콘 찾아가기 | 작업이 끝난 앱의 Dock 아이콘 위로 걸어가 두드림 (손쉬운 사용 권한) | 끔 |
| 타이핑 반응 | 빠르게 치면 따라 두드리기 | 켬 |
| 포인터 장난 | 펫이 포인터를 들고 달아나, 손대지 않는 동안 계속 들고 다님 | 끔 |
| 던지기 정확도 | 늘 명중 / 자주 명중 / 가끔 명중 / 엉망 (캐릭터마다 조금씩 다름) | 자주 명중 |
| 휴식 알림 | 50분 연속 사용 시 기지개 🙆 | 끔 |
| 컴퓨터 상태 ▸ 메뉴 막대에서 달리기 | 👾 대신 첫 번째 펫이 달림. CPU를 많이 쓸수록 빨라짐 (윈도우는 트레이 아이콘) | 끔 |
| 컴퓨터 상태 ▸ CPU와 메모리 수치 보기 | 메뉴 막대와 메뉴 맨 위에 사용률 (윈도우는 트레이 아이콘 설명과 메뉴) | 끔 |
| 마을 ▸ 남는 물건 맡기기 | 같은 물건 두 번째부터 마을 장식으로 | — |
| 마을 ▸ 마을 숨기기, 오른쪽 구석에 두기 | 숨겨도 자원은 쌓임 | 끔 |
| 마을 ▸ 마을 수다 | 펫의 혼잣말과 "오늘 벽돌 끝" | 켬 |
| 레이드 ▸ 몬스터 소환 | 무작위 모니터에 큰 몬스터(4종 중 하나)가 나타나 펫들이 함께 토벌 (머리 위 체력바, 90초 뒤 떠남) | — |
| 레이드 ▸ 클릭으로 거들기 | 몬스터를 눌러 피해 (켜면 그동안 몬스터 뒤의 창은 누를 수 없음) | 끔 |
| 레이드 ▸ 일정 알림 때 몬스터 | 일정 10분 전 알림 때 몬스터 등장 (맥만) | 끔 |
| 펫 크기 | 1.0x / 1.5x / 2.0x / 2.5x | 1.5x |
| 불투명도 | 100% / 75% / 50% | 100% |
| 일정 말풍선 | 캘린더·미리 알림 말풍선 | 켬 |
| 일정 제목 숨김 | 말풍선에 시각만 표시 | 끔 |
| 오래 둔 알림 던지기 | 30분 확인하지 않은 알림을 펫이 구겨 바닥 끝에 쌓음, 누르면 다시 알림 | 켬 |
| 업데이트 확인… | 새 버전이 있으면 내려받기 페이지 안내, 없으면 "최신 버전입니다!"와 지금 버전 | — |
| 실행 시 업데이트 확인 | 켤 때마다 새 버전 확인, 새 버전이 있을 때만 알림 | 켬 |
| 언어 · Language | 한국어 / English | 맥 언어 |

## 권한과 개인정보

| 항목 | 쓰는 것 | 권한 |
|---|---|---|
| 창 목록 | 창 위치·크기·앱 이름 (창 제목·내용은 읽지 않음) | 불필요 |
| 키보드 | 누른 횟수만 (어떤 키인지 모름) | 불필요 |
| 마이크 | 사용 중인지 여부만 (소리는 읽지 않음) | 불필요 |
| 컴퓨터 상태 | 컴퓨터 전체의 CPU와 메모리 사용량 (켰을 때만, 앱별 사용량은 보지 않음) | 불필요 |
| 포인터 | 위치. 포인터 장난을 켰을 때만 옮김 | 불필요 |
| 캘린더·미리 알림 | 일정 시각과 제목 (일정 말풍선을 켰을 때만) | 처음 한 번 요청 |
| AI 작업 알림 | 신호 종류와 보낸 프로세스 번호, 그 프로세스를 품은 앱의 아이콘 (대화 내용은 받지 않음) | 불필요 |
| Dock 아이콘 자리 | Dock 항목의 이름·위치·크기 (Dock 아이콘 찾아가기를 켰을 때만) | 손쉬운 사용, 켤 때 요청 |
| 업데이트 확인 | GitHub에 최신 릴리스 번호만 물음 (계정·기기 정보 없음, 실행 시 확인은 끌 수 있음) | 불필요 |

- 네트워크는 업데이트 확인 한 가지. 그 밖에 외부 서버로 보내는 데이터 없음
- 저장 위치
  - 설정·도감: 이 맥 안 (`com.deskpet.companion`)
  - 기록: `~/Library/Logs/DeskPet/pet_debug.log` (행동 변화만, 일정 제목·키 내용 없음)

## Claude 사용량 연동 (선택)

Claude Code 사용량이 많을수록 펫이 느려지고, 지치면 누워 쉼.
사용량이 초기화되면 ⚡ 하고 일어남.

- Claude Code 상태줄 스크립트가 남긴 파일만 읽음
- Claude 계정 정보·네트워크는 사용하지 않음
- Pro·Max 구독에서 Claude Code가 사용량 한도 값을 줄 때만 동작

Claude Code 상태줄 스크립트에 아래 줄 추가 (`jq` 필요).

```bash
pet_dir="$HOME/Library/Application Support/DeskPet"
mkdir -p "$pet_dir" && echo "$input" | jq -c '{five_hour: .rate_limits.five_hour, seven_day: .rate_limits.seven_day}' > "$pet_dir/claude-usage.json.tmp" && mv -f "$pet_dir/claude-usage.json.tmp" "$pet_dir/claude-usage.json"
```

Windows에서 Git Bash로 도는 상태줄이면 첫 줄만 `pet_dir="$APPDATA/DeskPet"`로 바꿈.

`$input`은 상태줄 스크립트가 받은 JSON 전체. 상태줄 설정 방법은 [Claude Code 문서](https://code.claude.com/docs/en/statusline.md) 참고.

## AI 작업 알림 (선택)

AI 코딩 도구가 일을 끝내거나 확인을 기다리면 펫이 말풍선으로 알림.
말풍선에 그 세션이 도는 앱(Claude, 터미널, VS Code 등)의 아이콘 표시.

| 신호 | 펫 |
|---|---|
| 끝남 | 앱 아이콘 ✅. 그 앱의 Dock 아이콘 위로 걸어가 두드림(켰을 때), 아니면 그 앱 창 위로 도약, 창이 없으면 제자리 깡충 |
| 확인 기다림 (권한 요청 등) | 앱 아이콘 ✋. 펫 클릭, 그 앱으로 이동, 다시 일을 맡기면 닫힘 |
| 한도 도달 | 앱 아이콘 💤 |

- 아이콘 말풍선을 든 펫을 누르면 그 앱이 앞으로 옴
- Dock 아이콘 찾아가기: 메뉴에서 켜면 손쉬운 사용 허용 창이 뜸. 시스템 설정 ▸ 개인정보 보호 및 보안 ▸ 손쉬운 사용에서 DeskPet 허용. 허용 전·Dock이 옆에 있거나 숨김이면 창 도약으로 대신함

- 도구의 훅이 `~/.deskpet/signals/`에 남긴 작은 파일만 읽음. 읽은 파일은 바로 지움
- 파일 내용은 신호 종류·도구 이름·프로세스 번호뿐. 대화·경로·메시지 없음
- 앱 아이콘은 이 맥에 설치된 앱에서 가져옴. 네트워크 없음
- Claude Code 데스크톱 앱과 터미널 모두 동작

Claude Code: `~/.claude/settings.json`에 아래 `hooks` 추가 (이미 `hooks`가 있으면 그 안에 세 항목만).

```json
{
  "hooks": {
    "UserPromptSubmit": [{ "hooks": [{ "type": "command", "command": "mkdir -p ~/.deskpet/signals && printf '{\"kind\":\"working\",\"source\":\"claude\",\"pid\":%s}' $PPID > ~/.deskpet/signals/$$.tmp && mv ~/.deskpet/signals/$$.tmp ~/.deskpet/signals/$$.json" }] }],
    "Stop": [{ "hooks": [{ "type": "command", "command": "mkdir -p ~/.deskpet/signals && printf '{\"kind\":\"done\",\"source\":\"claude\",\"pid\":%s}' $PPID > ~/.deskpet/signals/$$.tmp && mv ~/.deskpet/signals/$$.tmp ~/.deskpet/signals/$$.json" }] }],
    "Notification": [{ "hooks": [{ "type": "command", "command": "mkdir -p ~/.deskpet/signals && printf '{\"kind\":\"waiting\",\"source\":\"claude\",\"pid\":%s}' $PPID > ~/.deskpet/signals/$$.tmp && mv ~/.deskpet/signals/$$.tmp ~/.deskpet/signals/$$.json" }] }]
  }
}
```

윈도우 Claude Code: 훅이 Git Bash에서 돌아 `$PPID`가 윈도우 프로세스 번호가 아님. 아래처럼 bash 자신의 윈도우 번호(`/proc/$$/winpid`)를 적고, DeskPet이 파일을 가져갈 때까지 최대 0.3초 기다림 (그동안 DeskPet이 부모를 따라 터미널·VS Code 창을 찾음). DeskPet이 꺼져 있으면 0.3초 뒤 그냥 끝남.

```json
{
  "hooks": {
    "UserPromptSubmit": [{ "hooks": [{ "type": "command", "command": "mkdir -p ~/.deskpet/signals && read w < /proc/$$/winpid && f=~/.deskpet/signals/$$ && printf '{\"kind\":\"working\",\"source\":\"claude\",\"pid\":%s}' $w > $f.tmp && mv $f.tmp $f.json && for i in 1 2 3; do [ -e $f.json ] || break; sleep 0.1; done" }] }],
    "Stop": [{ "hooks": [{ "type": "command", "command": "mkdir -p ~/.deskpet/signals && read w < /proc/$$/winpid && f=~/.deskpet/signals/$$ && printf '{\"kind\":\"done\",\"source\":\"claude\",\"pid\":%s}' $w > $f.tmp && mv $f.tmp $f.json && for i in 1 2 3; do [ -e $f.json ] || break; sleep 0.1; done" }] }],
    "Notification": [{ "hooks": [{ "type": "command", "command": "mkdir -p ~/.deskpet/signals && read w < /proc/$$/winpid && f=~/.deskpet/signals/$$ && printf '{\"kind\":\"waiting\",\"source\":\"claude\",\"pid\":%s}' $w > $f.tmp && mv $f.tmp $f.json && for i in 1 2 3; do [ -e $f.json ] || break; sleep 0.1; done" }] }]
  }
}
```

- 윈도우에서는 작업 표시줄 아이콘 찾아가기 없음. 끝나면 그 앱 창 위로 도약
- 앱 아이콘은 그 창의 아이콘(작업 표시줄에 보이는 것)
- 예전 콘솔 창(conhost)에서도 동작. 탐색기까지 올라가도 창을 못 찾으면 아이콘 없이 기호만

다른 도구도 같은 파일 하나면 됨: `{"kind": "done", "source": "도구 이름", "pid": 도구 프로세스 번호}`를 `~/.deskpet/signals/이름.json`으로 저장. `kind`는 `working`, `done`, `waiting`, `limit` 중 하나.

## 바뀐 점

판별 변경 기록: [CHANGELOG.md](CHANGELOG.md)

## 아이디어 보내기

[아이디어 제안 양식](https://github.com/TODOTODoTOdoTodotodo/petpet/issues/new?template=idea.yml)으로 이슈 등록.

- 펫이 했으면 하는 행동, 새 놀이, 새 캐릭터 등 무엇이든
- 검토 결과는 그 이슈에 댓글과 라벨로 남김: 수락 · 정보 더 필요 · 나중에 · 하지 않음
- 받지 않는 제안: 키 내용·창 내용·화면을 읽어야 하는 기능, 다른 게임 캐릭터를 그대로 옮기는 그림
- 오류 제보는 [일반 이슈](https://github.com/TODOTODoTOdoTodotodo/petpet/issues/new)로

## 문제 해결

| 증상 | 확인할 것 |
|---|---|
| 앱이 열리지 않음 | 위 "DMG로 설치했는데 처음 실행이 막히는 경우", 또는 터미널 한 줄 설치 |
| 펫이 안 보임 | 메뉴바 👾 확인. 없으면 앱 다시 실행 |
| 일정 말풍선이 안 뜸 | 시스템 설정 ▸ 개인정보 보호 및 보안 ▸ 캘린더·미리 알림에서 DeskPet 허용 |
| 포인터 장난이 안 됨 | 기록에 `pointer move failed`가 있으면 손쉬운 사용 권한 필요 |
| 동작 기록 확인 | 메뉴 ▸ 디버그 로그 열기 |

## 지우기

**터미널 한 줄**

```bash
curl -fsSL https://raw.githubusercontent.com/TODOTODoTOdoTodotodo/petpet/main/install.sh | bash -s -- --uninstall
```

**직접 지우기**

1. 메뉴 ▸ DeskPet 종료
2. `응용 프로그램`에서 `DeskPet.app` 삭제

**설정·도감까지 지우기** (두 방법 공통, 터미널에서 실행)

```bash
defaults delete com.deskpet.companion; rm -rf ~/Library/Logs/DeskPet ~/Library/Application\ Support/DeskPet
```

**Windows**

```powershell
$env:DESKPET_UNINSTALL = 1; irm https://github.com/TODOTODoTOdoTodotodo/petpet/releases/latest/download/install.ps1 | iex
```

- 프로그램 폴더와 바로 가기만 삭제. 설정·도감까지 지우려면 아래 줄 추가 실행

```powershell
Remove-Item -Recurse "$env:APPDATA\DeskPet", "$env:LOCALAPPDATA\DeskPet"
```

## 직접 빌드

필요: Xcode Command Line Tools (Swift 5.9 이상)

```bash
./scripts/verify.sh        # 검사 (가상 화면에서 행동 시나리오 실행)
./scripts/package_app.sh   # DeskPet.app, DeskPet.dmg, DeskPet.zip 생성 (공개용 캐릭터만)
open DeskPet.app
```

- 새 캐릭터 만들기: `Tools/SpriteForge` (도트 부위 그림 → 모든 동작 프레임)
- 구조와 동작 규칙: `HANDOVER.md`, `Controller/DESKTOP_PET_CONTROLLER.md`

## 라이선스와 출처

- 코드: MIT License (`LICENSE`)
- 캐릭터 그림

| 캐릭터 | 출처 | 라이선스 |
|---|---|---|
| NinjaFrog, MaskDude, PinkMan, VirtualGuy | "Pixel Adventure" by Pixel Frog — https://pixelfrog-assets.itch.io/pixel-adventure-1 | CC0 1.0 (출처 함께 표시) |
| Foxy, Opossum, Froggy | "Sunny Land" by Luis Zuno (ansimuz) — https://ansimuz.itch.io/sunny-land-pixel-game-art | CC0 1.0 |
| Elf, Wizard, Lizard, Dwarf, BigDemon | "16x16 DungeonTileset II" by 0x72 — https://0x72.itch.io/dungeontileset-ii | CC0 1.0 |
| NinjaGreen, Skeleton, Samurai, Princess, Knight, 레이드 몬스터(DemonCyclop, GiantFrog, GiantSpirit, GiantFlam) | "Ninja Adventure" by Pixel-boy and AAA — https://pixel-boy.itch.io/ninja-adventure-asset-pack | CC0 1.0 |
| Nabi, Bolt | DeskPet 자체 제작 (SpriteForge) | MIT |

- 물건·모자·무기 도트: DeskPet 자체 제작 (MIT)
