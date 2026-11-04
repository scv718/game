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

## 던전 전투장 분리와 카메라 (2026-10-27 후속)

창 모드 검수에서 `DungeonRuntime`(위치 없는 Node)이 arena를 월드 원점, 즉 마을 한가운데에 만들어 전투장 바닥이
마을 지면과 z-fighting하고 용병·적이 마을 건물 사이에서 싸우는 문제를 발견했다.

- `scripts/dungeon_runtime.gd`: `ARENA_ORIGIN = (0, 0, 1100)`(world 지면 ±768 밖)에 arena를 둔다. spawn·rally 상수는
  arena local로 유지하고 `get_encounter_rally()`, `get_retreat_safe_rally()`, 파티 `defense_point`, 집중 공격 기준점을
  world 좌표로 변환한다. `get_arena_center()` 추가.
- `scenes/dungeon_arena_3d.tscn`: 바닥 visual을 0.03 올리고 어두운 돌색 재질을 적용(바깥 잔디와 z-fighting 제거, 던전 구분).
- `scripts/camera_controller_3d.gd`: `focus_area(center, half_extent)` / `clear_focus_area()` / `is_focus_active()`.
  focus 중 pan 범위를 영역으로 제한하고 영역이 화면에 맞게 zoom한다. 해제 시 원래 위치와 현재 phase zoom으로 복귀.
  focus 중 phase가 바뀌어도 zoom은 유지한다.
- `scripts/dungeon_camera_link_3d.gd`(신규, main_3d): `encounter_started/ended` 신호로 카메라 focus를 켜고 끈다.

창 모드 검수(Godot 4.7.1, GPU): 출발 시 카메라 (0,0,1100) focus, 실제 AI 전투 80.3초 자연 VICTORY(강제 처치 없음),
생존자 3명 복귀, 재고 arcane_dust 0→3·ghost_essence 0→1, 종료 후 카메라 마을 위치 복귀. 전투장 바닥 줄무늬 없음.
남은 표시 문제: 원정 중 미니맵의 카메라 표시 사각형이 지도 밖에 그려진다(기능 영향 없음).

### headless main scene 길찾기 이상 (미해결, 기존 환경 문제로 판단)

`integration_main_village_loop_test`에서 main scene을 headless로 띄우면 `map_get_path`가 arena navmesh를 쓰지 않아
파티가 움직이지 않는다. arena를 원점에 두어도 같다(`--fixed-fps` 유무에 따라 빈 경로 또는 world navmesh 가장자리로
스냅된 경로). 같은 arena 오프셋에서 단독 runtime 테스트(task0274)와 창 모드 main scene은 정상 이동·교전한다.
그래서 이 통합 테스트는 이동을 단정하지 않고 배치·카메라·정산만 검사한다. 원인 미규명.

### 카메라·던전 관련 회귀 38개 (headless, 각 300초 timeout)

PASS 25: integration_main_village_loop(arena·카메라 검사 포함), grass_only_world, baseline_3d_health,
camera_minimap_options_3d, dungeon_runtime_integration, dungeon_village_actor, night_death_ledger, task0214/0252/0253/0254,
task0273/0274, task3d0013/0014, task3dbld0011, task3dcmb0012/0013, task3dvis0013/0014, v3001, v3010, v4002, v4003, v4004.

FAIL 13 — 모두 통합 전 `ai/combat`(grass-only main)에서도 FAIL이며 대부분 통합 후 실패 수가 같거나 줄었다:
gpt_3d_village_layout(7→2), task0191(8), task0194(3), task3dbld0012(42), task3dbld0014(TIMEOUT, 25), task3dint0011(3),
task3dint0012(5), task3dint0022(9→2, nav bake 8.3초), task3dint0023(12→3), task3dres0011(2), task3dres0013(1),
task3dvis0015(1). 건설 비용 계열은 `b7dfad6`의 목재 비용 0 변경과 기대값 불일치다.
task3dint0021은 5→11: 통합 전에는 건물 부재 검사에서 멈춰 뒤 단계가 실행되지 않았고, 통합 후 실행된 광부 MINE·장애물 우회·
도달 불가·자동전투 사망 단계가 실패한다. 모두 headless main scene 길찾기 계열로, 위 이상과 같은 원인일 가능성이 높다.
**마을 작업자 이동은 창 모드로 확인하지 않았다.**

## 남은 일

1. headless main scene 길찾기 이상 원인 규명, 창 모드에서 작업자(광부·벌목꾼) 이동 확인.
1-1. task0272 timeout 원인 확인(같은 옵션으로 ai/combat과 비교).
2. 창 모드 검수 완료 항목: 건물 5종, 식료품점 패널, 주점 고용 창, 원정 한 바퀴(위 절). 마우스·키 입력 직접 조작은 미검수.
3. 유료 고용 연결(`VillageEconomy.hire_mercenary`)은 고용 가격 결정 후. 현재 주점은 무료 고용 그대로.
4. 기본 가격표·시작 자금 결정 후 `VillageServices3D`에서 물자 패널에 주입.
5. 장비 장착(슬롯·스탯 정의), 음식 버프 수치, 전투 결정 3건(동시 전멸, 완료 시 음식 반환, 망령 eligible_day).
6. 검토 후 main 병합은 사용자가 수행.

## 2026-11-02: VFX 변경을 현재 통합본으로 이식

현재 실행·개발 기준은 `D:/game-wt/integration-v3`의 `integration/v3-combat-village`다. `D:/game`의 main은 이전 게임 코드이며, 그곳의 미커밋 VFX 작업에서 호출부와 에셋을 가져왔다. 원본 폴더의 작업은 삭제하거나 덮어쓰지 않았다.

- `assets/vfx/common_effects/`에 사용자 생성 PixelLab VFX 12종의 실행용 PNG·JSON 24개를 복사했다. GIF, ZIP, game-pack 중복 파일은 실행에 필요하지 않아 복사하지 않았다.
- `VfxPlayer3D.play(id, world_position, parent, loops=1)`은 메타데이터의 프레임 사각형·각 프레임 시간·anchor를 읽는다. 실제 게임 스프라이트와 같은 0.125u 픽셀 크기를 사용하고, 현재 픽셀 후처리에 표시되도록 ALPHA_CUT_DISCARD로 렌더링한다. 추가 그림자는 만들지 않는다.
- 용병 공격 crescent_slash, 용병·적 피격 hit_spark, 용병 포션 회복 heal, 용병·적 사망 critical_burst를 연결했다. 나머지 8종도 재생 API에서 사용할 수 있지만 신규 스킬에 임의 연결하지 않았다.
- 사망 효과는 액터의 형제로 생성해 액터 제거 뒤에도 끝까지 재생한다. 마지막 프레임 이후와 월드 종료 시 정리되고, heal 원본 파일의 loop 값과 관계없이 호출자가 요청한 횟수만 재생한다. 불필요한 무한 반복은 추가하지 않았다.
- 기존 스프라이트·공격 모션·피격 flash·성문 AI·사망 기록 로직은 유지했다. EnemyActor3D는 기존 미커밋 몬스터 변경과 겹치므로 VFX 변경 구간만 Git에 반영하며, 기존 로컬 몬스터/스프라이트 작업은 그대로 남긴다.

실행 검증: `vfx_integration_3d_test` 45/45 PASS(12종 로드, 프레임 진행, 픽셀 크기/anchor, 반복 종료, 실제 액터 공격·피격·포션·양쪽 사망·중복 방지·효과 수명·월드 정리), baseline_3d_health PASS, potion_auto_consume 13/13 PASS, night_death_ledger 14/14 PASS, integration_main_village_loop 47/47 PASS. 최종 로그는 `D:/game-art/mercs_ai/pixellab/in_game_review_20261102/`에 있다.

## 2026-10-30: 도시 성문 방어와 메인 생산 흐름 보정

기준은 `290d258`의 통합 장면이다. 과거 개발 worktree, Auto Lane, 게임 디자인 기준은 변경하지 않았다.

- `EnemyActor3D`는 도착한 경유지를 소비한다. 진행 방향에서 다음 목적지까지의 길을 막는 닫힌 성문이 있으면 그 문에 먼저 접근해 기존 공격 루프로 파괴한다. 길찾기 맵 변경 후 대기 중인 적은 경로를 다시 요청한다.
- `TownWall3D`가 만든 도시 성문 네 곳은 기존 `Gate3D`를 상속하는 `town_gate_3d.gd`로 연결했다. 시작은 OPEN이며 낮에는 기존 클릭 상호작용, 밤에는 기존 전술 명령으로 개폐한다. 내구도는 기존 200을 사용하고 BREACHED 이후에는 다시 닫을 수 없다. 저택 정원 문은 전투용 성문으로 바꾸지 않았다.
- 도시 성문 문짝과 충돌체는 각 아치의 폭과 방향에 맞춘다. 열린 문과 파괴된 문은 문짝 및 통로 충돌체가 사라진다. 성벽 자체는 여전히 공격 불가한 지형이다.
- NavigationManager3D의 무거운 bake는 기존 비동기·세대 검사 경로를 유지한다. 서버의 map/region iteration 반영은 동기로 설정해 새 mesh와 실제 경로 데이터 사이의 지연을 줄였다. 물리 반경은 1.0u로 유지하고 bake 여유 반경만 1.5u로 분리했다.
- 농부는 실제 `NavigationServer3D.map_changed` 뒤에 막혔던 작업을 재개한다. 운반 중이면 작업장으로 돌아가 반납하며, 이동 중인 경로도 갱신한다. 철거·퇴근·최종 반납 중인 농부는 새 작업으로 되돌리지 않는다.
- 야간 전술 패널의 성문 목록에 스크롤을 추가하고 시간 조절 버튼과 겹치지 않게 배치했다.

`tests/town_defense_loop_test.gd`: 일반 headless 실행에서 24/24 PASS. 실제 main_3d, 시작 목재를 쓰는 농장 건설, 주점 고용 버튼, 여관 배치, 수확·반납, 야간 성문 목록과 전술 명령, 실제 습격 생성과 경유지 전진, 정상 공격으로 성문 파괴, 파괴 후 재폐쇄 거부, 서문 통로를 지난 도시 내부 진입을 검사한다. 적 순간이동·강제 처치·전투 능력치 변경은 사용하지 않는다. 작물 성장과 수확 대기 시간만 테스트 fixture에서 단축한다.

최종 재실행 PASS 7개: town_defense_loop(24/24), baseline_3d_health, town_wall_nav, village_production_loop(31/31), village_facility_service(20/20), integration_main_village_loop(47/47), ai_monster_walk.

별도 이동 검사 두 개는 FAIL이다. `290d258`의 NavigationManager3D 원본을 프로젝트 밖에 재구성해 같은 fixture로 비교했고 수정 전에도 각각 같은 assertion이 실패했다. 두 기존 테스트는 실패해도 종료 코드가 0이므로 내부 RESULT를 기준으로 FAIL로 기록한다.

- task3d0015: CLOSED gate가 통로를 막는다는 검사 1개. 현재 world3d 지면은 반폭 768u지만 fixture 봉쇄벽 끝은 ±196u라 끝을 돌아갈 수 있다. 테스트 조건을 완화하거나 이번 변경에 포함하지 않았다.
- task3dwrk0011: 도달 불가 작업자가 시작점에서 12u 이내에 멈춰야 한다는 검사 1개. 원본 manager 22.28u, 수정 후 22.50u로 양쪽 모두 실패하며, BLOCKED/STALLED 종료·정지 속도·유한 좌표 검사는 양쪽 모두 통과한다.

최종 실행 로그는 `D:/game-wt/final_<test_name>.log`, 비교 로그는 `D:/game-wt/before_task3d0015_test.log` 및 `D:/game-wt/before_task3dwrk0011_test.log`에 있다. 실패한 중간 실행 및 메모리 부족으로 bake가 실패한 실행을 최종 PASS 근거로 사용하지 않았다.

이 검사는 실제 포인터 조작이나 그래픽 품질 검수가 아니다. 장비점 기능, 유료 고용, 저장·불러오기, 전체 기존 테스트의 실패 정리는 이번 변경 범위에 포함하지 않았다.

서버 동기화 API 참고: https://docs.godotengine.org/en/stable/classes/class_navigationserver3d.html#class-navigationserver3d-method-map-set-use-async-iterations 및 같은 문서의 region_set_use_async_iterations / map_changed.

## 2026-11-03 — 상위 VFX 및 캐릭터별 시각 연결

`D:\game-wt\integration-v3`의 기존 작업 트리에 PixelLab 상위 VFX 18종의 PNG/JSON을 추가했다. 기존 공통 12종과 함께 `VfxPlayer3D.play`로 호출할 수 있다. `advanced_vfx_catalog.gd`는 추가 에셋 경로, `mercenary_vfx_profiles_3d.gd`는 현재 용병 20외형의 공격·회복 연출을 정의한다. 학자는 유니크 마력 소용돌이, 대형 지팡이 마법사는 레전더리 별빛 붕괴, 엘프 마법사는 레어 빙결 창을 사용한다. 실제 용병 희귀도나 새 직업·스킬 능력치를 정의하는 변경은 아니다. 피해·쿨다운·사거리와 포션 결제·회복량은 기존 동작을 유지한다.

검기·찌르기·투사체는 실제 타깃 방향을 카메라 평면에 투영해 회전한다. 기존 초승달 원본의 45도 방향을 보정하며 카메라 회전도 따라간다. PixelView에 보이도록 기존 alpha discard를 유지한다. 원형 지면 효과는 발밑, 피격·투사체는 몸통 위치에 생성한다. 회복 연출은 실제 포션 소비 성공 시에만 재생한다. 방어막·광역기 등 미구현 효과의 피해 판정을 임의로 추가하지 않았다.

실행 검증: `advanced_vfx_3d_test` 170/170, 기존 VFX 45/45, 용병 공격 방향 20/20, 몬스터 공격 43/43, 포션 13/13 및 `BASELINE_3D_RESULT=PASS`. 실제 메인 씬에서 기본 능력치 용병 3명을 고용한 야간 자동전투 35초를 녹화했고, 위 세 상위 공격 연출이 각각 5회 재생됐다. 몬스터 공격 8회와 세 몬스터의 공격 프레임 진행도 확인됐다. 일부 성벽 가림은 남아 있다.

용병 공격 모션은 별도 검수로 7종의 원본 방향 8개만 재생성·선택 반영했고 대기·걷기 및 다른 방향 셀을 보존했다. 일반·정예 몬스터 9종은 5개 원본 방향과 서쪽 미러링으로 공격 모션을 사용한다. 보스 2종은 로컬 공격 에셋이 없어 완료로 취급하지 않는다. 수인 궁수 남향은 원본보다 나은 후보를 얻지 못해 기존 모션을 유지했다.

상세 기록·원본 백업·실행 로그·영상은 `D:\game-art\mercs_ai\pixellab\skill_vfx_20261103\VFX_WIRING_HANDOFF.md`와 `attack_audit\REVIEW.md`에 있다. 상위 VFX 갤러리는 18종을 개별 재생하는 검수 영상이며 실제 새 스킬 로직을 시연하는 영상은 아니다. 기존 사용자 미커밋 코드·바이너리 변경을 함께 스테이징하지 않았고 Auto Lane과 `GAME_DESIGN.md`도 변경하지 않았다.
