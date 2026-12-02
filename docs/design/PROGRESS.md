# UI/UX 진행 현황

기준: design/ui-ux, docs/design/. 분석 기준 integration/v3-combat-village. 디자인 v0.2 초안, 실제 Godot 구현 완료를 의미하지 않는다.

완료: 15 / 22 (68.2%). 다음: **15 치료소 및 목욕탕**.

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
| 15 | 치료소 및 목욕탕 | 다음 | — |
| 16 | 원정 준비 | 대기 | — |
| 17 | 던전 진행 | 대기 | — |
| 18 | 월드맵 | 대기 | — |
| 19 | 사망 기록부 | 대기 | — |
| 20 | 왕국 서신 | 대기 | — |
| 21 | 타이틀 및 설정 | 대기 | — |

## 마지막 작업 (14 건축 길드 및 연구)
- SPEC.md: c30c586
- engineering-tech.svg: 199e011
- engineering-walls.svg: 471c8c5
- engineering.html: f959d39
- TESTS.md: 07f24cf
- 5개 파일 원격 내용 일치, 순수 로직 17개 통과. 실제 목재/석재 PNG 사용. 별도 실내 배경/실제 모델 렌더 없음. 브라우저/Godot 미실행.
- 건물 선택에서 기술 발전/방어시설 비교 관리창 진입 제안. 실제 레벨 기반 해금 유지. Lv3 성장과 광부 조건 분리, 길드 파괴 시 보존 레벨 해금 유지, 시설 노드 부재 시 Lv0.
- 목책 보강/돌 성벽 전환은 기존 손실 HP 보존, 비용/재건 비교. 기존 06 건설/수리, 05 배치 진입과 연결. 원장/실제 화면 미연동, 신규 연구 트리나 시설 추가 없음.
- 개발 브랜치 수정 없음. 이전 완료는 디자인 반영 기준, 실제 구현 완료 아님.

다음 작업: 15 치료소 및 목욕탕. scripts/care_ui_3d.gd, merc_care_3d.gd 및 관련 시설/업그레이드/용병 회복·피로 적용 실제 경로를 확인. 병상 및 목욕 배정, 실제 수용량·비용·회복/시간·사용 조건·우선순위 명시. 08 여관 및 03 용병 상세와 책임 구분. 실제 배경/아이콘 재사용, 미지원 자동 치료/예약/회복 규칙 임의 추가 금지.
