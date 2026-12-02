# UI/UX 진행 현황

기준: design/ui-ux, docs/design/. 분석 기준 integration/v3-combat-village. 디자인 v0.2 초안, 실제 Godot 구현 완료를 의미하지 않는다.

완료: 17 / 22 (77.3%). 다음: **17 던전 진행**.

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
| 17 | 던전 진행 | 다음 | — |
| 18 | 월드맵 | 대기 | — |
| 19 | 사망 기록부 | 대기 | — |
| 20 | 왕국 서신 | 대기 | — |
| 21 | 타이틀 및 설정 | 대기 | — |

## 마지막 작업 (16 원정 준비)
- SPEC.md cb509e4, expedition.svg ced6589, expedition.html af1d172, TESTS.md 54c02f3.
- 4개 원격 내용 일치, 순수 로직 22개 통과. 브라우저/Godot 미실행.
- 최대 4명, 전후열 2명은 자동 배치 기준, 출정 최소 48초. 음식 1/포션 2 선택, 실제 전투 포션 길드 배율 미적용. 정복 표시는 출정 차단 아님.
- 개발 브랜치 변경 없음.

다음 작업: 17 던전 진행. MAP/NODE/RESULT 및 원정 HUD 카드, 실제 상태 전이, 전리품과 늦은 귀환, 저장 제한 검증. 16 원정 준비와 분리.
