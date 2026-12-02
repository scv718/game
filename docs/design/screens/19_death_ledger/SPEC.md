# 19 · 사망 기록부 / UI-UX v0.2
기준 integration/v3-combat-village, DESIGN_SYSTEM, 03 용병 상세, 13 룬, 17 원정 결과. 실제 개발 브랜치 수정 없음.

## 책임 및 동선
scripts/death_ledger_view.gd, ui/death_ledger_view.tscn, ui/hud.tscn 및 ui/hud_3d.tscn에 인스턴스 확인. L(death_ledger)/Esc/닫기 유지, 열 때 재조회, 시간 정지 호출 없음. 현재 좌측 소형 Label 목록을 읽기 전용 기록 열람 화면으로 확장하는 제안. 별도 사망 처리·부활·정화·기록 삭제·룬 회수 버튼·강제 망령 소환 없음. 17번 원정 결과는 이번 원정 결과, 19번은 ledger 누적 사망 기록.

## 레이아웃
1440×900 예시, 중앙 1160×700, HUD 사이 clamp. 기존 소형 비모달 UI 대신 상세 열람 창 제안(야간 전술 조작을 가릴 수 있어 Esc/닫기 명확, 실제 시간 정책 유지). 상단 전체/대기/귀환/종료 집계는 전체 records 배열 기반, get_death_count()는 자동 ID counter이므로 직접 사용 금지. 좌측 기록 목록(유형/상태/검색 신규 UI), 우측 선택 상세, 하단 영구 사망 안내. 이름/직업/record_id/source_uid 검색, 최신 사망일/phase/record_id 안정 정렬. 동일 이름도 record_id 기준. 필터 후 선택 유지 또는 첫 행, 빈 상태. 실제 구현 목록은 독립 ScrollContainer 및 긴 이름 ellipsis, 상세 독립 스크롤, 1280×720/1920×1080, 접근성/포커스 검수. HTML은 4건 고정 예시/고정 SVG viewBox, 실제 스크롤·반응형 미구현. 초상은 16번에서 확인된 실제 용병 시트 3종 재사용, 미기록 fallback; 실제 구현은 metadata.sprite_look 및 MercSprite3D.portrait_region 사용. 적 초상은 미기록 fallback. 공통 1px 테두리, 저채도 팔레트, 상태 텍스트 병기.

## 데이터 계약
DeathLedger.get_all_records/get_record는 snapshot 복사본. get_category()는 category 우선, 없으면 source_kind. MERCENARY/ENEMY만 eligible, 동명 허용/source_uid 중복 및 is_ghost 재귀 차단. 현재 wave 몬스터는 FirstEncounterSpawner3D.records_death=false, 일반적인 킬 카운트로 해석 금지. DungeonExpedition._kill은 용병 기록 및 died_in metadata 저장, 현재 패널 전투는 적 사망 기록 생성 경로 확인되지 않음; 별도 DungeonRuntime EnemyActor3D는 실제 lethal 경로 가능. 일반병 기록 상세 경로 이번 미검증; 사용자 설계의 모든 생명체 귀환과 구현 범위를 구분. 예시 적 1건은 가능한 ledger ENEMY 형태이며 실제 패널 던전 기록 발생 주장 아님.
사망 당시 display_name/class_or_type/level/max_hp/attack_damage/attack_interval, death_day/phase. 실제 사망 원인/공격자/계급/정확한 장소 문자열은 스키마에 없으므로 단정 금지. metadata.died_in 있으면 던전명, 없으면 위치 기록 유무(0,0은 실제 원점과 미기록 구별 불가); 논리 좌표 원시값은 개발자 검수용. move_speed 단위 경로 불일치 가능성이 있어 표시 제외. 사망 당시 stat은 현재 망령 최종 능력치 아님. metadata.runes는 쉼표 구분; Runes3D.is_rune/name_of로 유효 ID 매핑, 없는 필드는 미기록, 빈 문자열은 없음. 원래 장비 loadout 저장 API가 있지만 실제 mercenary_actor_3d/dungeon_expedition은 original_mercenary_data 미전달, 전체 장비/스킬 계승 표기 금지. 룬을 strip하여 기록하고 GhostActor3D가 적용/사망 시 VillageResources.add로 드롭 시도; 실제 입고 여부를 기록이 보장하지 않으므로 회수 완료/수량 확정 금지. GhostSpawnMix는 apply_runes 이후 attack_interval/move_speed 재대입하므로 효과 계승 수치 QA. 이름/외형/원거리 공격 메타와 공격 수치는 코드에서 재사용, UI에는 원본 기록으로 표시.

## 귀환 상태
PENDING=귀환 대기(후보, 날짜 미확정); ACTIVE=귀환 기록(ledger 활성, 현재 존재 여부와 다름); RESOLVED=귀환 종료(resolved_day, 되돌릴 수 없음). DeathLedger는 eligible_day 기본 death_day+1이나 현재 GhostSpawnMix._refresh_queue는 eligible_day 필터를 하지 않음. 아군 PENDING 전부 우선 시도, 기타는 max_ghosts_per_night 기본1; spawn 실패 시 PENDING 복구. 다음 웨이브/예정일 확정 표기 금지. DAY cleanup은 queue_free 후 ACTIVE 유지; ACTIVE를 현재 생존/현장 출현이라고 단정 금지. 실제 살아 있는 망령 확인은 별도 ghosts_3d 그룹/source_record_id/alive 대조(신규 조회 UX; HTML의 liveIds는 검수용 예시). RESOLVED는 GhostActor3D._record_death→ledger.resolve, 원래 사망한 용병은 복귀하지 않음. 상태 변경 record_status_changed/record_added 구독, 열 때 다시 읽기, 안정 ID 선택/스크롤, 현재 actor 확인은 주기 갱신 제안. 21번 후속 확인: SaveGame3D.capture/_capture_ledger 및 apply/_apply_ledger는 records, next_id, originals 저장·복원 경로를 제공한다. 실제 저장/복원 실행 검증은 미실행.

## 결과물
ledger.html, ledger.svg, ledger-empty.svg, SPEC.md, TESTS.md. 같은 render 함수, 예시 카일/세오/피오/해골병 4건, 실제 세이브 아님. HTML 검색/유형/상태/선택/닫기 L Esc, 별도 검수 버튼(빈 기록, 상태 변경, actor 존재, 조회 실패, 초기화). 검수 상태 변경은 fixture만 변경, 실제 조작 아님. 검색 입력은 상단 HTML 검수 바에 배치(실제 설계는 목록 내부). 순수 로직 20개 통과. 브라우저/Godot 및 실제 초상 크롭/렌더링 미검증. 실제 런타임 신호/저장/일반병/던전 적/귀환일 및 cleanup 불일치 QA.
