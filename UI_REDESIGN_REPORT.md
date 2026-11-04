# UI 및 방어 공간 적용 보고 — 2026-11-04

이 보고서는 첫 UI 적용 시점의 기록이다. 이후 사용자 요청에 따른 더 큰 맵/평야, 건물 충돌 수정과 최신 검증은 NIGHT_DEVELOPMENT_RESUME.md 및 CURRENT_GAPS_20261104.md를 우선한다. 아래56초 영상은 추가 맵 확장 전 기록이다.

적용 프로젝트: `D:\game-wt\integration-v3`, `integration/v3-combat-village`.
기존 미커밋 코드·에셋을 보존했으며 원격 push/main 병합은 하지 않았다. `GAME_DESIGN.md` 변경 없음. PixelLab 및 유료 생성 호출 없음.

## 화면과 기능

- 공통 Theme: 짙은 차콜/보라 그림자, 낡은 금색, 1px 테두리, 일관된 hover/선택/비활성/체력바. 새 비트맵 생성 대신 기존 아이콘과 캐릭터 시트를 재사용했다.
- PC 지휘 HUD: 압축된 상단 자원·시간·웨이브·적·성문 합산HP·위협·사기, 실제 pause/1x/2x. 기존 자원 Label과 갱신 경로를 재사용했다.
- 용병 5개 빠른 선택, 이름/레벨/실제 직업/현재HP/FSM 상태/실제 외형. 기존 건설 숫자키를 보존하고 `Alt+1~5`로 선택한다. 선택 강조와 미니맵 방어 지점 표시.
- 선택별 컨텍스트: 용병 개별 집결/퇴각/방어 구역, 건물 선택, 실제 성문HP와 개폐. 전체 집결/퇴각/집중 공격은 기존 전술 controller로 위임.
- 부대/이벤트 영역은 접기 가능. 낮은 기본 접힘, 밤은 펼침. 이벤트는 실제 phase/wave/DeathLedger/성문 위험 상태에서 생성하며 최대40건을 스크롤한다.
- 기존 미니맵 재사용. 기존 주점/여관/물자/건설/지도/원정/기록부/메뉴 진입을 유지했다. 모달은 HUD 위에 표시하고 기존 월드 클릭 차단을 유지했다.
- 주점 고용 화면: 주민/용병을 구분한 카드, 실제 roster/여관 정원, 용병 초상화, 고용됨/정원 부족 비활성. 기존 후보·고용 비용·단일 등록 규칙은 유지했다.
- 제작 화면: 공통 Theme, 가로형 재료/보유량 정보+제작 버튼, 한글 음식명, 실제 재고 부족 비활성 및 기존 제작 트랜잭션.

## 외곽 방어 공간과 건설

마을 건물 크기와 내부 배치는 유지하고 기존 넓은 월드의 외곽 접근로를 활용하도록 출현 지점을 확장했다. 지면 전체 크기를 무작정 늘린 변경은 아니다.

- 서쪽 출현: world `(-540,0,18)`, 포탈 `(-554,0,18)`. 서문까지 약443u 접근로.
- 북쪽 출현: world `(-18,0,-530)`.
- 마을 가까운 장식 포탈을 제거했다. 자연 환경 코드가 별도 위치로 옮기던 원거리 포탈도 공용 좌표를 사용하도록 정리했다. 월드맵과 미니맵은 실제 출현 위치를 반영한다.
- 카메라 최소 줌0.25로 전략 조망을 허용했다. 기존 낮/밤 기본 줌, 이동 및 선택 경로는 유지한다.
- 기본 건설 목록은 벌목장/채석장/농장/성벽/성문 5종이다. 장식·캐릭터·지붕 조각·무료 에셋 나열은 제거했다. 기존 원본 자산과 내부 배치 API는 삭제하지 않았다.
- 목재 비용은 실제 `BUILD_COSTS`에서 표시/차감한다. 기능 없는 중복 핵심 건물/미래 시설은 기본 목록에 넣지 않았다.

## Blender 파손 모델

실제 Blender **5.2.3 LTS**를 실행해 기존 8종 건물 Visual을 기반으로 파손 변형과 성벽/성문을 제작했다.

- 10종 ×4단계 =40 GLB. `assets/production/damage_states/` 및 manifest.json.
- 편집 원본10개: `D:\game-art\building_damage_20261104\blend\*_damage_states.blend`.
- 원래 형상을 유지하는100%, 부분 절단/파손70%, 지붕 붕괴/벽체 잔존30%, 석재·목재 잔해0%.
- 성문: 기존 실제HP에 자동 연결. 개방 상태는 문을 숨기고, 파괴 상태는 통로를 열면서 잔해를 남긴다. 방향과 실제 문 크기에 맞춰 재생한다.
- 건설 성벽: HP200, 4단계 표현, 0에서 충돌 shape 제거 및 기존 debounced navigation 갱신. 파괴된 방어시설 철거는 목재를 환불하지 않는다.
- 일반 건물: `Building3D.set_visual_integrity(ratio)`로 외형을 전환한다. **일반 건물의 공격 대상 선정·HP·생산 중단·파괴·수리 규칙은 아직 구현하지 않았다.** 표현 준비와 실제 전투 규칙 연결을 혼동하지 않는다.

## 미지원 범위

부대장 별도 고용은 확정된 기획이지만 부대 roster/편성/부대 명령/부대별 사기 backend는 없다. 부대 영역은 빈 상태 및 비활성으로 구분한다. 현재5개 용병 슬롯은 첫5명 빠른 선택이며 실제 출전5명 편성 제한을 새로 구현한 것이 아니다.

개별 스킬/쿨다운/마나/포션 조건 편집/수리·주둔은 미지원이다. 동작하는 척하는 버튼이나 가짜 수치를 넣지 않았다. 핵심 거점HP도 기존 시스템이 없어 성문 합산HP와 구분했다. 보류 중인 마법사·궁수 전투 로직과 상위 스킬 수치는 변경하지 않았다.

## 실제 검증

| 검사 | 결과 |
| --- | --- |
| command_hud_3d_test | **108/108 PASS**, native 캡처 포함 |
| building_damage_3d_test | **89/89 PASS** |
| baseline_3d_health_test | **BASELINE_3D_RESULT=PASS** |
| integration_main_village_loop_test | **47/47 PASS** |
| task3dcmb0012_test | **PASS** |
| town_defense_loop_test | **24/24 PASS** |
| 실제 방어전 영상 fixture | **PASS**, 적3명 자연 이동100u 이상, 성문 공격25회 |

UI 테스트는1920×1080/1600×900/1280×720 경계, 주요 패널 겹침, 실제 포인터 pause, Alt+3, 낮→밤→낮, 실제HP, 집결/퇴각, 성문 개폐, 모달 클릭 차단, 고용 중복 방지, 실제 제작, 메인 장면 건설/1회 차감을 확인한다. 검증용 용병/자원은 테스트에서 기존 고용/여관/재고 API로 준비했으며 제품 HUD에 고정 예시 값을 넣지 않았다.

**실패도 별도 기록:** 기존 `task3dbld0014_test`는 새 HUD를 로드하지 않는 독립 fixture에서 stale camera-coordinate/경계 검사 실패 후 nil 성문 오류가 반복돼 중지했다. 이 테스트는 PASS로 보고하지 않는다. 실제 main 장면 건설은 새 UI 검사와 town_defense_loop에서 별도로 통과했다.

## 실제 캡처와 영상

폴더: `D:\game-art\ui_review_20261104\`

- day_1920x1080.png / day_1600x900.png / day_1280x720.png
- night_1920x1080.png / night_1280x720.png
- recruitment_1280x720.png / production_1280x720.png / inn_1280x720.png
- expanded_approach_1280x720.png / defense_live_1280x720.png
- defense_approach.mp4: 실제 게임56초, 1152×648, 30fps. 생성·명령은 기존 API를 사용했고 적 이동/피해/성문 파괴를 강제하지 않았다.
- defense_highlight.mp4: 위 영상의 마지막16초.

에셋 실물 렌더: `D:\game-art\building_damage_20261104\damage_gallery_1.png`, damage_gallery_2.png. 게임 화면 캡처와 구분되는 에셋 검수 장면이다.

## 변경 파일

- UI: scripts/command_theme.gd, command_hud_3d.gd, hud.gd, tavern_recruitment_ui.gd, village_supply_ui.gd; ui/tavern_recruitment_ui.tscn.
- 방어 공간/지도: scripts/world_map_layout_3d.gd, village_composition_3d.gd, natural_world_3d.gd, minimap_3d.gd, world_map_overlay.gd, camera_controller_3d.gd.
- 건설/파손: scripts/building_placement_3d.gd, game_settings.gd, building_3d.gd, gate_3d.gd, wall_3d.gd, building_damage_visual_3d.gd; assets/production/damage_states/.
- 검증/제작 도구: tests/command_hud_3d_test.gd, building_damage_3d_test.gd; tools/export_damage_sources.gd, build_damage_assets.py, capture_damage_gallery.gd, capture_defense_approach.gd.
- 이 보고서, UI_REDESIGN_HANDOFF.md 및 D:\game-notes 최신 기록.

기존 enemy_actor/mercenary_actor/VFX 등 미커밋 변경은 이번 작업 이전부터 있던 별도 작업이며, 이 변경 목록과 섞어 일괄 커밋하지 않았다.
