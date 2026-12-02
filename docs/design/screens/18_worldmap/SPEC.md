# 18 · 월드맵 / UI-UX v0.2
기준 integration/v3-combat-village. DESIGN_SYSTEM / 16 원정 준비 / 17 던전 진행. 실제 개발 브랜치 수정 없음.

## 진입과 책임
ui/world_map_overlay.tscn (CanvasLayer 12), scripts/world_map_overlay.gd, scenes/main_3d.tscn, project.godot world_map=M. M/Esc/닫기 유지. 지도는 정착지·지형·랜드마크 및 탐사 지역 조회와 정찰 시작만 담당. 카메라 이동/줌/전투/건설/원정 편성/새 영지 해금/정찰 취소 추가 금지. 원정 준비는 기존 P/회관. 발견 완료 후 P 안내(직접 이동 버튼 미구현). 기존 지도 열기/닫기에 시간 정지 호출 없음. GameSettings locale 유지.

## 레이아웃
1440×900 예시, 중앙 1160×705, 52px/57px HUD 사이 clamp. 좌측 정사각형 지도와 범례, 우측 지역 목록(신규 접근성 보조), 지역 상태/발견물/행동 버튼/실패 이유. 지도 클릭 및 목록 선택은 동일 select_region. 미선택/미발견/탐험 중/발견 완료 구분. _handle_map_click 좌표변환과 실제 region bounds 유지, 아이콘/목록 클릭은 동일 ID 호출; 빈 지도 클릭 선택 해제. 지도 라벨 충돌 우선순위 정찰 > 카메라 > 정착지 > 기타 랜드마크. 저채도 팔레트, 1px 테두리. 실제 지형 기존 procedural draw 사용, 외부 이미지 없음. SVG는 코드 기반 도식, 실제 전체 지형/카메라 렌더 아님. 우측 스크롤 및 1280×720/1920×1080 검수 필요. HTML 고정 SVG viewBox 축소형으로 실제 반응형 스크롤 미구현.

## 실제 좌표 및 불일치
WorldCoords3D.WORLD_HALF_UNITS=1152(3D 전체 2304×2304 units), PX_TO_UNIT=.125, X 동/Z 남. 2D ±1536 logical px. MapLayout3D outer=3.78 및 FortressLayout3D.spread 적용. 정찰 ne_dungeon은 ExplorationManager가 WorldMap.NE_DUNGEON_CANDIDATE(1060,-1300 logical px) 직접 사용, bounds ±90 logical px. 3D 정찰 중심 (132.5,-162.5) units. 확장 NE_DUNGEON_CANDIDATE 랜드마크는 outer(1060,-1300)→약 (546.4,-659.8) units. 두 위치를 별도 표시, 실제 3D 던전 입구와 통합 수정은 별도 QA. map_to_world/world_to_map에 동일 좌표 원점·패딩·비율, 3D 역변환 후 /PX_TO_UNIT, Rect2 최대 경계 제외. 현 overlay의 MapContainer 오프셋 정합 검증 필요. 경계 테스트는 논리 좌표 직접 검증, 변환 경계 부동소수점 오차는 추가 QA. 지형 서쪽 오염/산맥/개울/서쪽 포탈 기존 수식, 숲/채석/왕도/정착지/농경지 MapLayout3D 조회값. 북/동/남 SpawnCandidate를 전부 활성 포탈로 표기하지 않음(북 균열 후보·동 왕도·남 이벤트 후보). 성문 anchor는 실제 성문과 차이 있어 시안 제외. 카메라 사각형 예시, 실제 _get_camera_ground_rect_3d()의 지면 투영 AABB 표시, 맵 bounds clip. 좌표 불일치 개발 메모는 실제 플레이 화면에서 제거.

## 실제 정찰 계약
ExplorationManager 등록 지역 1개 ne_dungeon(북동쪽 던전), base_risk=3(0~5 참고 데이터, 실제 피해/성공 확률 아님), duration=45초 기본값. UNKNOWN→EXPLORING→DISCOVERED. 발견 시 dungeon_entrance/safe_approach 추가 및 ne_ruins 미등록 시 DungeonManager.create_dungeon. 추가 보상/지역/퀘스트 없음. get_progress 및 exploration_started/region_discovered. 직접 start_exploration은 UNKNOWN만 허용, 비용/용병/낮 가드 없음. GameTime 배율 적용, 밤 전환 리셋 없음, 정지 시 진행 정지. 직결 ETA=(1-progress)*duration 게임 초, UI 자체 시간·차감 금지.
WorldMapOverlay는 ScoutDispatchManager root/group 존재 시 dispatch_scout 우선, 없으면 직접 start_exploration. project.godot autoload와 main_3d.tscn에 ScoutDispatchManager 인스턴스 미확인(동적 추가 전체 미검증). 직결 기본 시안, 파견 조건부. ScoutDispatch는 살아있는 전체 용병 자동 편성, 실패 get_dispatch_error, can_dispatch는 지역/중복 검사, 실제 용병 가드는 dispatch 검사. 실패 표시 신규 UX. ExpeditionManager 기본 구간 45초씩(개별 설정 우선), OUTBOUND에서 region 0%, EXPLORING 동기화, RETURNING 진입 시 발견 처리(귀환 완료 아님). 파견 ETA를 45초로 단정 금지. 정찰 비용/위험 전투/수동 편성/취소 미지원. 16 원정 준비의 미발견 정찰은 직접 경로, 파견 경로 통일 QA.

## 산출물 및 검수
SVG 3종과 독립 HTML 동일 render() 사용. 12일차 낮 1배속 예시. 정찰 시작/상태 갱신/지도 클릭·목록/닫기 M Esc, QA 5초 진행/배속/주야/초기화/파견 모형. 파견 예시 고정 45초씩, 실제 용병/실패/원장 미연동. 발견 등록은 실제 계약에 따른 안내, mock features만 변경. 순수 함수 19개 통과. 브라우저/Godot 미실행. 외부 이미지 없음. 저장 복구/locale/실제 좌표 정합/동적 파견 등록/시간 진행 검수 필요.
