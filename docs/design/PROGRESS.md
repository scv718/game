# UI/UX 진행 현황

기준: design/ui-ux, docs/design/. 분석 기준 integration/v3-combat-village. 디자인 v0.2 초안, 실제 Godot 구현 완료를 의미하지 않는다.

완료: 18 / 22 (81.8%). 다음: **18 월드맵**.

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
| 18 | 월드맵 | 다음 | — |
| 19 | 사망 기록부 | 대기 | — |
| 20 | 왕국 서신 | 대기 | — |
| 21 | 타이틀 및 설정 | 대기 | — |

## 마지막 작업 (17 던전 진행)
- SPEC.md 9d35068, dungeon-map.svg 834de3c, dungeon-node.svg ac63f46, dungeon-result.svg 4231fd8, dungeon.html 276bf69, TESTS.md a8baf66.
- 6개 파일 원격 내용 일치, 순수 로직 22개 통과. 실제 초상 2종 재사용. 브라우저/Godot 미실행. 고정 예시 그래프 및 전투 fixture, 실제 엔진 미연동.
- 7층, 다음 층까지 공개 및 보스 공개, 상태별 귀환/계속 버튼, 늦은 귀환 30초 및 품목별 절반 올림 손실. 실제 결과에는 포션 잔량/늦은 귀환 품목별 손실 미지원. 로그 60줄 갱신, 보스 승리 여부/밤 전환 중 사망, 원장 용량·저장 제한 QA.
- 개발 브랜치 변경 없음.

다음 작업: 18 월드맵. 실제 월드맵 및 정찰/지역 해금/던전 발견 코드와 에셋 확인, 16/17 원정 화면과 책임 분리. 미지원 기능 추가 금지.
