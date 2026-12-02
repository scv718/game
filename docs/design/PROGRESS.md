# UI/UX 진행 현황

기준: design/ui-ux, docs/design/. 분석 기준 integration/v3-combat-village. 디자인 v0.2 초안, 실제 Godot 구현 완료를 의미하지 않는다.

완료: 13 / 22 (59.1%). 다음: **13 룬 공방**.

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
| 13 | 룬 공방 | 다음 | — |
| 14 | 건축 길드 및 연구 | 대기 | — |
| 15 | 치료소 및 목욕탕 | 대기 | — |
| 16 | 원정 준비 | 대기 | — |
| 17 | 던전 진행 | 대기 | — |
| 18 | 월드맵 | 대기 | — |
| 19 | 사망 기록부 | 대기 | — |
| 20 | 왕국 서신 | 대기 | — |
| 21 | 타이틀 및 설정 | 대기 | — |

## 마지막 작업 (12 대장간)
- SPEC.md: 544336a
- smithy-forge.svg: 8dcca59
- smithy-growth.svg: c102b37
- smithy.html: d2967e7
- TESTS.md: c6da666
- 실제 대장간 배경과 용병 시트 2개 사용. 파일 5종 원격 내용 일치, 순수 로직 14개 통과. 브라우저 및 Godot 미실행.
- 모루 개별 용병 공격+2/최대HP+15, 부위별 3단계. 점원 대장간 성장으로 상한 확장. 장비점 일반병 효과 및 별도 EquipmentInventory 구분.
- 기존 개별 spend 반환 미검사, 원정/출전 스냅샷, 저장/망령 계승, 모루와 성장 주야 가드 차이 QA. 실제 개발 브랜치 변경 없음.
- 이전 완료는 디자인 반영 기준, 실제 구현 완료를 뜻하지 않음.

다음 작업: 13 룬 공방. scripts/runes_3d.gd, shop_interior_ui.gd, command_hud_3d.gd, mercenary_actor_3d.gd 등 실제 룬 제작/합성/장착 및 효과 코드 확인. 룬 제단과 점원(업그레이드/보관함) 동선 분리, 기본/융합 룬과 단계별 비용·해금·실패 사유 표시. 용병 상세 화면과 책임 구분, 실제 배경 및 아이콘 재사용. 현재 게임 규칙 임의 변경 금지.
