# 14 · 건축 길드 및 연구 / UI-UX v0.2

상태: 검토용 초안. integration/v3-combat-village 실제 코드 기준. DESIGN_SYSTEM.md, WORKFLOW.md, 06 건설, 05 작전판 연계.

## 화면 책임 및 진입
건축 길드(svc_engineer)는 기존 공병소 ID 유지. CommandHUD._engineer_window(건물 선택)에서 현 레벨/해금/성장/수리 제공. 별도 ShopInteriorUI 매핑과 engineer/engineering 내부 PNG 경로는 확인되지 않아 다른 상점처럼 실내 화면을 만들지 않는다. 기존 월드 선택창에서 공통 관리창을 여는 UX 제안. 1120×640 중앙 관리창, 주간 HUD 위, 시간 정지 추가 없음. 탭: 기술 발전 / 방어시설 비교. 기술 레벨과 현재 건설 가능 상태 분리, 상단 자원과 채석장 광부 배치 여부/길드 상태, 3단계 진행 카드, 선택한 단계의 효과·조건·비용·다음 성장 버튼. 실제 업그레이드만 실행. 개별 건설/보강/수리는 06 카탈로그 및 기존 선택 건물에서 처리. 05 작전판/채석장 진입 안내. 별도 연구 큐/연구 포인트/분기 기술/시간 소모/임의 신규 건물 해금 추가 금지. 벽 모델은 실제 GLB(front_stakes.glb, wall_straight.glb) 사용하도록 명세; SVG/HTML은 렌더링을 하지 않고 구분 가능한 개념 도식과 실제 목재·석재 PNG만 사용.

## 실제 기술 계약
EngineerWorks3D.find/level_of/guild_level/BUILD_LEVEL/build_block/reinforce_block/stone_block/stone_production/upgrade_block/upgrade. 길드 노드 부재 시 guild_level=0, Lv1 기본. 길드와 무관한 기존 기본 건설 유지. BUILD_LEVEL은 stone_wall 한 항목뿐.
| 단계 | 효과 | 성장 비용 |
|---|---|---|
| Lv1 | 기본 건설 (길드 없이도 가능) | 기본 |
| Lv2 | 기존 목책 보강 해금 | 목재40 석재10 |
| Lv3 | 석공 기술, 돌 성벽 신규 건설/전환 | 목재60 석재60 |
누적 성장 비용 목재100 석재70. Lv3 성장 자체에는 광부가 필요하지 않다. stone_production은 site_quarry_3d 그룹의 유효 Workplace3D에 QUARRY_SITE.miners_of(q)가 비어 있지 않은지 검사(실제 석재 tick/생산속도/시설 파괴는 별도 확인 없음). 광부가 없으면 Lv3 연구는 완료됐어도 돌 성벽 신규 건설 및 전환 제한. 길드 파괴 후 노드/레벨이 유지되면 기존 해금 유지, 업그레이드만 정지. 노드가 완전히 없어지면 레벨0이므로 영구 해금의 저장/로드/삭제 정책은 별도 검증. 최고 레벨/파괴/자원 부족/낮 전용 사유 표시. 낮 제한은 HUD _upgrade_engineer_selected 및 TownBuilder3D.begin 경로, EngineerWorks3D.upgrade 자체에는 없음. _pay 개별 spend 반환 미검사, 원자적 트랜잭션 및 중복 입력 QA. UI 선차감 금지.

## 방어시설 비교 (실제 수치)
| 형태 | 최대 HP | 신규 건설 또는 보강 | 완전 손실 수리 기준 | 재건 추가 비용 |
|---|---:|---|---|---|
| 목책 | 200 | 목재10 | 목재12 | 목재8 |
| 강화 목책 | 300 | 기존 목책 +목재15 | 목재12 | 목재8 |
| 돌 성벽 | 400 | 신규 목재10 석재40 | 목재6 석재30 | 목재10 석재25 |
SiegeTarget3D.REINFORCE_COST, WALL_UPGRADE_COST, PALISADE_REPAIR/REBUILD, STONE_WALL_REPAIR/REBUILD. 목책(강화 여부와 무관)→돌 성벽 목재5 석재35; Lv2 보강 선행 필수 아님. 강화는 최대HP 증가만큼 현재HP 증가(기존 손실 절대량 유지). HP100/200 → HP200/300 또는 HP300/400. 파괴된 목책은 재건 후 전환. 수리 금액은 repair_cost의 손실률×표 기준 올림(최소1), 완전 재건은 재건 추가 비용과 수리 비용 합산. 돌 성벽 완전 재건 목재16 석재55, 목책/강화 목책 목재20. 실제 가진 자원으로 부분 수리하는 repair_plan은 기존 06의 계약 유지; 이 화면 비교값은 전체 수리 비용만, 실행 UI 아님. 바리스타는 돌 성벽 위 유효 자리 필요, 별도 길드 연구라고 표시하지 않음. 기존 목책·감시탑·기본 도로 등 실제 카탈로그를 임의 재분류하지 않음.

## 구현 및 QA
선택 건물 확인 후 EngineerWorks3D.upgrade(works) 단일 호출. 성공 후 실제 레벨 및 원장 재조회, _refresh_context, BuildingPlacement3D._refresh_catalog_locks와 TownBuilder3D.build_block 유지. 길드 상태/광부 배치 변동 시 해금 상태를 갱신; '해금'과 '비용 및 배치 가능'은 독립. 성장 확인창은 신규 UX. 수리/건설 버튼의 실제 경로는 기존 관리 UI로 연결, 시안은 안내만. 시설 부재/파괴, Lv0~3, 광부0/1+, 자원 부족, 밤, 최고 단계, 다중 spend, 월드 클릭 전파, 해상도 및 키보드 검수.
예시 Lv1, 목재150 석재100, 광부0, 목책 HP100/200. HTML은 성장/확인/실시간 자원 및 해금, 비교 탭, 검수용 광부/파괴/시설 존재/주야 스위치. 목책 전환/수리 미리보기만 제공(실제 원장이나 건설 연결 없음). SVG 기술 발전/비교 2종. 순수 로직 17개 통과, 브라우저 DOM/렌더링, Godot 및 3D 모델 렌더 미수행. 개발 브랜치 수정 없음.
