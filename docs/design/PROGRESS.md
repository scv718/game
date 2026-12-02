# UI/UX 진행 현황

기준: design/ui-ux, docs/design/. 분석 기준 integration/v3-combat-village. 디자인 v0.2 초안, 실제 Godot 구현 완료를 의미하지 않는다.

완료: 19 / 22 (86.4%). 다음: **19 사망 기록부**.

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
| 19 | 사망 기록부 | 다음 | — |
| 20 | 왕국 서신 | 대기 | — |
| 21 | 타이틀 및 설정 | 대기 | — |

## 마지막 작업 (18 월드맵)
- SPEC.md 8aaba3c, worldmap-unknown.svg ddccb16, worldmap-exploring.svg ae77a44, worldmap-discovered.svg c369edc, worldmap.html 788f4ee, TESTS.md bdc7119.
- 6개 파일 원격 내용 일치, 순수 로직 19개 통과. 브라우저/Godot 미실행. 지도 코드 기반 벡터 도식, 카메라 범위 예시.
- 정찰 1개 지역, 위험도3 참고값, 기본 45초, 주야 독립/배속 연동. ScoutDispatch 조건부(실제 동적 등록 미확인), 직결과 파견 분리. 정찰 중심 (132.5,-162.5)과 확장 랜드마크 (546.4,-659.8) 3D 좌표 불일치, 실제 클릭/입구 및 부동소수점 경계 QA.
- 개발 브랜치 변경 없음.

다음 작업: 19 사망 기록부. 실제 DeathLedger, DeathRecord, 망령 귀환 및 UI/씬 확인, 영구 사망·망령 상태를 실제 데이터에 맞춰 분리. 미지원 조작 추가 금지.
