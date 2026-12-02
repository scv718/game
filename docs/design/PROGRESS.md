# UI/UX 진행 현황

기준: design/ui-ux, docs/design/. 분석 기준 integration/v3-combat-village. 디자인 v0.2 초안, 실제 Godot 구현 완료를 의미하지 않는다.

완료: 20 / 22 (90.9%). 다음: **20 왕국 서신**.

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
| 20 | 왕국 서신 | 다음 | — |
| 21 | 타이틀 및 설정 | 대기 | — |

## 마지막 작업 (19 사망 기록부)
- SPEC.md 1ea926e, ledger.svg 0ac27ba, ledger-empty.svg 6631040, ledger.html 2e7f161, TESTS.md 3ebe8f9.
- 5개 파일 원격 내용 일치, 순수 로직 20개 통과. 실제 용병 초상 시트 3종 재사용. 브라우저/Godot 미실행. HTML 고정 4건 예시, 실제 상태 미연동.
- 기존 L/Esc 조회 전용 유지, 유형/상태/검색/선택 상세 신규 UX. 사망 기록과 현재 망령 존재 분리. GhostSpawnMix eligible_day 미검사, DAY cleanup ACTIVE 유지, 룬 효과 대입 순서 QA. 일반 웨이브 적 기록 제외, 패널 던전 적/일반병/저장 복구 경로 미확인.
- 개발 브랜치 변경 없음.

다음 작업: 20 왕국 서신. 실제 서신 UI/이벤트/응답·LLM 경로 및 데이터 계약 확인, 왕국 신뢰·요구·응답을 실제 지원 규칙에 맞춰 설계. 미지원 기능 추가 금지.
