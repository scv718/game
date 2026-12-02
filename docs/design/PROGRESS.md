# UI/UX 진행 현황

기준: design/ui-ux, docs/design/. 분석 기준 integration/v3-combat-village. 디자인 v0.2 초안, 실제 Godot 구현 완료를 의미하지 않는다.

완료: 12 / 22 (54.5%). 다음: **12 대장간**.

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
| 12 | 대장간 | 다음 | — |
| 13 | 룬 공방 | 대기 | — |
| 14 | 건축 길드 및 연구 | 대기 | — |
| 15 | 치료소 및 목욕탕 | 대기 | — |
| 16 | 원정 준비 | 대기 | — |
| 17 | 던전 진행 | 대기 | — |
| 18 | 월드맵 | 대기 | — |
| 19 | 사망 기록부 | 대기 | — |
| 20 | 왕국 서신 | 대기 | — |
| 21 | 타이틀 및 설정 | 대기 | — |

## 마지막 작업 (11 연금술 길드)
- SPEC.md: 3f9baf2
- alchemy-craft.svg: 0fad443
- alchemy-shop.svg: b0beac0
- alchemy-growth.svg: de5c454
- alchemy.html: 원격 파일 확인, content blob 0e97a0a (생성 후 도구 한도 도달로 전체 문자열 대조 미수행)
- TESTS.md: 30fc510
- 실제 배경/포션 4종 PNG/SVG 아이콘 재사용. 순수 로직 14개 통과. SPEC/SVG/TESTS 원격 내용 일치 확인. HTML 재조회 및 구조 확인. 브라우저/Godot 미실행.
- 플라스크 제조, 점원 판매·성장. 구매 불가, 1병 단위, 길드 3단계 및 효과 반올림. 파괴 시 성장 제한. 실제 원정 버프 적용 전체 경로 미검증, 제조 UI에서 장착 기능 추가 금지.
- 성장/판매의 busy 및 실패 피드백, 다중 자원 spend 원자성 QA 기록. 개발 브랜치 수정 없음.
- 이전 완료 상태는 기존 보고 기준이며 실제 게임 구현 완료를 뜻하지 않는다.

다음 작업: 12 대장간. smithy_3d.gd, shop_interior_ui.gd, equipment_inventory.gd, 용병 실제 강화 적용 경로 및 재료/비용/레벨 규칙을 확인. 모루 강화와 점원 성장 분리. 기존 장비 시스템과 실제 전투 적용을 구분하며 미지원 슬롯/강화 확률/신규 규칙을 임의로 추가하지 않는다. 실제 배경 및 아이콘 우선 재사용.
