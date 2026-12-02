# 09 · 주방 및 요리 / UI-UX v0.2

상태: 검토용 초안. 기준 integration/v3-combat-village. DESIGN_SYSTEM.md, WORKFLOW.md 적용. 07 주점 및 08 여관과 공통 창 구조 사용.

## 화면 책임 및 진입
주방은 보유 재료 → 조리 → 음식 재고/인구 소비 현황 확인 담당. 식재료 거래는 10 시장/식료품점, 원정 음식 장착은 16 원정 준비. 기존 ShopInteriorUI의 svc_kitchen, kitchen.png, kitchen.json, 점원, 스튜 솥, ambience shader, 낮 입장 시간 정지/나갈 때 이전 배속 복원 유지. 스튜 솥 및 점원 양쪽 모두 VillageSupplyUI.open_section("cooking") 호출. 생산 HUD의 전체 물자 창 진입도 유지. 상세 창 닫기는 내부 화면으로, 내부 나가기는 마을로. 내부에서 열 경우 pause ownership은 ShopInteriorUI만 담당. 전체 물자 창에서 직접 열면 기존 시간 동작 유지. 주야 제한은 HUD 기존 정책; 직접 접근/서비스 가드는 검증 필요.
카탈로그에서 주방을 신규 건설하거나 업그레이드/요리사 배치/자동 생산/대기열/다량 제작하는 기능은 추가하지 않는다. CookingProduction은 timed driver를 갖지만 VillageSupplyUI._ready에서 set_enabled(false), 현재 조리는 _on_cook → craft_recipe 1회. CoreUpgrades에도 주방 레벨 없음. UI의 1회 조리 버튼만 실제 경로와 연결한다.

## PC 레이아웃
1600×900 기준 내부 전체 화면의 좌측 570px에 기존 512×288 주방 배경을 1~2배 nearest로 표시, 스튜 솥/점원 히트박스는 kitchen.json 정규화 좌표 사용. 우측은 920px 내외 제작 창. 직접 생산 진입 시 배경 없이 같은 제작 창을 중앙 표시. 상단: 오늘 필요 포만감, 보유 포만감, 완성 요리 수량; 단위 분리. 좌측 하단 재료 보관함(6종), 최근 실제 소비 tick. 우측 제작 창: 전체(신규 편의 필터)/간식/식사/연회, 실제 아이콘, 조리법 이름, 등급, 재고 및 조리 가능 상태. 중앙 목록 330px, 상세 나머지. 선택 후 재료별 현재/필요, 조리 전→후, 음식 재고 +1, 생재료 효율 대비 결과 포만감. 재료 부족/보관 한도 사유와 1회 조리 버튼을 하단 고정. 화면 1280×720 및 1920×1080에서 독립 스크롤, 긴 문구, 닫기/키보드 포커스 및 클릭 전파 검수. 별도 상점 일러스트 신규 생성 없음.
기존 음식 등급별 별 개수 대신 '일반/레어' 표시(모바일 가챠식 장식 제거). 조리 버튼만 비활성, 부족한 조리법도 선택·비교 가능. 재료의 실제 아이콘이 없으면 이름으로 표시. 시안에는 확인된 고기/곡물/약초 및 음식 PNG 5종, 주방 배경 사용. 실제 점원/애니메이션은 기존 Godot 화면에 유지하되 시안에서는 생략하고 JSON 좌표에 작업대/점원 라벨만 표시.

## 실제 레시피
| 이름 | 분류 | 등급 | 재료 | 결과 포만감 | 생재료 합 |
|---|---|---|---|---:|---:|
| 구운 고기 | 간식 | 일반 | 고기2 | 6 | 4 |
| 든든한 스튜 | 연회 | 레어 | 고기1, 곡물2 | 10 | 4 |
| 당근 수프 | 간식 | 일반 | 당근2, 약초1 | 7 | 2 |
| 사과 파이 | 간식 | 일반 | 사과2, 곡물1 | 8 | 3 |
| 달빛버섯 스튜 | 식사 | 레어 | 달빛버섯1, 당근1, 곡물1 | 12 | 2 |

CookingRecipes.RECIPE_DEFS 및 RAW_EFFICIENCY, RecipeData.get_raw_efficiency, VillageSupplyUI.recipe_category 사용. 모든 출력 1개. herb/mooncap은 RAW_EFFICIENCY에 없으므로 생재료 효율 0(직접 식용 아님). 든든한 스튜 buff={kind:pre_battle,scope:morale,strength:1} 메타데이터만 확인. 실제 PopulationConsumption과 MoraleSystem3D에 적용 경로 확인되지 않음. '사기 효과 메타데이터 · 실제 적용 미확인' 표시, 공격 버프나 사기 +1 확정 표기 금지.

## 실제 소비 및 재고
project.godot의 PopulationConsumption autoload: DAY 진입마다 1회, WorkerRoster.get_count + MercenaryRoster.get_alive_count, 인당 2 포만감. 배치 Worker는 중복 합산하지 않음. 일반병/성벽 궁수 별도 합산하지 않음(현재 소스에 없음). '다음 아침 예상 필요량'은 현재 인구×rate, 다음 날 확정값 아님. last_tick의 day/demand/consumed_cooked/consumed_raw/shortage/state를 표시; 실제 소비 전에는 '기록 없음'. consumed_*는 개수, shortage/demand는 포만감. 요리 우선, 부족 시 생재료, 그래도 부족하면 shortage 기록; 기아 피해/사망 자동 처리 확인 안 됨. 현재 실제 인구 소비는 VillageResources.FOOD_DEFS 삽입 순서(요리: stew→구운 고기→든든한 스튜→당근 수프→사과 파이→달빛버섯 스튜, 생재료: berry→apple→carrot→crop→meat) 사용. 별도 MealConsumption 클래스의 등급/효율 우선 순서는 이 실제 경로와 다르므로 적용됐다고 표시하지 않음.
총 포만감은 FOOD_DEFS 각 재고×효율 합산. 원재료/요리 각각 개수 표시. HUD._food_total은 FOOD_DEFS를 합산한 다음 CookingRecipes.RAW_EFFICIENCY의 meat/crop/carrot/apple을 재합산하므로 해당 재료 중복 집계. HUD의 식량 숫자와 포만감 예측 동일시 금지; 추후 raw/meal 분리로 수정 검토. 기존 레거시 stew/berry가 있으면 소비 예측에 포함(조리 목록에는 없음). 원정에 할당된 음식/실제 이후 소비는 원장 상태와 원정 서비스에 따라 변동.
조리 가능 판정: VillageResources.has/get_amount/get_capacity 및 MAX_AMOUNT. VillageSupplyUI._can_exchange → _on_cook → CookingProduction.craft_recipe → apply_transaction(inputs,credits). 재료/저장 한도 부족 시 원장 무변경. UI 차감 선처리 금지. _action_busy, changed/capacity_changed, action_completed로 실제 재고 새로 읽기. 생산 결과와 오류(_finish) 표시. CookingRecipes.craft의 별도 spend 경로는 이 UI에서 호출하지 않음. 신규 배치/일괄 생산 계약 금지.

## 시안 및 검수
kitchen.html: 실제 배경/음식 PNG 내장, 좌석 대신 솥/점원 위치 클릭, 조리창 열기/닫기, 분류/목록 선택, 실시간 재료와 출력, 1회 조리, 포만감 예상, 저장 한도/재료 부족 검수 스위치. 실제 씬/소비 tick/시간/원정 연결 없음. 예시 주민4+용병4=8명, 필요16, 재고 포만감56, 완성 요리3개. 실제 last_tick 미연동이므로 기록 없음. 소비 미리보기는 순수 함수로 예측만, 원장 차감하지 않음. kitchen.svg: 동일 예시 정적 시안(구운 고기 선택). 실제 Godot 점원 배치 및 애니메이션 미검증.
TESTS.md: HTML에 삽입한 동일 순수 함수 9개 검증. 브라우저 렌더링/DOM/Godot 미실행. 추가 QA: 재료0, 저장한도0, 연속 클릭/트랜잭션 busy, 재료/음식 신호 동기화, locale, 탭/선택 유지, 마지막 tick 기록, 원정 및 소비 동시 발생, 시간 복원, 모든 진입점, 1280×720/1600×900/1920×1080. 개발 브랜치 변경 없음.
