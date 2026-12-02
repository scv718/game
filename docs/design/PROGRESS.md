# UI/UX 진행 현황

기준: design/ui-ux, docs/design/. 분석 기준 integration/v3-combat-village. 디자인 v0.2 초안, 실제 Godot 구현 완료를 의미하지 않는다.

완료: 21 / 22 (95.5%). 다음: **21 타이틀 및 설정**.

| 번호 | 화면 | 상태 | 경로 |
|---|---|---|---|
| 00 | 공통 디자인 시스템 | Git 반영 | `DESIGN_SYSTEM.md` |
| 01 | 주간 HUD | Git 반영 | `screens/01_hud_day/` |
| 02 | 야간 HUD | Git 반영 | `screens/02_hud_night/` |
| 03 | 용병 상세창 | Git 반영 | `screens/03_mercenary/` |
| 04 | 부대 편성 | Git 반영 | `screens/04_squad/` |
| 05 | 작전판 | Git 반영 | `screens/05_operations/` |
| 06 | 건설 UI | Git 반영 | `screens/06_construction/` |
| 07 | 주점 및 고용 | Git 반영 | `screens/07_tavern/` |
| 08 | 여관 | Git 반영 | `screens/08_inn/` |
| 09 | 주방 및 요리 | Git 반영 | `screens/09_cooking/` |
| 10 | 시장 및 상점 | Git 반영 | `screens/10_market/` |
| 11 | 연금술 길드 | Git 반영 | `screens/11_alchemy/` |
| 12 | 대장간 | Git 반영 | `screens/12_smithy/` |
| 13 | 룬 공방 | Git 반영 | `screens/13_runesmith/` |
| 14 | 건축 길드 및 연구 | Git 반영 | `screens/14_engineering/` |
| 15 | 치료소 및 목욕탕 | Git 반영 | `screens/15_care/` |
| 16 | 원정 준비 | Git 반영 | `screens/16_expedition/` |
| 17 | 던전 진행 | Git 반영 | `screens/17_dungeon/` |
| 18 | 월드맵 | Git 반영 | `screens/18_worldmap/` |
| 19 | 사망 기록부 | Git 반영 | `screens/19_death_ledger/` |
| 20 | 왕국 서신 | Git 반영 | `screens/20_kingdom_letters/` |
| 21 | 타이틀 및 설정 | 다음 | — |

## 마지막 작업 (20 왕국 서신)
- SPEC.md f53f875, letter-intro.svg 2729cc2, letter-compose.svg 9b7ab6e, letter-transit.svg 1e3d22d, letter-arrived.svg 8972c60, letters.html 5afd0de, TESTS.md 31bbd31.
- 7개 파일 원격 내용 일치, 순수 로직 20개 통과. 브라우저/Godot/실제 LLM 미실행. 첫 신원 및 식량50 한정 예시, 기타 요청은 접수 모형. 실제 지원 판정 미연동.
- 영주 저택/Esc, 첫 신원 무료, 일반 5골드, 낮 발송/한 통/400자/이틀 뒤 아침, 실제 요청 종류 및 수량 규칙. 신뢰/자원은 도착 시 반영. LLM 지연 시 도착 후 reply/decision 덮어쓰기 가능성, 원장 및 trust clamp, 신원/서신/신뢰 저장 미지원 QA.
- 개발 브랜치 변경 없음.

다음 작업: 21 타이틀 및 설정. 실제 타이틀/저장 불러오기/게임 설정/언어/오디오·디스플레이 구현 확인, 지원되는 메뉴와 설정만 시안 반영.
