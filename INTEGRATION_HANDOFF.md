# INTEGRATION_HANDOFF — ai/combat + ai/village 통합 (2026-10-27)

브랜치 `integration/v3-combat-village` (worktree `D:\game-wt\integration-v3`). 기준 main `9d87492`.
`ai/combat`(`3b4e9a9`)과 `ai/village`(`c20442e`)를 차례로 병합했다. 충돌 0건. main 병합·push는 하지 않았다.

## 통합 단계에서 바꾼 것

- `scenes/main_3d.tscn`
  - DESIGN_BRIEF 10절 "기본 건물 5종은 시작부터 존재"에 따라 Keep/Tavern/Inn/Grocery/EquipmentShop
    `core_building_3d` 인스턴스를 `b7dfad6` 이전 좌표 그대로 복원했다. 모델은 기존 placeholder/임시 모델이다.
  - `WorldContent3D.grass_only`를 해제해 시작 나무·숲·돌 자원을 생성한다.
  - 장식용 `VillageComposition3D`는 비주얼 작업 전까지 복원하지 않았다.
  - `VillageSupplyLayer`(CanvasLayer 12, HUD 10 위) 아래 `VillageSupplyUI`와 `VillageServices3D` 노드를 추가했다.
- `scripts/village_services_3d.gd`(신규): main scene 수명 동안 `VillageEconomy.new(VillageResources)` 1개와
  `EquipmentInventory` 1개(그룹 `equipment_inventory`)를 소유한다. `DungeonManager.set_reward_settler(economy)`로
  V4-004 보상 정산을 연결하고, 해제 시 정산자 연결을 끊는다. 물자 패널은 빈 가격표로 구성한다(거래 상품 없음,
  요리·포션 제작만 가능). 가격·시작 자금은 정하지 않았다.
- `scripts/core_building_interactable_3d.gd`: 식료품점(grocery) 클릭이 물자 패널을 연다.
- `scripts/world_selection_3d.gd`: 모달 그룹에 `village_supply_ui`를 추가해 패널이 열린 동안 월드 클릭을 막는다.
- `tests/grass_only_world_test.gd`: 9/5 풀밭 결정 대신 새 기준(핵심 건물 5종 존재, 장식 구성 제거, 자원 생성)을
  검사한다. main scene 로드를 첫 프레임으로 옮겨 autoload 식별자 컴파일 오류 20건(기존 문제)을 없앴다.
- `tests/integration_main_village_loop_test.gd`(신규): 실제 main_3d 안에서 건물 5종, 시작 자원, 서비스 1개씩,
  보상 정산자 연결, 주점/여관/식료품점 UI 진입과 모달 차단, main의 DungeonRuntime으로 depart → 적 전멸 →
  자동 VICTORY → VillageResources +3/+1 정확히 1회, scene 해제 시 정산자 해제까지 검증한다.

## 테스트 (Godot 4.7.1 headless, `--fixed-fps 60`, 각 300초 timeout)

| 결과 | 테스트 |
| --- | --- |
| PASS, 종료 0 | integration_main_village_loop 37/37, grass_only_world, baseline_3d_health, v4003, v4004(`REAL_ECONOMY=RUN`), task0273, task0274, dungeon_runtime_integration, night_death_ledger, dungeon_village_actor, potion_auto_consume, village_economy, equipment_inventory, village_inn_management, village_production_loop, village_supply_ui, v3011, **task0222/0223/0224(통합 전 FAIL → 메인 여관 복원으로 PASS)**, task3dwrk0012, task3dcmb0012/0013, task0202/0203/0212/0213/0275, task0252/0253/0254, v3001/v3003/v3005/v3008/v3013/v3014 |
| TIMEOUT, 종료 124 | task0272 — 레거시 2D `main.tscn`/Tiny Swords 자산 부재 parse 오류 8건 출력 후 300초 초과. ai/combat 단독에서는 `--fixed-fps` 없이 PASS였다. 원인(실행 옵션 차이인지 통합 변경인지)은 **아직 확인하지 않았다** |

헤드리스 공통 진단: `Parameter "material" is null`(dummy renderer), 종료 시 RID/ObjectDB 누수 경고 — 기존 문제.
실제 창 모드(GPU 렌더링)로 main_3d를 띄워 화면을 확인하는 검수는 하지 않았다.

## 남은 일

1. task0272 timeout 원인 확인(같은 옵션으로 ai/combat과 비교).
2. 실제 창 모드 플레이 검수: 건물 5종 배치·겹침, 식료품점 패널, 원정 한 바퀴.
3. 유료 고용 연결(`VillageEconomy.hire_mercenary`)은 고용 가격 결정 후. 현재 주점은 무료 고용 그대로.
4. 기본 가격표·시작 자금 결정 후 `VillageServices3D`에서 물자 패널에 주입.
5. 장비 장착(슬롯·스탯 정의), 음식 버프 수치, 전투 결정 3건(동시 전멸, 완료 시 음식 반환, 망령 eligible_day).
6. 검토 후 main 병합은 사용자가 수행.
