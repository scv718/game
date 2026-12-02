# UI/UX 진행 현황

기준: design/ui-ux, docs/design/. 분석 기준 integration/v3-combat-village. 디자인 v0.2 초안, 실제 Godot 구현 완료를 의미하지 않는다.

완료: 10 / 22 (45.5%). 다음: **10 시장 및 상점**.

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
| 10 | 시장 및 상점 | 다음 | — |
| 11 | 연금술 길드 | 대기 | — |
| 12 | 대장간 | 대기 | — |
| 13 | 룬 공방 | 대기 | — |
| 14 | 건축 길드 및 연구 | 대기 | — |
| 15 | 치료소 및 목욕탕 | 대기 | — |
| 16 | 원정 준비 | 대기 | — |
| 17 | 던전 진행 | 대기 | — |
| 18 | 월드맵 | 대기 | — |
| 19 | 사망 기록부 | 대기 | — |
| 20 | 왕국 서신 | 대기 | — |
| 21 | 타이틀 및 설정 | 대기 | — |

## 마지막 작업 (09 주방 및 요리)
- SPEC.md: 73f3639
- kitchen.svg: 42d0538
- kitchen.html: 03fb07d
- TESTS.md: bb1786a
- 실제 주방 배경 및 음식 아이콘 5종 사용. 원격 파일 내용 일치 확인, 순수 로직 9개 통과. 브라우저 및 Godot 실행 미검증.
- 기존 수동 1회 조리, 내부 입장 시간 정책 유지. 자동 생산/주방 레벨 추가 금지. 실제 인구 소비와 별도 MealConsumption 클래스의 우선순위 차이, HUD 식량 중복 합산, 사기 버프 실제 적용 미확인 기록.
- 이전 완료 상태는 기존 커밋 보고 기준. 이전 브라우저/실게임 검증은 이 진행표에서 보증하지 않는다.

다음 작업: 10 시장 및 상점. village_supply_ui.gd, village_economy.gd, village_services_3d.gd, shop_interior_ui.gd와 식료품점/시장 실제 진입점 및 거래 규칙을 확인한다. 기존 주방의 재고/조리 책임과 구분하고 시장/식료품점의 품목 범위, 가격, 수량, 자원 거래 트랜잭션, 실제 상점 배경/아이콘을 활용한다. 임의 동적 가격/상인 재고/업그레이드 효과 추가 금지.
