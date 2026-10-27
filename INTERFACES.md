# 마을팀 · 전투팀 공용 계약

기준일: 2026-10-26 (Asia/Seoul). 확인한 소스: `main`의 `74485ad15544465b3d1bf0c07adc276783334569`.

이 문서는 신규 개발의 공용 인터페이스와 소유권 기준이다. 기존 V3/V4 큐·상태 파일은 과거 이력으로 보존한다. `GAME_DESIGN.md`는 수정하지 않는다. 이 계약 커밋은 게임 기능을 구현하거나 검증 완료를 선언하는 커밋이 아니다.

2026-10-27 `ai/village` 구현 현황: 경제 거래·생산/식량·장비 재고에 이어 여관 농부 관리·실제 목재 결제·구매/판매·전용 물자 UI가 구현됐다. 여섯 행동 테스트는 총 203/203이며 3D baseline도 PASS다. 아래 기준 소스 설명은 계약 당시 기록이고 현재 구현은 9~13절을 참조한다. 다른 브랜치는 구현 커밋 반영 여부를 확인한 뒤 호출한다. 메인 초기 마을 누락, 기본 상점 가격, 메인 UI 연결, 물류·저장은 남아 있다.

## 1. 소유권과 수정 경계

| 영역 | Codex: 마을·경제팀 | Claude: 전투·용병팀 |
| --- | --- | --- |
| 수량형 재고 | 골드·목재·석재·재료·식량·포션 재고, 자원 API | 조회·소비·보상 요청의 호출자 |
| 경제 | 가격·고용 비용 데이터, 결제·환불·구매·판매 | 용병 고용 요청, 용병 생성·명단 등록 |
| 장비 | 개별 아이템 생성·소유·재고·귀속 기록 | 장비 정의·장착 규칙·해제·능력치 계산 |
| 음식 | 재료·레시피·등급·생산·인구 식량 소비 | 원정 선택, 용병 버프 적용·해제 |
| 포션 | 재료·제조·재고 | 장착 설정, 자동 사용 판정·효과·전투 상태 |
| 생산·마을 | 주민 고용·작업자·시설·건설·물류·업그레이드·마을 UI | 전투에 필요한 물자 공급 계약의 소비자 |
| 전투 | 전투 보상으로 들어온 재고의 일관된 반영 | 용병·AI·전술·웨이브·위협·망령·던전·보상 결정·전투 UI |

- `scripts/village_resources.gd`의 소유자는 Codex다. Claude는 별도 골드·재료·포션 저장소를 만들지 않는다.
- `scripts/mercenary_data.gd`, `scripts/mercenary_roster.gd`, `scripts/mercenary_roster_3d.gd`, 전투·던전·망령 코드는 Claude가 소유한다. Codex는 그 구현을 직접 변경하지 않는다.
- `scripts/game_time.gd`, `scenes/main_3d.tscn`, `project.godot`, 공용 HUD(`scripts/hud.gd`, `ui/hud_3d.tscn`), 저장·불러오기 기반은 통합 단계에서만 수정한다.
- 주점·여관 UI는 주민과 용병을 함께 관리하는 기존 파일이다. Codex는 주민 영역, Claude는 용병 영역을 담당하며 공유 레이아웃 변경 전 조율한다. 새 전용 UI는 독립 파일로 만들고 연결은 통합 시 수행한다.
- `scripts/inn_capacity.gd`는 Codex 소유지만 용병 수용량 조회 계약을 보존한다. `scripts/potion_data.gd`는 공용 데이터이므로 재료 변경은 Codex, 전투 효과·조건 변경은 Claude가 담당하고 같은 정의의 변경을 조율한다.
- 계약 변경은 기존 호출 호환성을 우선한다. 신규 함수는 구현·행동 검증·공유 커밋이 확인된 뒤에만 상대 팀이 호출한다.

## 2. 현재 존재하는 자원 API

소스 확인: `scripts/village_resources.gd`. 런타임 위치: `/root/VillageResources`.

| 실제 선언 | 현재 동작 |
| --- | --- |
| `get_amount(resource_id: String) -> int` | 미등록 ID는 0. `_amounts`에서 조회한다. |
| `add(resource_id: String, amount: int) -> void` | 0 이하 입력은 무시. 양수는 추가하지만 설정된 용량 때문에 전량 반영되지 않을 수 있다. 성공 여부·실제 반영량을 반환하지 않는다. |
| `has(resource_id: String, amount: int) -> bool` | 현재량과 요청량의 비교. 음수 입력 검증은 없다. |
| `spend(resource_id: String, amount: int) -> bool` | 부족하면 false, 아니면 차감 후 true. 현재는 음수 입력으로 재고가 늘어날 수 있어 호출자가 반드시 차단해야 한다. |
| `get_capacity(resource_id: String) -> int` | 제한 없으면 -1. |
| `set_capacity(resource_id: String, capacity: int) -> void` | 음수면 제한 해제. 재고량을 즉시 보정하는 함수는 아니다. |
| `changed(resource_id: String, amount: int)` | 자원 변경 시그널. 두 번째 인자는 증감량이 아니라 변경 후 총량이다. |

호환성을 위해 기존 네 함수의 이름·인자·반환형을 유지한다. 호출자는 `_amounts`, `_capacities`를 직접 변경하지 않는다. `get_resource_amount` 등의 기존 별칭을 제거하지 않지만 새 호출은 위 표의 기본 이름을 사용한다.

**현재 API가 보장하지 않는 것:** 여러 자원의 일괄 처리, 실패 시 자동 복구, 중복 요청 차단, 전량 지급, 저장·불러오기, 재진입에 대한 트랜잭션 정합성. `has` 다음 `spend`를 여러 번 호출하거나 `add` 후 무조건 성공 처리하는 것만으로 이 보장이 생기지 않는다.

### 자원 ID

- 화폐 ID는 정확히 `gold`로 통일한다. 별도 `GoldManager`, 지갑 변수, `money`/`coin` 별칭을 만들지 않는다.
- 현재 초기 원장은 `wood: 0`, `stone: 0`이고 `get_amount("gold")`도 0이다. 시작 골드 100, 고용비, 판매가 등은 아직 확정·구현된 값이 아니다. 과거 테스트의 기대값을 생산 밸런스로 채택하지 않는다.
- `crop`, `meat`, `herb` 등 기존 재료 ID와 던전 테이블의 `arcane_dust`, `ghost_essence`를 재사용한다.
- 포션 재고 키는 기존 `PotionCraftService.STOCK_PREFIX`를 따라 `potion:<potion_id>`다. 예: `potion:healing_potion`.
- 개별 옵션이 있는 장비 인스턴스를 수량형 자원 ID로 저장하지 않는다.

## 3. 신규 경제 호출 계약

아래는 공용 계약 당시 정한 호출 규약이다. 현재 ai/village의 실제 구현과 검증은 9절에 기록한다. 계약 파일만 반영한 다른 브랜치에 서비스가 존재한다고 가정하지 않는다.

예정 위치: `scripts/village_economy.gd`, `VillageEconomy` 서비스. 생성 시 기존 VillageResources를 주입하며, 새 전역 autoload를 상대 팀이 임의로 가정하지 않는다. 서비스 수명과 양쪽 호출부 연결은 통합 단계에서 확정한다. 거래 완료 기록은 경제 소유자 한 곳에서 관리하고, 서비스 재생성으로 동일 요청의 중복 실행이 가능해져서는 안 된다.

```gdscript
hire_mercenary(request_id: String, mercenary: MercenaryData, gold_cost: int, roster: Node) -> Dictionary
grant_dungeon_rewards(run_id: String, entries: Array) -> Dictionary
```

공통 반환 형식:

```text
{ "ok": bool, "code": String, "request_id": String, "applied": bool }
```

- `ok=true, code="committed", applied=true`: 이번 호출에서 처음 완료했다.
- `ok=true, code="already_committed", applied=false`: 같은 식별자·같은 요청의 완료 결과다. 추가 차감·지급·등록을 하지 않는다.
- `ok=false, applied=false`: 실패 또는 미완료. 실패 이유는 `invalid_request`, `insufficient_stock`, `capacity_exceeded`, `registration_failed`, `request_conflict`, `busy`로 구분한다. 등록된 성공 기록과 동일 ID로 다른 내용을 요청하면 `request_conflict`다.
- 음수 비용, 음수·0 보상 수량, 빈 식별자, 잘못된 항목은 변경 전에 거부한다. 비용 0은 무료 고용이며 지급 함수에 음수 보상을 전달해 차감으로 사용하지 않는다.
- 같은 성공 요청은 반복되어도 재실행하지 않는다. 미완료 요청은 같은 내용·같은 ID로 재시도할 수 있지만, 이미 적용한 일부를 다시 반영해서는 안 된다.
- 트랜잭션 중 `await` 또는 서로 다른 거래의 재진입으로 부분 상태가 확정되지 않게 한다. 신호 구독자의 재진입도 검증 대상이다. 구현 방식은 최소한으로 유지한다.

### 용병 고용의 결제·등록

1. Claude가 생성·등록할 후보를 제공한다. 비용은 Codex가 관리하는 가격 데이터에서 가져온 값만 사용한다. 후보 가격·시작 자금의 수치는 별도 밸런스 결정이며 이 문서는 임의 금액을 정하지 않는다.
2. 경제 서비스가 비용·잔액·중복 요청을 검증한다. 명단 중복·용량 검사는 Claude 소유의 roster 계약을 사용한다.
3. 경제 서비스가 `gold` 결제와 `roster.add_mercenary(mercenary)` 성공을 한 거래로 묶는다. `add_mercenary(mercenary: MercenaryData) -> bool`, `get_mercenary(mercenary_id: String) -> MercenaryData`는 현재 실제로 존재한다. `get_mercenary_data`는 기준 소스에 없다.
4. 등록이 거절되면 골드는 거래 직전의 값으로 정확히 복구되고 새 용병은 등록되지 않아야 한다. 단순한 `add("gold", cost)` 환불은 용량 제한 때문에 전액 복구를 보장하지 않으므로, 경제 소유자가 복구까지 보장한다.
5. 고용 성공 한 번당 결제·등록도 한 번이다. UI나 전투팀이 비용을 추가로 차감하지 않는다. 이미 존재하는 용병을 새 요청 ID로 다시 고용해도 결제되면 안 된다.

경제 서비스 구현 전에는 기존 무료 고용 경로를 유료 고용으로 임의 전환하지 않는다. 호출 대상 roster는 통합 시 정한다. 현재 `MercenaryRoster` autoload와 3D scene 소유 roster의 병존을 해결하지 않은 채 둘 다 등록하지 않는다.

### 던전 보상 정산

- Claude가 기존 `DungeonRewardTable.get_entries() -> Array`로 보상 내용을 결정한다. 현재 항목 구조는 `{ "type": String, "id": String, "amount": int }`다.
- 기존 `ne_ruins_clear`의 `material/arcane_dust/3`, `potion_material/ghost_essence/1`을 유지한다. 임의의 골드 보상 100 등을 추가하지 않는다.
- 위 두 기존 종류는 모두 `id`를 그대로 VillageResources의 수량형 재고에 반영한다. `potion_material`을 완제품 `potion:` 재고로 변환하지 않는다. 지원하지 않는 종류는 조용히 버리거나 성공으로 처리하지 않는다.
- Claude는 같은 던전의 반복 원정을 구분하는 **원정별 고유 ID**를 만들고, 결과·보상 재시도 동안 같은 ID를 유지한다. 경제 서비스의 `run_id`에는 이 값을 전달한다. 던전 ID 하나를 영구 지급 키로 쓰면 두 번째 원정 보상이 막힌다.
- 기존 `WaveManager.report_dungeon_result(..., dungeon_id)`의 위협도 중복 방지 키는 기존 정책대로 유지한다. **위협도 보고의 dungeon_id와 보상 정산의 원정별 run_id는 다르다.** 경제팀이 위협도 중복 정책을 변경하지 않는다.
- 모든 항목을 검증하고 전량 반영할 수 있을 때 거래를 확정한다. 용량 부족·항목 오류이면 재고는 거래 전 값이며 지급 완료로 기록하지 않는다. 일부 지급 후 나머지를 누락하거나, 일부를 지급하고 전체 재시도로 중복 지급해서는 안 된다.
- 전투 결과 확정은 Claude, 재고·정산 완료 기록은 Codex 소유다. 보상 실패 때문에 이미 발생한 승리를 없애지 않는다. 미정산 원정은 같은 ID로 재시도할 수 있어야 한다.
- 보상 테이블 부재는 크래시 없이 처리하고, 테이블을 찾지 못한 상태를 정상 지급 완료로 위장하지 않는다. 실제 빈 테이블의 무보상 승리는 구분한다.

현재 `VillageResources.add`를 이용한 양수 지급 호출은 가능하지만, 그 호출 자체는 위 거래·중복 방지 기능을 제공하지 않는다. 경제 서비스 공유 전 전투팀이 독립 보상 지급기를 새로 구현하지 않는다. 필요한 연결은 통합 요청으로 남긴다.

## 4. 개별 장비와 수량형 자원의 구분

장비 아이템의 소유·옵션·귀속 원장은 Codex가 담당한다. 기준 소스 74485ad에는 구현이 없었으며, ai/village에서 구현한 현재 인벤토리는 10절을 참조한다. 아래 데이터는 Node/Actor 참조를 저장하지 않는다.

```text
{
  "instance_id": String,
  "definition_id": String,
  "options": Dictionary,
  "bound_to": { "mercenary_id": String, "slot": String }
}
```

- `instance_id`는 개별 실물 식별자, `definition_id`는 Claude 소유의 장비 종류·스탯 정의 식별자다. 같은 종류의 검 두 개도 서로 다른 instance_id를 갖는다. 옵션 값은 인벤토리에 한 번 저장하고 전투팀에 복사본을 제공한다.
- 비장착 상태의 `bound_to`는 빈 Dictionary다. 한 아이템은 동시에 한 용병의 한 슬롯에만 귀속된다. slot 식별자·슬롯 수·장착 허용 규칙·스탯 계산은 Claude가 정의해 공유한다. 과거 테스트의 weapon/armor/accessory 기대만으로 최종 슬롯 수를 확정하지 않는다.
- 인벤토리 호출은 `get_item(instance_id: String) -> Dictionary`, `bind_item(instance_id: String, mercenary_id: String, slot: String) -> Dictionary`, `unbind_item(instance_id: String, mercenary_id: String, slot: String) -> Dictionary`다. 조회는 복사본이며 미등록 아이템은 빈 Dictionary다. 변경 결과는 3절의 `ok/code/applied` 의미를 따르고 `item_id`를 포함한다. 실제 구현 커밋을 반영한 뒤 호출한다.
- 재고·귀속 원장을 Codex 한 곳에서 변경한다. Claude는 실제 용병 존재·생존·슬롯·교체 가능 여부를 검증하고 원장 변경 성공 후 능력치를 계산한다. 용병 데이터의 장비 ID 참조는 원장의 투영이며 별도의 소유 원장이 아니다.
- 교체가 실패하면 기존 귀속·능력치를 유지한다. 다른 용병에게 귀속된 실물을 복제하거나, ID 참조를 제거했다는 이유로 실물을 삭제하지 않는다.
- 용병 사망 시 장비 회수·소실·드롭 규칙은 아직 확정하지 않았다. 임의로 아이템을 복제·환불·삭제하지 않는다. 망령 능력 보존용 스냅샷은 전투 기록이며 소유 가능한 장비 실물을 추가 생성하는 근거가 아니다.

장비 ID 기반 수량 재고와 개별 아이템 인벤토리를 동시에 실물 원장으로 운영하지 않는다. 인벤토리 서비스 생성·주입과 교체 거래의 연결은 첫 장비 구현 전 두 팀이 확인한다.

## 5. 음식과 포션의 생산·전투 경계

### 실제 음식 API와 현재 연결 누락

- `is_food(food_id: String) -> bool`, `get_food(food_id: String) -> int`, `get_food_count(food_id: String) -> int`, `add_food(food_id: String, amount: int) -> bool`, `remove_food(food_id: String, amount: int) -> bool`가 존재한다.
- `get_food_category`, `get_food_efficiency`, `is_raw_edible`, `is_cooked`도 존재한다. 효율 조회 반환형은 현재 int다. `add_food`의 true는 알려진 ID라는 의미이며 전량 입고를 보증하지 않는다.
- 현재 `FOOD_DEFS`에는 `berry`, `apple`, `stew`만 있다. 농장 `crop`, 요리 `meal_cooked_meat`·`meal_hearty_stew`는 다른 생산 코드에 존재하지만 이 소비 목록에는 없다. Codex가 식량 연결을 구현·검증한다. 등록됐다고 가정하고 전투 준비를 연결하지 않는다.
- `CookingRecipes`/`RecipeData`는 이미 레시피·등급·효율·`buff: Dictionary`를 제공한다. Codex는 음식 데이터와 생산, Claude는 유효한 음식 메타데이터를 읽는 원정·전투 버프를 담당한다. 같은 버프를 양쪽에서 중복 적용하지 않는다.
- 현재 `DungeonManager.start_run`은 상태 전환 전에 음식 1개 차감을 시도하고, `complete_run`은 상태 전환 전에 음식 1개 추가를 시도한다. 성공 확인·중복 방지·준비 버프 소비 계약이 완성된 동작으로 취급하지 않는다. Claude가 원정 상태 경로를, Codex가 재고 거래를 담당해 통합 검증한다. 실패·재호출 시 무상 생성이나 중복 차감이 없어야 한다.
- 준비 음식의 소모 시점·지속 시간·최종 수치는 별도 확인 사항이다. 기존 완료 시 음식 환불 코드를 확정 기획으로 승격하지 않는다. 임시 음식·포션 효과를 망령 스냅샷에 복제하지 않는다.

### 실제 포션 API와 재고 의미

- `PotionCraftService.new(resources: Node)`에 VillageResources를 주입한다. `can_craft(potion_id: String) -> bool`, `craft(potion_id: String) -> Dictionary`, `stock_key(potion_id: String) -> String`, `get_stock(potion_id: String) -> int`가 존재한다.
- 기존 `craft` 결과는 `{ "ok", "reason", "potion_id", "count" }`다. 신규 경제 결과 형식으로 기존 반환 구조를 무단 변경하지 않는다. 현재 제작은 전량 입고·각 spend 성공에 대한 거래 보장을 제공하지 않는다. Codex가 보완한다.
- `MercenaryData.equip_potion(potion_id: String, count: int) -> bool`과 `unequip_potion() -> void`는 장착 설정을 바꾸지만 공유 재고를 옮기지는 않는다. 현재 slot_count는 사용 설정 수량이며 별도 소유 재고가 아니다. 장착 시 재고를 빼고 자동 사용 때 다시 빼는 이중 차감을 만들지 않는다.
- `MercenaryPotionService.auto_consume(merc: MercenaryData, current_hp: int, consumed: bool) -> Dictionary`가 존재한다. 자동 소비의 조건·효과·회당 가드는 Claude 소유다. 실제 stock 차감 성공 한 번에만 효과와 slot_count 감소가 발생해야 한다. 단순한 사전 has 검사만으로 이 계약이 완성됐다고 간주하지 않는다.

## 6. 전투팀 선행 검증과 기존 테스트 담당

V4-004는 V4-003의 행동 검증을 통과하기 전에 시작하지 않는다. 과거 실패 기록과 현재 로컬 완료 기록 중 어느 상태 라벨도 새 실행의 증거를 대신하지 못한다.

확인한 로컬에는 `74485ad`의 승패 처리 코드와 `tests/v4003_test.gd`가 있고, 상태 파일·통합 로그에는 DONE/PASS 기록이 있다. 그러나 이 계약 작성에서는 V4-003을 재실행하지 않았다. Claude의 순서는 다음과 같다.

1. 현재 코드에서 V4-003의 승리·패배·미해결·중복 호출을 행동 테스트로 재검증하고 실패를 복구한다.
2. 실제 `begin_run`, 적/파티 사망, CLEARED/FAILED, 단 한 번의 결과 시그널, completion_count, 생존자 복귀·정리, Death Ledger 기록을 확인한다. 함수 존재 검사·건너뛴 assert·출력 문자열만으로 통과시키지 않는다.
3. V4-003 테스트의 실행된 assertion 수·실패 출력·종료 코드·PASS 마커를 함께 확인하고, `tests/baseline_3d_health_test.gd`를 통과한다.
4. 그다음 `auto_dev/tasks/V4-004.md`를 읽어 기존 보상 테이블·반복 진입·위협도 보고·귀환 명세를 재사용하되, 위 경제 계약과 원정 ID를 맞춘다.
5. 승리·패배·보상·귀환·두 번째 원정까지 전체 루프를 검증한다. 이번 문서 단계에서 전투팀 코드를 대신 수정하지 않는다.

| 기존 문제 | 담당과 처리 기준 |
| --- | --- |
| `v3006_test.gd` 장비 API 부재·멈춤 | Claude: 실장착·능력치 검증과 bounded 종료. Codex: 개별 실물 재고·귀속 지원. 없는 get_mercenary_data를 호출하거나 실제 장비 검사를 건너뛰지 않는다. |
| `v3007_test.gd` 검증 누락 가능성 | Claude: 잘못된 검사 API와 건너뛴 스킬 assert를 확인하고 실제 자동 사용을 검증한다. |
| `v3011_test.gd` 상점 API·시작 골드 기대 불일치 | Codex: 실제 경제 동작 검증. 테스트를 맞추려고 시작 골드 100 또는 이름뿐인 buy/sell 함수를 추가하지 않는다. |
| `v3012_test.gd` 진영 API 소유자 불일치 | Claude: 전투 진행 관련 계약 감사. 퀘스트·진영은 후순위이며 WaveManager에 통과용 스텁을 추가하지 않는다. 미구현 상태를 명시한다. |

## 7. 준비 상태와 통합 전제

- 원본 `D:\game`에는 기존 `AI_TASK_QUEUE.md`와 다수 import/uid 미커밋 변경이 남아 있다. 이번 문서 커밋에 섞지 않고 보존한다. 원본이 깨끗하다고 보고하지 않는다.
- 이전 지시 실행 중 `ai/village`와 `ai/combat` worktree가 이미 생성됐고 운영 문서만 커밋됐다. 게임 소스 변경은 없다. 이를 삭제·reset·재생성하지 않는다. 최신 계약을 먼저 main에 커밋한 뒤, 개발 재개 전에 양쪽 브랜치가 그 **동일한 계약 커밋을 조상으로 포함하는지** 확인한다. 기존 운영 문서와 충돌하면 이 문서를 우선한다.
- 공통 소스 baseline은 위 74485ad다. 새 계약 커밋은 게임 소스를 바꾸지 않는다. 먼저 새 worktree를 다시 만들거나 기능 개발을 계속하지 않는다.
- 2026-10-26에 Windows 예약작업 `\AI_Dev_Supervisor`를 비활성화·중지했다. 해당 경로의 Auto Lane 실행 프로세스는 확인 시 0개였다. 스크립트·큐·과거 상태 파일은 보존하며 수동 재개도 하지 않는다.
- 마을 worktree의 Godot 4.7.1 import를 실행했고, 수정 전 기준 테스트는 `BASELINE_3D_RESULT=PASS`, 종료 코드 0이었다. 종료 때 CanvasItem/ObjectDB/렌더러·텍스트 리소스 누수 진단도 있어 오류 없는 실행으로 보고하지 않는다. 전투 worktree import와 V4-003 행동 재검증은 아직 미실행이다.
- 외부 에셋은 각 worktree에서 준비하고 Godot import를 실행한다. 원본이 가진 미추적 로컬 자산이 새 worktree에도 있다고 가정하지 않으며 재배포 금지 자산·생성 캐시를 커밋하지 않는다.
- 저장·불러오기는 이 계약의 구현 범위가 아니다. 거래·원정 ID의 세션 간 영속성도 아직 보장하지 않는다. 향후 저장 통합 시 자원·아이템·원정·지급 기록을 함께 검증한다.

## 8. 거래 구현의 필수 행동 검증

다음은 향후 코드 구현의 완료 조건이며 이번 문서 단계에서 PASS한 테스트 목록이 아니다.

- 골드 부족·중복 후보·여관 가득 참·등록 실패에서 골드와 용병 수가 그대로다. 성공 시 정확히 한 번 결제·등록된다. 재호출·신호 재진입·환불 시 용량 제한도 검사한다.
- 첫 승리 보상은 각 항목이 정확히 한 번 들어온다. 같은 원정 재보고는 0회 추가, 새 원정 승리는 다시 1회 지급이다. 실패·퇴각에는 승리 보상이 없다.
- 잘못된 보상 항목·혼합 유효/무효 항목·용량 부족·빈 테이블·누락 테이블·실패 후 재시도에서 부분 손실·중복 지급이 없다. 위협도 보고의 기존 중복 정책은 보존된다.
- 장비 두 개의 고유성이 유지되고 하나의 실물이 두 용병에 동시에 장착되지 않는다. 교체 실패 시 귀속·스탯이 그대로이며 조회 복사본 수정으로 원장이 바뀌지 않는다.
- 생산된 음식이 실제 소비로 이어지고, 제작 포션 1개가 재고 차감 1회·전투 효과 1회로 연결된다. 장착·해제만으로 재고가 증식하거나 이중 차감되지 않는다.
- 실제 feature test와 3D baseline을 실행한다. 무한 대기·누락된 assertion·실패 출력이 있는 성공 종료를 통과로 처리하지 않는다.

## 9. 구현된 경제 서비스: 2026-10-27 ai/village

- `VillageEconomy.new(VillageResources)`로 생성한다. autoload나 main scene 변경은 없다. 3절의 두 메서드와 반환 형식을 구현했다. 가격표·시작 자금·유료 고용 UI 연결은 아직 추가하지 않았다.
- 자원 원장에 `apply_transaction(debits: Dictionary, credits: Dictionary, request_id: String = "", commit_action: Callable = Callable(), context: Dictionary = {}) -> Dictionary`를 추가했다. 입력과 용량을 검증한 뒤 일괄 반영하고, 등록 콜백이 거절되면 재고를 정확히 복구한다.
- 성공 식별자·요청 내용은 VillageResources 인스턴스가 보관한다. 같은 원장에 새 경제 서비스를 만들어도 중복 지급하지 않는다. 세션 간 영속성은 없다. 빈 request_id는 제작 등 매 호출이 별도인 교환에 사용하며, 고용·던전 공개 API는 빈 ID를 거절한다.
- 처리·변경 알림 중 재진입 거래는 `busy`다. 같은 구간의 기존 `add`·용량 변경은 반영되지 않고 `spend`는 false다. 구독자는 재고 알림 안에서 새 거래를 강행하지 말고 알림 처리가 끝난 뒤 요청한다. 모든 대상 잔액을 먼저 확정한 다음 `changed`를 방출한다.
- 기존 `has`·`spend`는 이제 음수 입력을 거절한다. 기존 `add`는 용량이 현 재고 아래로 낮아졌을 때 재고를 깎지 않는다. 정수 overflow는 교환에서 거절하고 단순 add에서는 남은 정수 범위까지만 반영한다.
- 실제 명단 정원 초과·중복 후보·음수 비용·고용 실패 복구·시그널 재진입·보상 중복/반복 원정·잘못된 항목·용량 부족/재시도·정수 overflow를 행동 테스트로 검증했다. V4-003/004 전투 통합과 전투팀 코드 변경은 수행하지 않았다.

### 생산·식량 연결 구현

- `FOOD_DEFS`에 기존 농작물 `crop`, 생고기 `meat`, 기존 요리 출력 두 종류를 등록했다. 효율은 기존 CookingRecipes 값과 일치시키며 berry/apple/stew 계약도 보존한다.
- CookingProduction과 PotionCraftService는 `apply_transaction`으로 재료 차감·완제품 입고를 묶는다. 완제품 용량 부족이면 재료가 보존되며, 제작 결과의 기존 키와 성공 형식은 유지한다. 거래를 지원하지 않는 주입 source는 `unsupported_source`로 거절한다.
- 농장·벌목장·채석장은 부모 변환을 고려해 작업자를 생성한다. 제거된 주민의 작업자 복귀·정리와 시설 철거 후 freed Actor 조회도 안전하게 처리한다. 벌목 도달 여유는 기존 전역 navigation 정책의 path desired distance와 cell 크기로 계산하며, 전역 정책 자체는 수정하지 않았다.
- 주점 실제 고용부터 네 작업자의 생산, 인구의 crop/요리 소비, 포션 제작, 배치 해제·재배치·시설 철거까지 31/31 행동 검사로 검증했다. 새 주방·연금술 UI나 건물은 추가하지 않았으며 메인/HUD 통합은 남아 있다.

## 10. 구현된 개별 장비 인벤토리: 2026-10-27 ai/village

- `scripts/equipment_inventory.gd`의 `EquipmentInventory`는 공유 재고를 소유하는 Node다. 통합 시 세션당 하나를 생성해 필요한 서비스에 주입한다. 각 팀·용병마다 별도 소유 인벤토리를 만들지 않는다. 새 autoload·main scene 연결은 추가하지 않았다.
- `create_item(request_id: String, definition_id: String, options: Dictionary = {}) -> Dictionary`는 원정/제작 등 실제 지급 출처의 ID를 요구한다. 같은 요청·내용은 같은 item_id를 반환하고, 같은 요청의 다른 내용은 request_conflict다. definition_id와 옵션은 전투팀이 정의한 유효한 데이터를 전달해야 하며, 이 모듈은 직업·장비 스탯·희귀도·보상 테이블을 발명하지 않는다.
- `get_item`, `get_items() -> Array[Dictionary]`, `get_equipped_item_ids(mercenary_id: String) -> Dictionary`는 복사본을 제공한다. 마지막 조회의 값은 slot -> instance_id이며 전투팀 장착 데이터는 이 조회 결과의 투영이다.
- `bind_item`은 새 실물이 비귀속 상태인지 먼저 확인하고, 지정 슬롯의 기존 실물을 해제한 뒤 새 실물을 한 번에 귀속한다. 성공 결과의 `previous_item_id`는 교체된 실물이다. 먼저 unbind하고 새 bind를 시도하는 순서를 사용하지 않는다. 잘못된 실물/다른 소유자에게 묶인 실물은 기존 슬롯을 바꾸지 않고 거절한다.
- 이미 같은 곳에 bind했거나 이미 해제된 실물을 unbind하면 already_committed/applied=false다. 기존 binding과 다른 mercenary_id·slot을 지정한 해제는 request_conflict다. 추가 실패 code는 not_found, item_bound, invalid_request, busy다.
- `item_changed(instance_id: String)`는 귀속 변경이 모두 반영된 뒤 방출된다. 알림 중 쓰기 재진입은 busy로 거절한다. 전투팀은 실제 용병·생존·장착 가능 여부를 먼저 검증하고 성공 결과에만 스탯을 갱신한다. 사망 시 소유·드롭·소실 정책은 구현하지 않았다.
- 옵션은 중첩 순수 데이터만 허용하고 Object/Actor 참조, 비정상 실수, 과도한 중첩을 거절한다. 식별자와 요청 기록은 현재 메모리 수명 기준이며 save/load 안정 ID로 간주하지 않는다.
- `tests/equipment_inventory_test.gd`의 30/30 행동 검사를 통과했다. 전체 신규 테스트 106/106과 3D baseline을 다시 실행했고, baseline의 기존 종료 누수 외에 신규 테스트의 ERROR/SCRIPT ERROR/FAIL 진단은 없었다.

## 11. 여관 관리 연결과 기존 비용 결제

- 여관 주민 UI가 farms를 조회하고 실제 농부를 배치한다. Actor 복귀 대기 중에는 그 주민의 재배치를 막고, 빈 슬롯은 다른 주민이 사용할 수 있다. Actor 생성 실패는 roster 배치를 복구한다.
- InnCapacity.upgrade()는 기존 bool 반환을 유지하지만 이제 기존 UI에 표시됐던 목재 비용(레벨 2: 50, 레벨 3: 100)을 실제 지불한다. 용병/주민 수용량 테이블은 동일하다. 자원이 부족한 직접 upgrade 호출도 실패한다. 테스트나 도구에서 무료 업그레이드를 가정하지 않는다.
- `can_upgrade()`는 여전히 최대 레벨 도달 여부만 나타낸다. 신규 `can_afford_upgrade() -> bool`는 업그레이드 가능 레벨과 목재 잔액을 함께 검사한다. UI는 자원 변경 때 버튼·부족 사유를 갱신한다.
- 여관 구성 조회는 복사본이다. 이벤트 기반 재진입으로 업그레이드가 연속 구매되지 않도록 원장의 거래 잠금을 사용한다. 변경 알림 이름·인자는 유지한다.
- 새 여관 행동 테스트는 32/32와 3D baseline을 통과했다. 기존 task0222/0223/0224는 현재 메인 씬에 여관 인스턴스가 없어 FAIL이다. 메인/월드 bootstrap 복원은 통합 단계이며 독립 브랜치에서 우회 생성하거나 테스트 실패를 숨기지 않는다.

## 12. 실제 구매·판매 API

VillageEconomy에 아래 호출을 추가했다. 수량형 원장에 상점 책임을 넣거나 별도 gold 변수를 만들지 않았다.

```gdscript
set_trade_prices(prices: Dictionary) -> bool
get_trade_prices() -> Dictionary
get_resource_price(resource_id: String, direction: String = "buy") -> int
buy_resource(request_id: String, resource_id: String, amount: int) -> Dictionary
sell_resource(request_id: String, resource_id: String, amount: int) -> Dictionary
```

- 가격표 형태는 resource_id -> {buy: 단가, sell: 단가}다. 한 방향만 정의할 수도 있다. 단가는 양의 정수이며 양방향이면 sell <= buy다. 잘못된 표는 기존 표를 바꾸지 않는다. 원본·조회 복사본의 수정도 내부 표에 영향을 주지 않는다.
- 기본 표는 비어 있다. 없는 방향·품목의 조회는 -1, 거래는 unpriced_resource다. 아직 실제 게임의 시작 자금·기본 단가를 정하거나 주입하지 않았다. 테스트의 목재 buy=4/sell=2 등은 fixture다.
- 거래 결과는 기존 경제 API의 ok/code/request_id/applied 형식이다. 골드 부족·재료 부족·입고 용량 부족·금액 overflow는 어느 쪽 재고도 바꾸지 않는다. 실패는 재시도 가능하고, 같은 성공 요청·같은 견적은 한 번만 반영한다. 같은 ID로 수량·방향·단가를 바꾸면 request_conflict다.
- gold 자체와 equipment: 개별 실물 ID는 거래 품목으로 등록할 수 없다. 개별 장비의 매매는 실물 인벤토리와 결합하는 별도 후속 작업이다. 지금 수량형 거래로 장비를 복제하지 않는다.
- 테스트 v3011은 시작 골드 100과 함수 존재 검사를 제거하고 실제 구매·판매·용량·재시도·정수 경계·변경 알림 재진입을 검증한다. 36/36 검사와 기존 경제 45/45, 3D baseline을 통과했다. 원장 클래스에 과거 테스트를 위한 가짜 buy/sell 별칭을 추가하지 않았다.

## 13. 전용 물자 패널과 용량 변경 알림

- `ui/village_supply_ui.tscn`, `scripts/village_supply_ui.gd`의 VillageSupplyUI를 추가했다. `configure(resources: Node, prices: Dictionary = {}) -> bool`로 실제 VillageResources와 가격표를 주입하고, `open()`/`close()`로 표시한다. 가격표를 생략하면 거래 상품은 없다. 별도 씬이며 main/HUD에 자동 삽입하지 않았다.
- 재고, 재료 현재량/필요량, 요리·포션 제작, 수량 선택, 구매·판매 총액, 부족/용량 사유를 표시한다. 기존 제작 서비스와 경제 서비스만 호출하며 패널을 열어 둔 것만으로 자동 생산·거래하지 않는다.
- 사용자 동작 완료는 `action_completed(kind: String, result: Dictionary)`로 알린다. kind는 cooking/potion/buy/sell이고 result는 각 기존 서비스의 반환 데이터 복사본이다. 완료 시그널의 재진입 클릭은 차단한다. UI 거래 요청 식별자는 패널 인스턴스·요청 순서로 구분한다.
- VillageResources에 `capacity_changed(resource_id: String, capacity: int)`를 추가했다. 실제 용량이 달라질 때만 방출하고 stock changed 의미는 유지한다. UI는 자원·용량 변경을 구독하고 재설정·source 이탈·종료 시 구독을 정리한다.
- 전체 화면 mouse filter로 뒤쪽 클릭을 차단하고 ESC로 닫는다. 기존 월드 선택 모달 그룹 목록에는 아직 새 그룹 village_supply_ui가 없으므로, 실제 main 통합 시 전역 단축키·카메라·모달 목록과 함께 검증해야 한다. 보호된 월드 입력 파일은 수정하지 않았다.
- 960×640과 480×360 레이아웃, 실제 제작/구매/판매 버튼, 잘못된 설정, source 교체·준비 전/후 해제, 배경 클릭, 닫기 후 입력 복귀를 29/29로 검증했다. OpenGL에서 제작/거래 화면을 실제 렌더링해 PNG로 확인했다. 캡처의 자금·가격은 검수용 fixture이며 실제 시작 값이 아니다.
