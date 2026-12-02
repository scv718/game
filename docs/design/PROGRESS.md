# UI/UX 진행 현황

기준: design/ui-ux, docs/design/. 분석 기준 integration/v3-combat-village. 디자인 v0.2 초안, 실제 Godot 구현 완료를 의미하지 않는다.

완료: 14 / 22 (63.6%). 다음: **14 건축 길드 및 연구**.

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
| 14 | 건축 길드 및 연구 | 다음 | — |
| 15 | 치료소 및 목욕탕 | 대기 | — |
| 16 | 원정 준비 | 대기 | — |
| 17 | 던전 진행 | 대기 | — |
| 18 | 월드맵 | 대기 | — |
| 19 | 사망 기록부 | 대기 | — |
| 20 | 왕국 서신 | 대기 | — |
| 21 | 타이틀 및 설정 | 대기 | — |

## 마지막 작업 (13 룬 공방)
- SPEC.md: fcaa5ea
- runesmith-fusion.svg: 71d9a5d
- runesmith-growth.svg: 719dfe1
- runesmith.html: 9ef5ff8
- TESTS.md: 97a2e6c
- 기존 룬 공방 배경 재사용. 룬 전용 PNG/SVG 경로 미확인, 문자 기호와 DEFS 색상 임시 사용. 5개 파일 원격 내용 일치, 순수 로직 17개 통과. 브라우저/Godot 미실행.
- 제단 새기기/합성, 점원 보관/도감/성장. 미발견 반응 숨김, 폭풍 합성 전용 및 두 반응 필요, 실제 룬 재고와 장착 분리. 장착은 03 용병 상세.
- 바람 공격 간격 실제 계산 표기, 폭풍 도감 플래그, 원자성/spend·add 반환/저장 한도/전투 적용·감시탑/슬롯 변경·망령 회수는 QA. 검수용 반응 상태 변경은 실제 기능 아님.
- 기존 개발 브랜치 수정 없음. 이전 완료는 디자인 반영 기준, 실제 구현 완료가 아님.

다음 작업: 14 건축 길드 및 연구. scripts/engineer_works_3d.gd, town_builder_3d.gd, siege_target_3d.gd, command_hud_3d.gd, shop_interior_ui.gd 등 실제 시설/해금/성장 및 방어 건설 조건을 확인. 06 건설 UI와 연결하고 기존 레벨 기반 해금과 별도 연구 트리 제안을 구분. 미지원 신규 연구·생산·기술 효과 임의 추가 금지. 기존 배경 및 아이콘 확인 후 재사용.
