# Doggy README 다이어그램

README에 표시하는 SVG와 수정용 HTML을 함께 관리합니다. HTML은 브라우저에서 직접 열 수 있고, 작은 화면에서는 그림 영역만 가로로 스크롤됩니다.

| 파일 | 유형 | 내용 |
| --- | --- | --- |
| `architecture.html` / `.svg` | Architecture | 기기·API·공간 DB·외부 연동의 개요 |
| `walk-marking.html` / `.svg` | Steps | 산책 기록 → 후보 선별 → 보호자 확인 → 흔적 표시 |
| `household-sharing.html` / `.svg` | Steps | 가족 초대 → 가입 신청 → 승인 → 함께 관리 |

모든 그림은 `960 × 600`이며, 현재 구현을 기준으로 새로 구성했습니다. 이전 README의 테이블별 ER 필드와 Controller–Service–Repository 반복 연결은 생략하고, 핵심 구조와 사용자 흐름에 집중했습니다. 구조도는 주요 구성 요소의 개요를 보여주고, 나머지 두 그림은 앱에서 사용하는 흐름을 설명합니다.

## 스타일

[diagram-design](https://github.com/cathrynlavery/diagram-design)의 편집형 HTML/SVG 가이드와 검사·내보내기 도구를 적용했습니다. Doggy 앱의 `frontend/lib/main.dart`에 있는 초록색 `#4CAF50`을 기준으로 하고, 작은 글자의 대비를 위해 강조색은 더 짙은 `#2E7D32`를 사용합니다.

| 역할 | 값 |
| --- | --- |
| 배경 | `#F6F9F2` |
| 본문 | `#1B261C` |
| 보조 글자·화살표 | `#52634F` |
| 강조 | `#2E7D32` |
| 강조 배경 | `#E9F4E7` |

HTML은 Geist·Instrument Serif와 한글용 Noto Sans/Serif KR을 Google Fonts에서 불러옵니다. 앱의 NanumSquareRound와 동일한 글꼴을 재현한 것은 아닙니다. README용 SVG는 외부 폰트 요청 없이 표시되도록 내보냈으므로, 보는 기기의 한글·산세리프 대체 글꼴에 따라 모양이 조금 달라질 수 있습니다. 글꼴 이름이 아니라 텍스트가 접근성 이름과 설명에도 남아 있습니다.

## 수정·내보내기

HTML이 원본입니다. 내용을 수정한 뒤 diagram-design 저장소의 `skills/diagram-design` 경로를 기준으로 검사하고 SVG를 다시 내보냅니다. 도구를 앱 의존성에 추가할 필요는 없습니다.

```sh
python3 /path/to/diagram-design/skills/diagram-design/scripts/self_check.py docs/diagrams/architecture.html
python3 /path/to/diagram-design/skills/diagram-design/scripts/verify_geometry.py docs/diagrams/architecture.html
python3 /path/to/diagram-design/skills/diagram-design/scripts/export_svg.py docs/diagrams/architecture.html docs/diagrams/architecture.svg --system-fonts
```

나머지 두 그림도 같은 방식으로 갱신합니다. 브라우저에서 텍스트 잘림·화살표·작은 화면의 가로 스크롤을 함께 확인합니다.

출처와 라이선스는 [THIRD-PARTY-LICENSES.txt](THIRD-PARTY-LICENSES.txt)에 보관합니다. 다이어그램은 앱 실행 코드나 서버 배포 설정에 영향을 주지 않습니다.
