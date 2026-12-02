# UI/UX 진행 현황

기준: design/ui-ux, docs/design/. 분석 기준 integration/v3-combat-village. 디자인 v0.2 초안, 실제 Godot 구현 완료를 의미하지 않는다.

완료: 22 / 22 (100%). **초기 UI/UX 디자인 v0.2 전 항목 Git 반영 완료.**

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
| 21 | 타이틀 및 설정 | Git 반영 | `screens/21_title_settings/` |

## 마지막 작업 (21 타이틀 및 설정)
- SPEC.md 0c4a0d8, title.svg f65bfa8, load.svg ca69156, options-title.svg 4f4ab45, options-game.svg f073b7c, options-save-blocked.svg b7c83c2, title-settings.html 5d9fe80, TESTS.md d7d4b8b.
- 8개 파일 원격 내용 일치, 순수 로직 22개 통과. 기존 village.webp 원본 재사용. 브라우저/Godot/실제 저장·오디오 미실행.
- 실제 타이틀 황혼의 성채/Twilight Citadel, 두 저장 슬롯, 설정 즉시 적용. 인게임 불러오기 확인창은 신규 UX 제안. 저장은 낮/원정 미진행/거점 생존/준비 완료 조건. 사망 기록부 저장·복원 코드 확인 및 19번 명세 보완. 왕국 서신 저장 미지원 유지.
- 개발 브랜치 변경 없음.

## 종료 상태
00~21 초기 디자인 산출물 완료(디자인 v0.2 초안). 실제 Godot 적용·시각 QA·사용성 테스트·엔진 버그 수정 및 병합은 별도 범위. 자동으로 후속 작업을 시작하지 않는다.
