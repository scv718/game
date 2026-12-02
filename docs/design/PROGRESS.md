# UI/UX 진행 현황

기준: design/ui-ux, docs/design/. 분석 기준 integration/v3-combat-village. 디자인 v0.2 초안, 실제 Godot 구현 완료를 의미하지 않는다.

완료: 11 / 22 (50.0%). 다음: **11 연금술 길드**.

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
| 11 | 연금술 길드 | 다음 | — |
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

## 마지막 작업 (10 시장 및 상점)
- SPEC.md: 0ca1428
- market.svg: 41546cb
- grocery.svg: 0ee9768
- market.html: 8a15eae
- TESTS.md: ceb8775
- 시장/식료품점 실제 배경과 자원 아이콘 사용. 원격 파일 내용 일치 확인. 순수 로직 13개 통과. 브라우저 및 Godot 실행 미검증.
- 실제 가격표 시장 7종/식료품점 4종, 1~999 수량 및 보관 한도, 거래 전후 자원 변화 표시. 당근/사과 가격 미등록, 유령 정수 던전 전용. 식료품점 성장 효과는 일반병 기본 체력 +15/레벨. 실제 업그레이드는 기존 건물 관리 경로 유지.
- 시안 점원은 라벨만 표시. 달빛버섯 PNG 미확인으로 텍스트 fallback. 실제 원장/요청 ID 멱등성/int64/시간 및 Godot 미연동.
- 이전 완료 상태는 기존 커밋 보고 기준. 이전 브라우저/실게임 검증은 이 진행표에서 보증하지 않는다.

다음 작업: 11 연금술 길드. alchemy_guild_3d.gd, potion_data.gd, potion_craft_service.gd, village_supply_ui.gd, shop_interior_ui.gd 및 실제 포션 소비/효과 적용 경로를 확인한다. 작업대 제조와 점원 판매/성장 진입 분리, 재료/해금/효과/사용 대상/가격/레벨 및 업그레이드 조건을 코드대로 반영하고 실제 배경과 아이콘 재사용. 포션 자동 사용이나 밸런스 규칙 임의 변경 금지.
