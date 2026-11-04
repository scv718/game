# 야간 개발 재개 — 2026-11-04

## 03:52 후속 실행 완료 — 이 절을 가장 먼저 읽는다

최신 상세 결과는 `NIGHT_RUN_20261104.md`다. 아래의 예약 대기/미완성 거점 공격/보라색 무늬 미해결 문장은 이번 실행 전의 이력이다.

- 지면에 남은 큰 보라색 곡선은 GroundTiles3D의 옛 오염 좌표가 원인이었다. 확장된 외곽 좌표로 지면 셰이더와 미니맵을 수정하고 실제 낮/밤 캡처로 확인했다.
- 전술 정지는 이제 적의 이동·공격과 시뮬레이션을 실제로 멈춘다. UI·카메라·명령 입력은 유지한다. 실제2배속 및 시계 중복 배율 방지, 옵션 창과 정지 상태 보존까지18/18 PASS.
- 마을 침공/마을 망령에게 거점 목표를 명시적으로 연결했다. 기존 적 피해량/주기를 유지한다. 거점400HP→Blender 파손→잔해/충돌 해제→중요 알림/전술 정지까지 구현했다. 실제 메인 씬 fixture19/19 PASS.
- 기본400HP 거점의 자연적 침공 영상 PASS: 정규 적3명, 성문 공격25회, 거점 공격50회, 거점0/400, 실패1회, 아직 밤. 약122.5초. 피해/위치 강제 변경 없음.
- 회귀 재실행: HUD108/108(네이티브 캡처 포함), baseline PASS, main마을/던전47/47, 기존전술PASS, 농장→자동밤→자연적진입25/25, 파손/건설89/89.
- 새 영상 `D:\game-art\ui_review_20261104\keep_defense_loop.mp4`, 마지막22초 `keep_defense_highlight.mp4`. 최종 캡처와 로그는 같은 폴더 및 `night_run_logs`에 있다.

일반 건물 전부의 파괴/생산 중단/수리, 영구 세이브, 부대 backend, 정예5명 편성 규칙, 실제 마법사·궁수 직업, 방어 실패 후 복구/재시작/엔딩은 아직 미완성이다. 한꺼번에 완료했다고 보고하지 않는다. 기존 중단된 직업 작업을 임의 재개하지 않는다. 이후 사용자 지시를 우선한다.

`GAME_DESIGN.md`, 기존 사용자 변경 보존. push/main 병합/유료 호출 없음. 이번03-52는 후속 실행 완료 후 앱 도구로 삭제했다(deleteStatus=deleted). 최종 Godot/Blender 렌더 프로세스 없음, 기존 blender-mcp 서버 보존. 새 실행 전 실제 프로세스와 최신 로그를 확인한다.

## 아래는 후속 실행 전 인계 이력

## 사용자 최신 지시

**최신 진행 요약(아래 초기 분석보다 우선):** 충돌ray+실제Enemy body sweep **6/6 PASS**, 확장지면/경계/던전분리/밤시간 **11/11 PASS**, 실제 농장 생산→자동Night→약840u 자연적 접근→성문 공격/파괴→진입 **25/25 PASS**. 최신코드는 지면2304², 평야Rect(-800,-550,1080,1100), westspawn(-940,18), northspawn(-18,-920), 낮/밤 각각180초, camera최소zoom0.15. 마지막baseline/main통합/전술회귀 재실행 중이므로 아래로그를 확인한다.

**최종 회귀도 완료:** baseline PASS, main통합47/47 PASS, task3dcmb0012 PASS. 최종로그들에SCRIPT ERROR/ERROR/FAIL없음. GAME_DESIGN.md변경없음. 새로운 평야 캡처 tools/capture_expanded_plains.gd 실행결과는 D:\game-expanded-plains-capture.log, 그림은 D:\game-art\ui_review_20261104\expanded_plains_day_1600x900.png / expanded_plains_night_1600x900.png. 이전56초방어영상은 추가확장 전이므로 최신플레이영상으로혼동금지.

**예약 시각:** 사용량 reset 표시는03:52:11 KST였으므로 일회heartbeat03-52를 **03:52:30 KST**로 갱신해 동일분 내에서 한도초기화직전실패를피한다. ACTIVE/COUNT1/현재threadId 확인. 예약이한도를우회하지않는다. 이후사용량90%근처면중단지점확인후예약재개에맡기되전체개발완료로보고하지않는다.

**마지막 캡처 검수/남은 시각 문제:** expanded_plains_day/night_1600x900.png 실제저장/확인. DAY원거리줌에서하단에하늘띠가보이던문제는카메라직교크기에맞춰시선방향거리조정으로해결했고scene min_zoom도0.15로통일했다. 포탈옛좌표에남던돌줄/안개/균열도포탈외곽좌표로옮겼다. 캡처에서 **마을서쪽에큰자색경계무늬**는아직남아있다. 다음실행에서GroundTiles/TownFill/포탈재질중원인을실제로확인하고검수하며이걸완전히정리됐다고보고하지않는다. 평야와충돌/게임루프검증은통과했지만미완성기능전부를완료하지않았다.

사용량91%확인후03:52재개를위해상태보존. 프로세스추가실행없으면중복하지않고이기록에서이어간다. 마지막expanded_world_3d_test에는원거리카메라4모서리groundray/중앙pick5검사를추가했으므로D:\game-expanded-world-test.log의최종결과를확인한다.

최종 expanded_world_3d_test **16/16 PASS**, 새캡처로그도ERROR없음. 로그사본은 D:\game-art\ui_review_20261104\expanded_world_logs. 일반 게임플레이 기능전부완료가아니라충돌/평야확장검증후다음기능단위로이어갈중단지점이다.

추가 수정 파일: building_dressing_3d.gd/CoreBuilding/TownFill 실제mesh충돌, world_coords/world_root/scenes/world3d, natural_world/map/minimap, dungeon_runtime, game_time, navigation_policy, scenes/farm_3d.tscn, tests/building_collision_3d_test.gd/expanded_world_3d_test.gd/town_defense_loop_test.gd.

확장세계의 이전0.5u navgrid는 polygon0 및 Ground-only 독립bake에서도 Godot crash가 발생했다. 0.75u grid로 이전맵과동일voxel수를 유지하고 물리radius1.0/bake보수radius1.5는 보존해 해결했다. main polygon19371, 실제농부/적path검증통과. 더큰Box로 작업장을막지않고 모델삼각형충돌을사용한다.

농장 WorkPoint/WorkPoint2가 새실제외벽안전에 너무가까워 z=-4→-6.5로 옮겼다. 기존생산/수확/반납수치보존. 테스트expected25는 자동밤이끝나기전도착검사1개추가, 접근시간한도는 실제거리/기존적속도+30초로계산한다. 실패를숨기기위한강제피해/이동없음.

최신로그: D:\game-building-collision-after.log, game-expanded-world-test.log, game-expanded-defense.log, game-expanded-baseline_3d_health_test.log, game-expanded-integration_main_village_loop_test.log, game-expanded-task3dcmb0012_test.log. 감사중간Godot crash로그 game-farm-nav-audit.log는 마지막실행정상로그로덮였고, 이전크래시실행도이기록에보존한다.

**남은 다음 작업:** 최종회귀/새평야capture결과확인→기획의핵심거점공격/방어실패루프 보완 또는사용자가선택한우선순위. 사용자선택응답없으면 실제플레이루프우선. 저장/직업/부대를한꺼번에선행구현하지않는다. 사용량85%확인후정리중, 예약03-52 ACTIVE. 현재실행중테스트/캡처프로세스와로그를확인해중복실행하지않는다.

1. 적이 건물을 뚫고 이동하는 문제 수정.
2. 맵을 **추가로 더 크게**, 포탈과 마을 거리를 더 벌리고 평야 확대. 이전 UI 작업의 spawn(-540,18)만으로 만족하지 않으며 지면 경계까지 키우라는 요청.
3. GAME_DESIGN.md / DESIGN_BRIEF_2026-10-26.md / 실제 코드를 비교해 부족하거나 미완성인 실제 플레이 루프를 보완. 미래 시스템을 임의로 수십개 선행 구현하지 않는다.
4. 사용 한도 소진 시 이 문서에서 이어서 오전03:52 재개. 현재대화 heartbeat **03-52** 생성 완료(일회 COUNT1). 실행 후 종료/삭제하고 완료하지 않은 개발을 완료로 보고하지 않는다.

우선순위 선택 질문을 보냈다: 마을운영·야간방어루프 / 마법사·궁수스킬 / 저장·불러오기. 이후 사용자 답변이 있으면 따른다. 답이 없으면 오류와 실제 플레이가 막히는 루프부터 수정한다. 이전 마법사·궁수 작업은 중단 지시가 있었으므로 무조건 재개하지 않는다.

## 환경 / 보존

- D:\game-wt\integration-v3, integration/v3-combat-village @ c01aad1 + 상당량의 기존 미커밋 작업.
- GAME_DESIGN.md 수정 금지, 파괴적Git/원격push/main병합 금지. PixelLab/유료생성 호출 금지. 사용자 기존 VFX/몬스터/공격모션 변경 보존.
- Godot: C:\Users\skfnx\AppData\Local\Microsoft\WinGet\Packages\GodotEngine.GodotEngine_Microsoft.Winget.Source_8wekyb3d8bbwe\Godot_v4.7.1-stable_win64_console.exe
- Python: C:\Users\skfnx\.cache\codex-runtimes\codex-primary-runtime\dependencies\python\python.exe
- Blender5.2.3: C:\Program Files\Blender Foundation\Blender 5.2\blender.exe
- 현재작업 사용량 확인74%(남은26%)에서 예약 생성. 예약이 사용 한도를 우회하지 않는다.

## 바로 전 완료 작업

UI_REDESIGN_REPORT.md / UI_REDESIGN_HANDOFF.md를 읽는다. 공통Theme/HUD/제작·고용창, 실전 건설5종, Blender40파손GLB/원본10blend, 성문HP/성벽HP200/일반건물표현API 연결.
이전 검증 UI108/108, 파손·지도89/89, main마을/던전47/47, 전술PASS, 자연야간방어24/24, baselinePASS. **아래 새 충돌 변경 이후 이 PASS를 재사용하지 말고 재검증한다.**
캡처/영상: D:\game-art\ui_review_20261104. Blender원본: D:\game-art\building_damage_20261104.

## 건물 관통 조사 및 수정 진행

- 적 이동은 move_and_slide, collision_mask31로 BUILDING을 포함한다. 마스크 무시/순간이동이 원인이 아니다.
- 생산시설 lowpoly외형 폭8~9.5u/깊이6.4~7.7u, 이전 collision은4×4 그대로였다. tools/audit_building_bodies_3d.gd와 D:\game-building-body-audit.log로 확인.
- 재현 tests/building_collision_3d_test.gd: 실제 외벽 삼각형과 높이1의 물리 ray를 비교. 수정전 lumberyard 7중6, quarry7중7, farm8중8 벽 충돌 누락, **0/3 FAIL** (D:\game-building-collision-before.log).
- scripts/building_dressing_3d.gd에 attach_solid_collision 추가. 실제 모델 mesh를 공유 ConcavePolygonShape3D로 캐시하고 BUILDING layer StaticBody/SolidCollision을 붙여 외형·물리·nav parsing이 같은 기하를 사용한다. 전면 바닥·처마·작업공간을 통째로 큰 Box로 막지 않는다. 기존 footprint Box/API는 보존.
- 위 helper를 생산시설 attach_model, core_building_3d.gd lowpoly모델, town_fill_3d.gd의 solid건물에 연결. 소품/나무/성문개폐/파손모델 자체에는 임의로 붙이지 않는다.
- 수정후 ray재현 **3/3 PASS**, 22개 ray 누락0 (D:\game-building-collision-after.log).
- **아직 실제 적 path우회, farmer생산과deposit, 전체main nav성능/배치/성문 회귀를 돌리지 않았다. 이걸 우선 검증한다.** Triangle collider가 농장 WorkPoint/SpawnPoint를 막는지 반드시 확인.
- 현재 main에 VillageComposition3D 인스턴스는 없다(extresource만존재). 그 스크립트의 visualonly집을 원인으로 가정해 불필요하게 수정하지 않는다. 실제 가옥은 TownFill3D다.

## 맵 확장 초기 분석 (위 최신 진행에 따라 구현/검증 완료)

- 현재 WorldCoords3D.WORLD_HALF_UNITS768, scenes/world3d.tscn 지면1536/경계±768. WorldRoot3D는 아직scene와상수자동동기화 없음.
- 제안: half1152(지면2304², 면적2.25배), 서쪽spawn(-940,18), 북쪽(-18,-920), 포탈은spawn보다서쪽14u. 확정수치가 아니며 실제 플레이거리/경로를 검증해 조정한다.
- world_map_layout_3d.gd VALLEY_SPAWNS는 **logical px** (world×8). 현재west(-4320,144),north(-144,-4240).
- natural_world_3d.gd: CLEARING현재Rect(-180,-180,360,360), 서쪽ridge x=-325와z±700이 평야를 차단한다. 중앙~서쪽평야를 넓히고ridge를외곽으로 옮기며 자원·길·나무와 내비게이션도 맞춘다. _forests/_rocklands bounds760, river770/820와세계경계 상수를 함께 정리.
- 자연지면은 이미5000² backdrop이지만 **물리 지면은1536²**다. 보이는바닥만확장한것을실제맵확장이라고보고금지.
- natural_world shader dead/p.x transition현재world기준대략-510..-240, 오염숲x[-725,-340],z±430. 포탈을멀리옮기고 보통평야를넓히려면 오염도외곽으로옮긴다.
- river mesh는z±1200까지있지만 collision/carve는±770까지만. 새경계에맞춰막히는강과두여울(z0,350)의일치를유지.
- minimap VIEW Rect(-640,-620,1120,1100), world_map_overlay river/ridge좌표도 확대/공용화 필요.
- dungeon_runtime ARENA_ORIGIN(0,0,1100)은half1152로확장시마을안에들어가므로 **WorldCoords3D.WORLD_HALF_UNITS+여유**로 이동시켜 분리. _arena_point helpers가이상수사용.
- **GameTime 기본낮60초/밤30초** (아직테스트용빠른시간). 지금도자연적먼거리적이도착하기전밤이끝나는심각한실플레이문제가있다. 이전동영상은auto_advance=false fixture였으므로통과를실제자동밤루프로오인금지. 새거리≈840u / enemy11.25u/s ≈75초 +gate파괴/전투여유. 기획의낮/밤길이를읽고실제자동밤루프가완료될시간으로조정/검증해야한다. 기획불명은조정가능한명시적설정으로기록한다.

## 남은 검증/진실 기록

- 검증이끝난수정부터문서/캡처갱신. 기존독립건설테스트task3dbld0014는HUD를읽지않는fixture에서도실패후nil루프라중지한기록이있다. 통과로둔갑금지.
- 최신게임기획과実코드감사보고서는2026-09-08의구현현황스냅샷이므로실제파일존재/동작을확인한다.
- 저장/스킬/부대기획중미정인수치를멋대로확정하지않는다. 부대장은별도고용확정, 부대backend미지원. Codex전투직업작업은사용자응답/최신우선순위에따른다.
