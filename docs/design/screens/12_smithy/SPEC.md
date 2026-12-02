# 12 · 대장간 / UI-UX v0.2

기준: integration/v3-combat-village 최신 조회. 디자인 초안. DESIGN_SYSTEM.md / WORKFLOW.md / 03 용병 상세 / 08 여관 연계.

## 역할과 진입
ShopInteriorUI의 svc_smithy: 모루 → _show_forge, 점원 → _show_smith_counter. 기존 smithy.png/json, 점원/모루 위치와 ambience shader 유지. 내부 시간 정지 및 복원은 기존 ShopInteriorUI 담당. 상세 닫기→내부, 나가기→마을. 현재 Smithy3D는 장비 인스턴스 제작/수리/교체가 아니라 MercenaryData의 능력치 영구 증가. EquipmentInventory의 create/bind/unbind API는 별개이며 Smithy3D에서 호출하지 않는다. 실제 장비점은 CoreUpgrades.equipment(일반병 공격력 +2/레벨), 대장간 강화는 개별 용병만. 아이템 슬롯, 강화 확률, 실패 파괴, 내구도, 제작 레시피, 강화 초기화 추가 금지. 강화 대상은 모든 생존 용병(정예 한정 아님). 원정 중인 생존자 제외 조건은 현재 코드에 없음. 원정 스냅샷/출전 actor의 갱신 시점은 검증 필요.

## 화면
1600×900, 상단 52 / 하단 57. 좌측 폭 536: 기존 512×288 픽셀 배경 nearest, JSON 점원 x.7812/y.3333/counter_y.3194, 모루 x.4297/y.5035/w.1602/h.25. 목재/석재/골드 및 단계 상한. 우측 1020: 모루 화면 좌측 용병 목록/검색(신규 편의), 실제 초상, 이름/직업/등급/레벨, 무기·방어구 단계 및 현재 능력치. 우측 상세는 선택 용병, 무기/방어구 선택, 0→3 단계 진행, 해당 능력치 전후, 누적 증가량, 비용(보유/소모), 제한 사유, 하단 강화 실행. 최고 단계에서는 다음 단계 표시 금지. 점원 화면은 3단계 표 및 다음 성장의 상한, 비용, 잔액, 성장 버튼. 성장 자체는 용병 능력치를 올리지 않음. 모루/점원 전환은 기존 내부 동선; HTML의 상단 탭은 검수 편의. 선택/검색 유지, 빈 목록/사망/재료 부족/파괴/최대 단계 구분. 확인창은 비용 오입력 방지 신규 UX 제안. 1280×720에서 목록/상세 독립 스크롤, 키보드 포커스와 UI 입력 차단. 실제 PNG 배경 및 용병 시트 2개 내장, 스프라이트 crop; 점원은 시안 라벨, 게임에서 유지.

## 실제 규칙
Smithy3D.PARTS: weapon meta smith_weapon, 공격력+2/단계; armor meta smith_armor, 최대 HP+15/단계. 초기 단계0. 비용은 다음 단계×골드30/석재10, 부위별 독립. 
| 단계 | 비용 | 누적 공격 | 누적 최대 HP |
|---|---|---:|---:|
| 1 | 골드30 석재10 | +2 | +15 |
| 2 | 골드60 석재20 | +4 | +30 |
| 3 | 골드90 석재30 | +6 | +45 |
두 부위를 모두 최대로 강화하면 골드360/석재120(대장간 성장 비용 제외). 강화 가능 단계는 대장간 레벨(1~3). Lv2 골드80 석재30 목재20, Lv3 골드160 석재60. 성장 총 골드240/석재90/목재20. 강화는 확률 없이 성공 경로에서 _pay 후 meta 및 공격/최대 HP 변경. 실패 시 강화 금지. find 없음/파괴/사망/최고/레벨/재료 부족 순서 유지. level()은 건물 없으면 Lv1을 반환하지만 enhance_block/upgrade_block은 시설 없음으로 차단. 성장 UI의 _day_block은 밤 차단, Smithy3D 자체 및 _show_forge에는 동일 주야 가드 없음. 모루 야간 실행을 신규 정책으로 허용하는 것이 아니라 실제 진입점/서비스 검증 대상으로 기록. QA의 주야 스위치는 기존 조건 차이 검수용.

## 능력치 연동 및 한계
enhance는 m.attack_damage/m.max_hp 직접 증가. MercenaryActor3D._get_attack_damage가 attack_damage를 읽음(사기/원정/포션/전술 배율 별도), spawn 시 max_hp 및 WOUND_HP 사용, WatchTower3D 원거리 용병 공격도 elite.attack_damage 사용. DungeonExpedition 출발/전투 준비 시 max_hp 및 dmg 스냅샷 사용. 이미 진행 중인 원정, 기존 actor 현재 HP 즉시 변경은 확인되지 않음. 방어구 강화는 최대 HP +15, 현재 부상 HP를 회복시키지 않으므로 회복 UI로 표현하지 않는다. WOUND_HP가 없는 미출전 용병은 MercCare3D.hp가 max_hp 기본값 사용. 생존 레벨업은 level만 증가. 저장/로드 meta와 실제 스탯 보존, 사망/망령 계승 및 기존 스냅샷은 별도 실게임 QA. 장비점 일반병 버프와 대장간 무기 강화 혼동 금지.

## 구현 계약
Smithy3D.stage_of/enhance_cost/enhance_block/enhance 및 level/next_cost/upgrade_block/upgrade. 실제 m.id 및 살아 있는 roster 재조회. 비용은 현재 강화 단계로 재계산, UI 선차감 금지. _pay는 자원별 spend 반환 미검사 → 원자적 apply_transaction 전환 검토(현재 구현을 이미 원자적이라 하지 않음). 자원 변경 신호/성공 후 _after_action 및 _refresh_status, 실패 이유 재조회; busy 및 확인 후 중복 입력 방지 제안. 무기/방어구의 현재 값은 m.attack_damage/m.max_hp를 그대로 사용(이미 강화 합산, 재합산 금지). 실제 전투 보정 수치와 기본 스탯 구분.

## 검수
예시 Lv1, 골드240 석재100 목재120, 레나 Lv6 공격22/최대HP158 무기1 방어0, 세오 Lv4 공격13/최대HP113 무기0 방어1. 실제 세이브 아님. HTML 검색/선택/부위/성장/확인/실행/자원 갱신/파괴·시설 없음·주야·초기화 검수. 해당 검수 버튼은 실제 게임 기능 아님. SVG 2종(강화, 성장), 기존 실제 배경과 초상 사용. 순수 로직 14개 실행, 실제 DOM/브라우저/Godot 검증 없음. 추가 QA: 생존 0~12, 원정/출전/부상, 저장/로드/사망 계승, 장비점 분리, 동일 비용/연속 입력, 파괴/수리/시설 없음, 시간 복원, 해상도. 실제 개발 브랜치 수정 없음.
