# 07 · 주점 및 용병 고용 / UI-UX v0.2
상태: 검토용 초안. 분석 기준 integration/v3-combat-village. DESIGN_SYSTEM.md 및 03_mercenary/04_squad와 연계.

## 설계 방향
기존 주점 내부 공간, 따뜻한 조명, 바텐더, 앉기/마시기/먹기/대화 모션을 보존한다. 주점은 월드 HUD와 구별되는 장소 방문 경험이며, 관리 UI만 공통 녹회색 스타일을 사용한다. 모든 후보를 카드로만 대체하지 않는다. 내부 보기(캐릭터 선택)와 고용 게시판(수치 비교)을 동등한 진입점으로 두고 같은 후보 ID/선택/고용 상태를 공유한다. 별도 무료 일꾼 후보는 노출하지 않는다.

## 화면 구조
1600×900 기준 전체 화면. 상단 H52: 주점 이름, 일차, 현재 주점 레벨, 남은 후보 수, 여관 보유/상한, 골드, 나가기. 낮 방문 중 GameTime 정지 표시. 본문 좌측 가용 영역에 실제 배경을 16:9 비율로 정렬하고, 우측 W390~420 독립 패널을 확보한다(기존 오른쪽 오버레이가 좌석을 가리지 않도록 하는 개선). 실제 texture rect와 좌석 위치를 동일 좌표로 변환. 원본 512×288 PNG를 nearest, 현재 bg_rect의 2배 상한을 기본 유지하되 여백을 활용한다. 본문 하단 후보 이름/직업/등급 바로 선택 버튼은 보조 동선(신규 제안). 좌석 클릭 시 동일 ID 선택; 빈 곳 클릭/상세 닫기. 패널: 이름, 실제 초상, 등급·직업·고유 속성, HP/공격/간격/지상 사거리/감시탑 기본 사거리, Lv1/5/10 스킬 설명(스크롤), 부대장 예상 효과. 비용과 고용 버튼은 스크롤 밖 하단 고정.
게시판: 같은 헤더/상세 패널. 좌측 표는 후보별 이름·등급·직업·속성·HP·공격·사거리·가격, 행 선택. 3~5명 규모이므로 무한 검색/리롤/가챠 연출은 넣지 않는다. 이미 고용된 후보는 게시판에서 고용됨 상태, 내부에서는 제거. 선택 유지 및 내부/게시판 전환 시 시간 재개 깜박임 방지. 선택 상세에는 보유 용병용 장비/룬 장착 기능이 없음.
1280×720에서는 내부 배경을 가용 폭에 맞추고 상세 본문만 스크롤, 고용 버튼 항상 노출. 1920×1080에서 픽셀 밀도 과확대 금지. 기존 seat_plan/act_for/_layout, 바텐더 가림, 좌우 반전, 프레임 재생, 배경 shader 유지.

## 실제 후보 및 고용 규칙
- MercCandidates.today(tree): 날짜, 주점 레벨, 마을 규모, game_seed 및 소유 외형을 사용. 기본 후보 수=2+주점 레벨(3/4/5); 풀 고갈 시 적을 수 있음. 이미 고용한 동일 ID 차단. 고정 외형 등급(LOOK_GRADES), 미지정 캐릭터는 굴린 등급, 등급 풀 부족 시 다른 등급/직업 fallback. 현재 레전더리 고정 캐릭터 없음. 확률 표시는 가중치를 실제 최종 등장 확률로 오인시키므로 이 UI에서 제외. 날짜가 같아도 레벨/마을 규모 변경 시 결과 변경 가능; 정확한 동일 날짜 영구 고정으로 단정하지 않음.
- TownScale3D: 서 있는 민가 0/10/20/35채 = 촌락/마을/읍/도시. 주점 레벨 및 마을 단계에 따라 고등급 가중치 개선. 주점 업그레이드는 CoreUpgrades(목재40/골드20, 목재80/골드50); 내부 화면은 현재 레벨과 설명만 표시, 실제 건물 선택 UI에서 업그레이드.
- 고용 비용: 일반20, 레어40, 유니크70, 에픽110, 레전더리160골드. 후보 데이터 c.cost/max_hp/attack_damage 그대로 사용. 직업별 HP 보정은 MercenaryData.class_hp 및 RANGED_HP, 공격 간격 CLASS_INTERVAL. 고유 속성은 ElementSkills3D.element_of_look(c.look). 후보 전투 스킬은 slot_ids(element,grade)와 SKILLS/UNLOCK_LEVELS 사용. 슬롯 없는 무속성은 RangedSkills3D.SKILLS 또는 힐러 치료(공격력×1.5) / 기본 공격. 후보 표시 계산을 위해 to_mercenary를 호출하지 않는다(외형/고용 등급 등록 부수효과).
- 지상 기본 사거리 궁수30, 마법사17, 힐러14유닛. 감시탑 기본 공격 궁수34/마법사24; 속성 스킬 감시탑 발동 reach는 현재 TOWER_RANGE(24). 기존 info_text가 모든 감시탑 사거리를 24로 표시하는 불일치 개선. 힐러는 감시탑 불가.
- 부대장 예상 효과: SquadRoster3D.GRADE_BONUS 및 LEADER_BONUS_STEP, 주점 Lv1 기준 HP+10/15/20/25/30%, 공격+1/2/3/4/5; 주점 레벨당 +10%p/+1. 주점 Lv2의 실제 예상 보너스 포함. 고용만으로 정예 5명 또는 부대장 자리를 보장하지 않는다.
- 여관 상한 InnCapacity.get_mercenary_capacity(레벨별 4/8/12, 현재 최대 1채). 보유 수는 기존 고용 경로의 MercenaryRoster.get_count()로 표시하되 add_mercenary가 get_alive_count()를 검사하는 차이 확인 필요. 사망자의 수용량 처리 정책은 이번 UI로 변경하지 않는다. 고용 전후 실제 데이터 재조회. 고용 후 기본 서쪽 방어 구역, 역할 자동 분류는 SquadRoster3D.
- 고용 버튼: 이름/비용/골드 잔액/정원 예상 → 확인(신규 UX 제안). TavernRecruitmentUI.hire_candidate(id) 단일 호출, 중복 입력 잠금, 실패 이유/선택 유지, 성공 시 좌석 제거·잔액/정원 갱신. 현재 hire_candidate는 골드 spend 이후 add_mercenary 반환을 검사하지 않으므로 원자적 고용/실패 환불 검증 필요. candidate ID 및 당일 후보 재검증, 서비스 기준 오류 표시. 실제 UI만 성공을 가정하지 않음.
- 낮 시간 정지/나가기 이전 배속 복원: TavernInteriorUI.open/close. Esc는 확인창→선택 해제→주점 종료. 현재 HUD 야간 고용 버튼은 비활성이나 hire_candidate 자체에 명시적 주야 가드가 없어 서비스 차단 및 모든 진입점 검증 필요. 야간 진입 차단은 설계 제안. 기존 게시판 open의 시간 정책과 통합 시 단일 pause ownership 보장.

## 구현 연결
TavernInteriorUI._candidates/refresh/seat_plan/act_for/_add_character/_layout/select/_show_info/hire_block/hire; TavernRecruitmentUI._rebuild_merc_candidates/hire_candidate; MercCandidates.today 및 grade/name/CLASS_LOOKS; MercSprite3D.sheet_path/portrait_region; ElementSkills3D.slot_ids; InnCapacity; CoreUpgrades; TownScale3D; SquadRoster3D. 03 용병 상세 공통 카드/스킬 UI 재사용(후보는 읽기 전용). 08 여관은 실제 보유/상한 업그레이드 담당.

## 시안 및 검수
HTML은 실제 repo 배경 및 네 용병 스프라이트 시트(세오/카일은 sit PNG, 레나/피오는 첫 idle 셀 fallback)를 base64로 내장한 독립 파일. 실제 좌석 JSON의 좌표 중 네 곳 사용. 바텐더, shader 및 애니메이션은 데모 미구현(실제 게임은 유지). PNG를 새로 생성하지 않음. 예시 12일차, 주점 Lv2, 마을 민가14, 여관 Lv2, 보유6/8, 골드160, 레나/세오/피오/카일 후보. 캐릭터 이름·고정 등급·직업·속성·기본 능력치·비용은 코드 기준이나 이 조합은 실제 오늘 후보가 아니라 예시. 고용 확인, 후보 비교, 잔액/정원 차감, 고용 완료/정원 부족·골드 부족, Esc 취소를 로컬 상태로 데모. 신규 후보 생성/시간 진행/실제 저장 미연동.
QA: 후보 0/3/4/5, 중복 외형/ID, 풀 고갈, 레벨/마을 단계 변경, 소유 상한/골드 부족, 고용 실패 및 중복 클릭, 스킬 해금, 긴 문구/스크롤, 좌석 hitbox/가림/nearest, 키보드 포커스, 1280×720/1600×900/1920×1080, 시간 복구 및 야간 접근. SVG는 실제 배경/스프라이트 기반 정적 시안. 실제 Godot 코드 변경 없음; 브라우저 실행 및 게임 테스트는 별도.
