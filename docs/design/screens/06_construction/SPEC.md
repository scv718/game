# 06 · 건설 UI / UI-UX v0.2
상태: 검토용 초안. 기준 integration/v3-combat-village. 공통 DESIGN_SYSTEM.md, 01_hud_day, 02_hud_night, 05_operations 연계.

## 실제 목록과 비용
현재 BuildingPlacement3D._discover_additional_catalog_assets()의 카탈로그는 마을 4 / 생산 2 / 방어 7, 총 13개다. 주점·여관·대장간·길드 등 기존 시설의 신규 건설은 이 목록에 추가하지 않는다. 광산(quarry)은 BUILD_COSTS 및 API에 남아 있으나 카탈로그에서 제거되었다. 기존 채석장 운영은 작전판/시설 UI를 사용. Cuteskull/pixel 장식 경로 역시 현재 목록에는 노출하지 않는다.
| 카테고리 | 이름 / ID | 비용 | 조건/동작 |
|---|---|---|---|
| 마을 | 민가 / house | 목재 20 | 민가 수용량 +2명 |
| 마을 | 흙길 / road_dirt | 무료 | 시작점과 끝점 지정 · 외형 전용 |
| 마을 | 돌길 / road_stone | 석재 1/4유닛 | 거리 4유닛당 석재 1 · 외형 전용 |
| 마을 | 건물 옮기기 / move | 무료 | 기존 건물을 집어 이동 · 취소 시 원위치 |
| 생산 | 벌목장 / lumberyard | 목재 10 | 목재 생산 시설 |
| 생산 | 농장 / farm | 목재 10 | 농장 및 경작지 공간 필요 |
| 방어 | 목책 / town_wall | 목재 10 | 체력 200 · 성벽 구간 연결 |
| 방어 | 돌 성벽 / stone_wall | 목재 10, 석재 40 | 체력 400 · 건축 길드 Lv.3 및 채석장 광부 |
| 방어 | 감시탑 / watchtower | 목재 30, 석재 10 | 일반병 또는 궁수·마법사 1명 |
| 방어 | 횃불대 / torch | 목재 5 | 야간 조명 반경 10유닛 |
| 방어 | 바리스타 / ballista | 목재 30, 석재 20 | 돌 성벽 위에 설치 · 야간 자동 공격 |
| 방어 | 성벽 (소형) / wall | 목재 2 | 기존 16px 소형 성벽 · 연속 배치 |
| 방어 | 성문 / gate | 목재 5 | 기존 성문 · 연결 방향 자동 판정 |
소형 성벽 이름의 '(소형)'은 기존 wall과 TownBuilder3D의 town_wall을 구분하기 위한 UI 제안이며 ID/규칙 변경 아님. 강화 목책은 신규 건설 카드가 아니라 기존 목책 선택 → 보강. 민가 +2는 수용량이며 일반병 +2 즉시 생성이 아님(시설 일꾼/감시탑 차감, 훈련장 상한).

## PC 화면 구성
1600×900 기준 우측 하단 고정 패널 W420, H 최대 630 (상단/하단 HUD와 겹치지 않음). 마을/생산/방어 3탭, 검색(신규 제안), 세로 목록(썸네일 40×40, 이름/효과/비용/잠김 사유). 썸네일은 기존 모델/픽셀 에셋을 재사용하되 렌더 비용 캐시; 아이콘/텍스트 fallback. 잠김과 자원 부족을 별도 표기. 돌 성벽 연구는 잠겨도 표시한다. 배치 카드 선택 후 목록을 접고 하단 중앙 compact strip으로 전환; 월드 공간 확보. 기존 카메라 및 좌표 변환 유지. 1280×720에서는 목록/상세 독립 스크롤, 최대 높이 clamp. 건물 선택창은 건설창과 동시 표시하지 않도록 제안.
상단 자원 표시와 카드 비용 연동, 배치 모드에 현재 단가/총액(길)/건설 가능 여부/실패 이유/조작을 표시. 기존 ghost 색 유지: TownBuilder3D 파랑/빨강, 스냅 하늘색; BuildingPlacement3D 초록/빨강. 색 외에 상태 텍스트 사용. 실제 ghost는 엔진 API가 결정, 별도 UI가 판정하지 않는다.

## 모드 및 조작
- B 건설 목록, G 이동. TownBuilder3D.MODES 항목은 begin(id), 기존 lumberyard/farm/wall/gate는 BuildingPlacement3D 경로 유지. UI 두 개의 mode를 동시에 활성화하지 않는다. 현재 B를 열면 _set_active(true)로 이전 건물 ghost가 활성화될 수 있어 목록 탐색 중에는 실제 배치 입력을 차단하는 구조로 개선 제안. 선택 후에만 배치 mode 진입.
- 건설 낮 전용 정책은 TownBuilder3D.begin 및 _unhandled_input에 명시. 기존 BuildingPlacement3D에는 동일한 주야 가드가 확인되지 않았다. 밤에 공통 카탈로그를 조회만 가능하도록 하는 것은 신규 UX 정책 제안이며, 레거시 실제 제약은 개발 시 확정. 바로가기 1/3/4/5의 우회도 검증한다.
- 좌클릭 배치, 우클릭/Esc 현재 mode 취소(옵션 메뉴 열지 않음). R은 TownBuilder3D 민가/감시탑/이동 중 집은 건물 90°, 목책/돌 성벽 45°. 횃불대/바리스타/길에는 회전 버튼 없음. 기존 wall/gate 등 레거시 R은 회전이 아니라 철거 토글. 성문 방향은 _gate_direction_at/_snap_gate 자동. 철거 mode를 회전과 혼동하지 않게 명시. 철거 가능 대상 walls_3d/gates_3d만; 파괴된 벽/문 환불 0, 그 외 해당 목재 비용 반환. 임의 건물 삭제 금지.
- 민가/목책/돌 성벽/감시탑/횃불대/바리스타 및 길은 TownBuilder3D의 mode 유지/실제 반환 계약 사용. 레거시 벌목장/농장은 성공 후 종료, 소형 성벽/성문은 연속 배치. 민가 배치 시 실제 variant 및 footprint 사용.
- TownBuilder3D는 0.5유닛 스냅, 성벽 길이 12유닛, 연결 스냅 거리 4/각도 30°; BuildingPlacement3D는 WorldCoords3D 논리 격자. 단일 격자로 임의 통합 금지. 농장은 경작지 footprint도 검사.
- 길은 2회 클릭(시작/끝), 최대 80유닛, 길이 >1, 돌길 비용 ceil(length/4). 완료 끝점을 다음 시작점으로 유지. 지면 외형만, 길찾기 효과 없음. 실제 미리보기 길이/비용 표시.
- 바리스타는 Ballista3D.can_mount 및 TownBuilder3D.ballista_segment_at 확인; 돌 성벽 위 유효 자리에만. 임의 길드 레벨 요구 추가 금지. 감시탑/성벽 수비대는 별도.
- 이동: 무료, pick_movable → lift → drop; 실제 충돌 및 bounds 확인. R 90°, 취소 시 원래 transform 복원. 이동 가능한 실제 대상만 허용. 내구도/업그레이드 상태 유지 및 nav 재계산.
- 소모는 성공 시 기존 API가 담당. UI에서 먼저 차감하지 않는다. 기존 일부 경로의 선차감/실패 롤백은 QA 항목, 특히 현재 목록에 없는 cuteskull 벽 선차감 경로를 이번 UI에서 노출하지 않는다.

## 해금, 수리, 업그레이드
EngineerWorks3D: 기본 건설은 길드 불필요. Lv2 강화 목책 해금(길드 업그레이드 목재40/석재10), Lv3 석공 기술(목재60/석재60). 돌 성벽 신규 건설/목책→돌 성벽은 Lv3 + 채석장 광부 필요. 길드 파괴 후 레벨 해금은 유지; 광부 필요 조건은 여전히 검사. 건축 길드 UI는 14번에서 별도 설계.
선택 건물 우하단: 이름/현재 HP/최대 HP/수리 및 실제 지원 업그레이드. 목책 HP200→강화 HP300(목재15, Lv2), 돌 성벽 HP400(전환 석재35/목재5, Lv3 및 광부). 건설 비용과 전환 비용 분리. 수리/재건은 SiegeTarget3D.repair_plan/repair_cost/rebuild_cost, 낮에만. 전체 수리 또는 가능한 부분 수리 HP와 실제 비용, 재건 추가 비용 분리. 예시 목책 HP100/200 → 완전 수리 목재6(12×0.5). 실제 데이터 재계산; 일반/강화/석재 정책은 해당 API 참조. 업그레이드 실패 사유 표시, 미지원 시설 버튼 금지.
실제 연동: BuildingPlacement3D._on_catalog_item_pressed/_refresh_catalog_locks/_is_valid_position/_try_place_at/mode_changed/feedback; TownBuilder3D.begin/cancel/preview_state/click_at/road_cost; EngineerWorks3D.build_block/reinforce_block/stone_block; CommandHUD._repair_section/_refresh_context 및 SiegeTarget3D.

## 검수 및 시안 범위
HTML: 13항목 검색/탭, 비용 및 잠김, 길드 레벨/광부/주야 가정 변경, 배치/회전/철거/길 2단계/이동 취소, 자원 차감, 수리 및 목책 업그레이드 비교 로컬 데모. 그리드, 자원, 건물 위치는 임시이며 실제 충돌/월드/연구 저장/건물 생성과 연결되지 않는다. 연구 레벨 스위치는 검수용이며 무료 연구 UI가 아니다. SVG는 건설 카탈로그와 배치 모드 각각 정적 시안.
QA: 13개 노출/광산 제외, 길드 Lv2/3/광부 0, 길드 파괴, 자원 0, 낮→밤 중 취소, B/G/Esc/R 및 레거시 바로가기 충돌, 성벽 스냅/연결/회전, 바리스타 적합 자리, 농장 경작지, 길 길이/비용/실패, 이동 취소 transform/내구도 복원, 소형 성벽/문 환불, 부분 수리 및 재건, UI 입력 전파, 1280×720/1600×900/1920×1080. 실제 Godot 코드 변경/실행/브라우저 검증 없음. 기존 개발 브랜치 병합하지 않음.
