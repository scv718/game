# UI/UX 진행 현황

기준: design/ui-ux, docs/design/. 분석 기준 integration/v3-combat-village. 디자인 v0.2 초안, 실제 Godot 구현 완료를 의미하지 않는다.

완료: 16 / 22 (72.7%). 다음: **16 원정 준비**.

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
| 16 | 원정 준비 | 다음 | — |
| 17 | 던전 진행 | 대기 | — |
| 18 | 월드맵 | 대기 | — |
| 19 | 사망 기록부 | 대기 | — |
| 20 | 왕국 서신 | 대기 | — |
| 21 | 타이틀 및 설정 | 대기 | — |

## 마지막 작업 (15 치료소 및 목욕탕)
- SPEC.md: fea82f4
- care-infirmary.svg: f84bffc
- care-bath.svg: 00aa03c
- care.html: 4fa80b4
- TESTS.md: 8ea4e4b
- 5개 파일 원격 내용 일치, 순수 로직 20개 통과. 실제 용병 초상 4종 재사용. 브라우저/Godot 미실행.
- VillageCare 실제 서비스 기준 무료 치료/목욕, 병상 2~4, 분당 최대HP 50/65/80%, 목욕 20/16/12초. 남은 낮 시간 및 완료 예상 시간 신규 UX, 미완료 시 해질녘 퇴실/피로 유지. 아침 HP 30% 올림 회복, DungeonExpedition DAY 피로 제거. 실제 야간 전투/늦은 귀환 순서 미검증.
- 성장 중 기존 목욕 타이머 유지, 병상 회복률 변경, 시설 파괴 시 진행 정지. 목욕 취소/예약/자동 배정 등 미지원 기능 추가 없음. 기존 주석의 목재2 비용은 실제 구현과 불일치. 원정 준비 busy_reason 유지. 자원 원자성/실제 actor/감시탑/저장/프레임 경계 QA.
- 기존 개발 브랜치 수정 없음. 완료는 디자인 반영 기준이며 실제 구현 완료 아님.

다음 작업: 16 원정 준비. scripts/expedition_ui_3d.gd, dungeon_expedition.gd 및 던전 데이터/원정 맵/식량/포션/용병 역할·정원·전후열/출발 조건·시간 제한을 실제 코드로 검증한다. 03 용병 상세, 09 주방, 11 연금술, 15 치료소 연계. 원정 준비와 17 던전 진행 UI 역할 구분. 미지원 규칙 추가 금지, 실제 에셋 재사용.
