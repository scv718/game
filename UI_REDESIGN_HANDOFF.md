# UI / 플레이 공간 / 파손 표현 작업

## 최신 후속 실행 — 2026-11-04 03:52 이후

`NIGHT_RUN_20261104.md`와 `NIGHT_DEVELOPMENT_RESUME.md` 최상단이 아래 과거 기록보다 우선한다. 추가 확장된 지면2304²와 출현(-940,18)을 사용한다. 옛 오염 무늬를 수정했고 전술 정지/실제2배속, 거점 실제 내구도와 적 공격/붕괴/전술 정지/중요 알림을 연결했다. HUD108/108, 전술 시간18/18, 거점19/19, 마을·던전47/47, 자연적 성문 돌파25/25, 파손89/89와 baseline/기존전술이 실제 통과했다. 기본400HP 거점의 자연적 침공 영상도 PASS다.

최신 캡처/영상은 `D:\game-art\ui_review_20261104\`의 `day_*`, `night_*`, `expanded_plains_*`, `keep_defense_loop.mp4`다. 이전56초 `defense_approach.mp4`는 확장 전 이력 영상이다. 부대/실제 직업 스킬/진행 저장/일반 생산시설 파괴·수리/실패 후 복구는 미완성으로 유지한다. 이번 일회 예약03-52는 후속 실행 후 종료한다.

일회 예약03-52는 완료 후 앱 도구로 삭제 확인했다. 반복 예약을 남기지 않았다.

## 아래는 초기 UI 작업 이력

2026-11-04. 작업 위치 D:\game-wt\integration-v3, integration/v3-combat-village @ c01aad1 + 기존 미커밋 변경 보존.

## 사용자 최신 요청과 순서

1. PC용 다크 판타지 HUD 실제 적용. 참조 이미지는 스타일 참고이며 모바일식 큰 카드/두꺼운 패널을 줄인다.
2. 이어서 제작·용병 고용 UI 개선.
3. 포탈과 마을 사이를 넓혀 외곽 성벽·방어선 건설 공간 확보.
4. 테스트용 전체 에셋 나열 건설 목록을 실제 게임 시설/방어시설 중심으로 교체.
5. **Blender로** 성벽/건물의 100%, 70%, 30%, 0% 파손 모델과 무너진 성벽 제작 및 실제 연결.
6. 사용량이 거의 소진되면 한국 시간 오전 3:52에 현재 대화 재개 예약. 현재 예약은 아직 생성하지 않음(최근 사용량 53%로 소진 임박 아님). 필요해지면 예약 도구로 생성하고 확인할 것. 작업을 먼저 완료하면 불필요한 재개 예약은 만들지 않는다.

마법사/궁수 전투 로직 작업은 중단 상태. PixelLab 호출 금지. GAME_DESIGN.md 수정 금지. 원격 push/main 병합 금지.
부대장은 **별도 고용**으로 확정. 부대 backend와 출전 정예 5명 편성은 아직 없으며 가짜 부대/수치를 만들지 않는다.

## 적용한 변경

- scripts/command_theme.gd: 차콜/보라 그림자/낡은 금색, 얇은 경계, 버튼 상태, 체력바 공통 Theme.
- scripts/command_hud_3d.gd: 실제 자원 라벨 재사용 상단바, 시간/웨이브/적/성문/사기, pause/1x/2x, 기존 미니맵, 5개 용병 빠른 선택, 개별 집결/퇴각/방어 구역, 건물/성문 컨텍스트, 이벤트 접기/스크롤.
- scripts/hud.gd: 기존 HUD에 새 Control 부착, 기존 명령 controller/노드 및 label 연결 보존.
- 숫자키는 건설용 기존 입력을 보존하고 용병 선택은 **Alt+1~5**.
- 낮에는 부대·이벤트 목록을 기본 접음, 밤에는 펼침. 하단 메뉴와 카드 크기는 실제 최소 크기 기준으로 계산.
- 용병 슬롯은 첫 5명 빠른 선택임을 명시. 출전 인원 제한/편성 새 규칙은 구현하지 않음.
- ui/tavern_recruitment_ui.tscn / scripts/tavern_recruitment_ui.gd: 주민/용병 구분 고용 게시판, 스크롤, 초상화, 실제 고용 현황. 기존 고용 로직/후보/비용 보존.
- scripts/village_supply_ui.gd: 공통 Theme, 제작 목록을 가로형 재료 정보+행동 카드로 변경. 거래/제작 정합성 경로 보존.

## 검증과 캡처

- tests/command_hud_3d_test.gd: 실제 main scene, 5명 고용은 테스트 fixture에서 여관 정상 업그레이드 후 수행. 고정 예시 값은 제품 HUD에 넣지 않음.
- 이전 실행 COMMAND_HUD_ASSERTIONS=102/102, PASS (실제 포인터 pause, 3개 해상도 경계/주요 겹침, 낮→밤→낮, 실제 HP/집결/퇴각/성문, 기존 모달/건설 카탈로그, 실제 벌목장 배치/비용 포함).
- 최신 고용/제작 UI 변경 후 확장 테스트 실행 중. **이전 PASS를 최신 변경 PASS로 재사용 금지.** D:\game-ui-capture.log 확인.
- 기존 baseline_3d_health_test PASS. integration_main_village_loop_test 47/47 PASS. task3dcmb0012_test PASS.
- 기존 task3dbld0014_test는 HUD를 로드하지 않는 독립 fixture에서 카메라 stale-coordinate/경계 검사 실패 후 nil 성문 오류 반복. 해당 테스트 실행을 중지함. 통과로 보고 금지. D:\game-ui-building.log. 범위 밖으로 기존 테스트를 고쳐 통과시키지 말 것.
- 캡처: D:\game-art\ui_review_20261104\day_1920x1080.png, day_1600x900.png, day_1280x720.png, night_1920x1080.png, night_1280x720.png, inn_1280x720.png. 추가 recruitment/production 캡처 예정.

## 추가 적용 및 현재 검증

- 실제 적 출현 위치를 west(-540,18), north(-18,-530) world units로 확대. 마을 배치/건물 크기는 유지. 서문까지 약443u 접근로.
- 가까운 장식 포탈 제거. natural_world_3d.gd가 원거리 포탈을 별도 (-570,-210)로 다시 옮기던 코드도 공용 MapLayout3D 값으로 통일. world_map_overlay도 같은 좌표 사용.
- 미니맵 VIEW를 확대해 실제 포탈 포함. 카메라 min_zoom을0.25로 확대 전략 조망 지원, 기존 낮/밤 기본 줌/입력은 유지.
- 건설 기본 목록은 Production(벌목장·채석장·농장), Defense(성벽·성문) 5종. 실제 BUILD_COSTS 표시/차감. 장식·캐릭터·지붕·건물 에셋 나열은 기본 카탈로그에서 제거. 원본 파일/내부 배치 API는 보존.
- Blender 5.2.3 LTS 실제 실행 완료: 10종 ×4상태=40 GLB, D:\game-art\building_damage_20261104\blend 에10 .blend 원본. tools/build_damage_assets.py로 재현 가능.
- scripts/building_damage_visual_3d.gd 공통 표현. Gate3D 기존HP에4단계 연결, 개방/파괴 통로 기존계약 유지. Wall3D는HP200과 파손/잔해/0시충돌제거. 파괴된 방어시설 철거에 목재 환불0으로 중복 보상 방지.
- 일반8종 건물은 **set_visual_integrity(ratio) 표현 API**만 연결. 범위 밖 건물 공격AI/피해/파괴/생산 중단/수리 규칙을 새로 만들지 않았고 실제HP연결완료로 보고 금지.
- tests/building_damage_3d_test.gd 89/89 PASS (한 포탈/실제spawn위치/미니맵, 성문HP70/30/0, 벽 파손과0시충돌해제, 일반8종표현API, 실제건설5종/비용).
- 최종 공통 회귀: baseline PASS, integration_main_village_loop47/47 PASS, task3dcmb0012 PASS, **town_defense_loop24/24 PASS**. 실제 농장배치→고용→생산→자연적 적 이동→성문 공격→파괴→마을 진입 검증. 확대된 spawn에서도 통과.
- 고용/제작 UI 최종검사108/108 PASS, 실제캡처갱신. 기존 모달의 z_index50으로 새HUD 위에 표시, 고용 정원 부족 비활성, 실제autoload에서5명고용하는 fixture로 일치시킴. D:\game-ui-capture.log.
- 파손 실물 캡처 tools/capture_damage_gallery.gd → D:\game-art\building_damage_20261104\damage_gallery_1.png, damage_gallery_2.png (실제 GLB 렌더). 이 갤러리는 런타임 PixelView 없이 에셋 검수 전용.
- 실제방어전영상완료: defense_approach.mp4(56.37초1152×64830fps), defense_highlight.mp4(마지막16초). 적3명100u이상자연이동, 성문공격25회, DEFENSE_APPROACH_RESULT=PASS. 강제이동/피해/파괴없음.
- 최종보고 UI_REDESIGN_REPORT.md와 Obsidian07 UI와 방어선 작업.md. 캡처/로그는 D:\game-art\ui_review_20261104. 현재사용한도여유로3:52예약은생성하지않음.

## 최초 분석 포인트 (위 완료 내용이 우선)

- Blender 5.2 설치 확인: C:\Program Files\Blender Foundation\Blender 5.2\blender.exe. 사용자의 Blender 제작 요구를 실제 bpy 실행 + .blend/.glb 산출물로 수행. 아직 Blender 작업 시작 안 함.
- MapLayout3D.VALLEY_SPAWNS west(-2580,144), north(-144,-2544) 는 logical px, WorldCoords3D 1/8 변환. 외곽 world bounds ±768 units.
- world_content_3d.gd는 위 실제 spawn 위치 뒤14u에 DistantPortal 생성.
- village_composition_3d.gd는 별도로 _build_frontier_dressing에서 **(-175,0,0)** 장식 포탈 생성. 실제 포탈과 장식 포탈 중복이 가까운 포탈 원인일 수 있음. 최신 요청에 맞게 한 소스로 정리하고 실제 적 스폰/route/미니맵 일치 확인.
- minimap_3d.gd VIEW 현재 Rect2(-268.5,-256.5,516,495), 실제 원거리 포탈조차 화면 밖. 확대 시 같은 좌표원 사용 필요.
- building_placement_3d.gd _discover_additional_catalog_assets는 Pixel Buildings/Buildings/Defense/Castle Parts/Market/Environment/Characters까지 전체 에셋 노출. 사용자 요청대로 기능 있는 시설과 방어시설만 기본 카탈로그로 정리. 기존 데이터/배치 API 보존.
- Wall3D에는 HP 없음, Gate3D에는 current_hp/max_hp/take_damage/breached 기존 경로 있음. TownWall3D는 장식벽의 staticbody와 실제 Gate3D를 별도로 생성. 새 파손 표현이 장식만인지 실제 파괴인지 분리해 연결해야 함.
