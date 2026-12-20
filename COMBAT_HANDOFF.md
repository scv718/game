## 2026-12-20 룬 조합과 전투 연계

룬 17종과 조합식 21개를 통합했다. 공방·부대장·망령 회수는 tests/rune_workshop_3d_test.gd, 실시간 전투는 tests/rune_actions_3d_test.gd, 던전은 tests/dungeon_rune_test.gd와 tests/rune_panel_effects_test.gd에서 검증한다.

- Runes3D.combination, resolve의 pairs, active, select_leader, preview, price로 조합·활성 슬롯·미리보기를 공유한다. fuse는 선택 재료 배열과 거래 ID, carve는 거래 ID를 선택 인자로 받는다. 같은 거래 재시도에는 같은 ID를 전달한다.
- Runes3D.Combat.action으로 시전마다 딕셔너리 하나를 만들고 유효 타격마다 direct에 같은 객체를 전달한다. 파생 피해는 derived를 사용한다. ElementSkills3D.try_cast의 마지막 인자는 지상 개체가 없는 탑이다. 시전별 def는 복사본이다.
- 기존 runes 문자열은 유지한다. 용병 메타 leader_rune은 0부터 시작하며 없으면 첫 칸이다. 사망 기록의 active_runes는 전투 효과만 결정하고 회수는 runes 전량이다. 옛 기록은 runes로 복원한다.
- 룬 탭과 공방 제단·점원·기존 건물 정보 창은 같은 조합 데이터를 사용한다. 새 자동 로드나 저장 기반 변경은 없다. 새 효과 수치는 플레이 검사용이며 밸런스 확정값이 아니다.

# COMBAT_HANDOFF — Claude 전투·용병팀 인계

브랜치 `ai/combat` (D:\game-combat). 작업 시작 기준 커밋: `2d80cad22f2baed1431ead00518590ddd5d49569`
(공용 계약 커밋 `9d87492`를 조상으로 포함함을 확인). Godot 4.7.1 headless, 테스트는 모두 `timeout`으로 제한 실행.

테스트 실행 형식:

```
timeout 300 Godot_v4.7.1-stable_win64_console.exe --headless --path . -s res://tests/<name>.gd
```

## 환경

- 전투 worktree에서 `--headless --import`를 처음 실행했다(종료 코드 0). import가 추적 중인 `assets/**/*.import` 일부를 다시 썼다. 생성 캐시이므로 커밋하지 않았고 작업 트리에 미커밋으로 남아 있다.
- `tests/baseline_3d_health_test.gd`: 수정 전 `BASELINE_3D_RESULT=PASS`, 31 PASS, 종료 코드 0. 종료 시 RID/CanvasItem/ObjectDB 누수 경고가 있다(마을 worktree와 동일한 기존 진단).
- 헤드리스 실행 중 `ERROR: Parameter "material" is null`(dummy renderer, 사망 visual 처리 시점)이 출력된다. 기존 진단이며 게임 로직 실패가 아니다.
- 기존 문제(이번 변경 전 HEAD 소스에서도 동일하게 실패): `task0222_test`(FAIL 3), `task0223_test`(FAIL 1), `task0224_test`(FAIL 3) — 3D 런타임에 inn core building이 없어 `count_inns()==0`. 이 테스트들은 FAIL이어도 종료 코드 0이다. `task0272_test`는 PASS지만 Tiny Swords 자산 부재로 preload parse 오류 9건을 출력한다(로컬 전용 자산 미설치).

## 1. V4-003 승리·패배 처리 — 검증·복구 완료

### 발견한 실제 결함 (기존 v4003_test는 59/59 PASS였지만 검출하지 못함)

1. **실제 게임에서 결과가 확정되지 않음**: `evaluate_outcome()`/`end_run()`을 호출하는 production 코드가 없었다. 기존 테스트는 판정 함수를 직접 호출해서만 통과했다.
2. **반복 원정의 적 사망이 Death Ledger에서 누락**: 던전 적 id가 매 원정 `enc_Ruins Guard_0..2`로 같아 DeathLedger의 source_uid 중복 가드가 두 번째 원정부터의 적 사망을 버렸다.
3. **결과 후 재진입 불가**: 검증 서비스가 CLEARED/FAILED를 준비 불가로 거부하고, production에서 `mark_ready`를 부르는 곳이 없어 준비 UI의 출발 버튼이 영구 비활성화됐다.
4. **사망 용병이 여관 정원을 영구 점유**: roster 정원 검사가 사망자를 포함해, 영구 사망 후 대체 용병을 고용할 수 없었다.
5. `get_returned_alive_ids()`가 run마다 초기화되지 않고 누적됐으며 내부 배열을 그대로 반환했다.
6. `start_run`/`complete_run`이 상태 전환 가능 여부 확인 전에 음식 차감/반환을 수행했다(거부된 호출에서도 재고 변동).

### 바뀐 동작

- `DungeonRuntime`: 파티·적 `died` 신호마다 프레임 끝 1회 `evaluate_outcome()`을 예약한다(`_queue_outcome_check`). 같은 프레임의 피해가 모두 반영된 뒤 판정하며 기존 run당 1회 가드를 그대로 쓴다. begin_run 직후에도 1회 예약해 적이 spawn되지 않은 run이 방치되지 않는다.
- 원정별 고유 ID: `DungeonManager.get_current_run_id(dungeon_id) -> String` (`"ne_ruins#N"`, IN_PROGRESS 진입마다 증가). `DungeonRuntime.get_run_id()`, `get_last_run_id()`(end_run 후 유지). 던전 적 id는 `"<run_id>/enc_<type>_<idx>"`, 보스는 `"boss_<run_id>"`.
- WaveManager 위협도 보고 키는 기존대로 `dungeon_id`("ne_ruins"). 바꾸지 않았다.
- `DungeonPreparationManager.validate()`: FAILED와 one_shot이 아닌 CLEARED는 depart가 READY로 재무장하므로 `DUNGEON_NOT_PREPARABLE`을 제외한다. 순수 `DungeonPreparationService.validate`의 규칙은 그대로(task0272 계약 유지). 결과 상태는 다음 출발 전까지 그대로 보인다.
- `MercenaryRoster`/`MercenaryRoster3D.add_mercenary`: 정원은 생존자 수로 검사한다. 사망 기록(데이터)은 roster에 남는다.
- `get_returned_alive_ids()`는 begin_run마다 비우고 복사본을 반환한다.
- `start_run`/`complete_run`은 전환 불가 시 음식 재고를 건드리지 않고 false를 반환한다. 완료 시 음식 1개 반환이라는 기존 동작 자체는 변경하지 않았다(확정 기획 아님, 아래 결정 필요 항목).

### 명세 그대로 유지한 판단

- 같은 프레임 양측 전멸은 V4-003 명세대로 `""`(미해소). 이 경우 run이 IN_PROGRESS로 남는다. production에서 수동 `end_run`을 부르는 UI가 없어 **소프트락 가능성**이 있다(드묾: 마지막 적과 마지막 용병이 같은 프레임에 사망). → 결정 필요.

### 테스트

| 테스트 | 결과 | 종료 코드 | 비고 |
| --- | --- | --- | --- |
| `tests/v4003_test.gd` (확장) | `V4003_ASSERTIONS=123/123`, `V4003_RESULT=PASS` | 0 | 4개 run: 수동 판정 VICTORY / DEFEAT / **판정 함수 직접 호출 없이** died 경로 자동 VICTORY(부분 사망 포함, FAILED 후 재출발) / 동시 전멸 명세 확인 |
| 동일 테스트 + HEAD의 `dungeon_runtime.gd` | FAIL, 종료 코드 1 | 1 | 새 assertion이 원래 결함을 검출함을 확인 |
| `tests/task0274_test.gd` (기대값 갱신) | `TASK0274_RESULT=PASS`, 58 PASS | 0 | 실제 AI 자동전투로 적 전멸 → 자동 VICTORY·복귀 |
| `tests/task0273_test.gd`, `dungeon_runtime_integration_test.gd`, `v3001`, `v3005`, `v3008`, `v3013`, `v3014`, `task0272` | PASS | 0 | |
| `tests/baseline_3d_health_test.gd` | `BASELINE_3D_RESULT=PASS`, 31 PASS | 0 | 종료 시 기존 누수 경고 |

v4003_test 구조 보강: 모든 stage 함수의 끝 도달을 기록해 스크립트 오류로 중단된 stage가 있으면 FAIL, TIMEOUT은 종료 코드 1. task0274도 FAIL/TIMEOUT 시 종료 코드 1로 바꿨다.

## 2. V4-004 보상·위협도·귀환 루프 — 전투 측 완료, 재고 정산은 통합 대기

### 의존성 상태

- `VillageEconomy.grant_dungeon_rewards(run_id, entries)`는 `ai/village`의 `d1fd05d`에 구현·검증되어 있지만 `ai/combat`과 main에는 없다. 계약(INTERFACES §1·§3)대로 병합하거나 존재를 가정해 호출하지 않았고, `VillageResources.add` 직접 지급이나 전투팀 내부 지급기도 만들지 않았다.
- 따라서 이 브랜치 단독으로는 승리 보상이 재고에 들어가지 않는다. 보상은 `pending / economy_unavailable`로 남으며 지급 완료로 보고되지 않는다.

### 바뀐 동작 (전투 소유 부분)

- VICTORY 해소 시 `DungeonManager.register_run_victory(run_id, dungeon_id)`를 정확히 1회 호출한다(run_outcome emit 전). 기존 보상 테이블(`ne_ruins_clear`: arcane_dust 3, ghost_essence 1)을 결정 시점에 복사해 고정한다. 새 보상 종류·골드는 추가하지 않았다.
- `DungeonManager` 공개 API(신규):
  - `register_run_victory(run_id: String, dungeon_id: String) -> Dictionary` — 원정당 1회 결정. 같은 run_id 재보고는 기존 기록을 반환하고 추가 요청을 하지 않는다. 빈 run_id·미등록 던전은 `{}`.
  - `settle_run_rewards(run_id: String) -> Dictionary` — pending 보상 정산 (재)요청. `ok=true`이고 `request_id==run_id`일 때만 `settled`.
  - `settle_pending_rewards() -> int`, `get_pending_reward_run_ids() -> Array`, `get_run_reward(run_id) -> Dictionary`(복사본: `dungeon_id, entries, status, code`).
  - `set_reward_settler(settler: Object) -> void` — 통합 시 경제 서비스를 주입한다. 주입 즉시 pending 보상을 정산 요청한다.
  - 신호 `run_reward_status_changed(run_id, status, code)`. 상태: `pending`, `settled`, `no_table`(`reward_table_missing`, 지급 완료 아님).
- 실패(`capacity_exceeded`, `busy` 등)는 코드와 함께 pending으로 남고 같은 run_id·같은 entries로 재시도된다. 이 기록은 재고 원장이 아니라 전투 결과가 결정한 청구 내용과 진행 상태다. 정산 완료 기록은 경제 서비스(VillageResources)가 소유한다.
- 위협도: `WaveManager.report_dungeon_result(DUNGEON_CLEARED, dungeon_id)` 키와 중복 정책을 바꾸지 않았다. 따라서 같은 던전의 두 번째 승리는 위협도를 다시 줄이지 않는다(기존 정책). 보상 run_id(`ne_ruins#N`)는 위협도 키로 쓰이지 않는다.
- 패배·실패 원정에는 보상 청구가 생기지 않는다. 퇴각(RETREAT) 결과 경로는 아직 없다.

### 테스트

| 테스트 | 결과 | 종료 코드 |
| --- | --- | --- |
| `tests/v4004_test.gd` (신규) | `V4004_ASSERTIONS=49/49`, `V4004_RESULT=PASS`, `V4004_REAL_ECONOMY=NOT_RUN` | 0 |
| `v4003`, `task0272`, `task0273`, `task0274`, `dungeon_runtime_integration`, `v3001`, `v3013` | PASS | 0 |
| `baseline_3d_health_test.gd` | `BASELINE_3D_RESULT=PASS` | 0 |

v4004_test는 production depart(CLEARED에서 mark_ready 호출 없이 재진입)와 died 자동 해소만 사용한다. 정산 계약은 테스트 파일 안의 기록용 double로 검증했다(첫 요청 실패 → pending, 같은 ID·내용 재시도 → settled, 재보고 0회, 두 번째 원정 새 ID 1회, 패배 0회, 테이블 누락 no_table). **실제 재고 반영은 이 브랜치에서 실행되지 않았다.** 소스에 `res://scripts/village_economy.gd`가 있으면 같은 테스트가 실제 `VillageEconomy`를 주입해 원정마다 재고 +3/+1 정확히 1회와 `already_committed`를 검증한다.

### 통합 시 연결

- `VillageEconomy.new(VillageResources)` 인스턴스를 만든 뒤 `DungeonManager.set_reward_settler(economy)`를 호출한다(서비스 수명 소유자는 통합 단계에서 결정). 이후 `tests/v4004_test.gd`가 `V4004_REAL_ECONOMY=RUN`으로 통과해야 한다.
- 보상 상태 표시 UI(pending/실패 사유)는 아직 없다.

## 3. Death Ledger·망령 생명주기 — 반복 NIGHT 사망 누락 수정

- 결함: 3D NIGHT spawner가 매 밤 같은 적 id(`enemy_<dir>_<i>`)를 써서 DeathLedger의 source_uid 중복 가드가 둘째 밤부터의 적 처치를 모두 버렸다(재현: 둘째 밤 처치 후 ledger 3 유지).
- 수정: `first_encounter_spawner_3d.gd`의 적 id를 `enemy_d<day>_<dir>_<i>`로 바꿨다(NIGHT당 spawn 1회 가드는 기존대로).
- `tests/night_death_ledger_test.gd`(신규): 3번의 NIGHT. 수정 전 12/14 FAIL(종료 1), 수정 후 `NIGHT_LEDGER_ASSERTIONS=14/14`, PASS, 종료 0. 둘째 밤 처치가 새 기록, 망령 사망은 새 기록 없이 원본 RESOLVED, RESOLVED 원본은 재등장하지 않고 다른 PENDING 기록이 다음 망령으로 나옴, 모든 source_uid·record_id 고유.
- 회귀: `task0252/0253/0254/0173/0281`, `task3dcmb0012/0013`, `v3003`, `v3014` PASS(종료 0). `baseline_3d_health_test` PASS.
- 기존 문제(변경과 무관, 3D spawner를 쓰지 않는 레거시 2D `main.tscn` 테스트): `task0162`(FAIL 2), `task0164`(FAIL 5), `task0251`(FAIL 1)은 Tiny Swords 로컬 자산 부재로 parse 오류 후 FAIL, `task0163`·`task0166`은 오류 반복으로 300초 timeout(종료 124).
- 관찰만 하고 바꾸지 않은 것: `DeathRecord.eligible_day`(death_day+1)는 계산되지만 Ghost 선택에서 쓰이지 않는다. 낮 던전에서 죽은 용병이 같은 밤 망령으로 나올 수 있다. 기존 ghost 테스트가 같은 날 기록의 같은 밤 출현을 기대하므로 설계 결정 없이 바꾸지 않았다. 망령이 처치되지 않고 DAY despawn되면 원본 기록은 ACTIVE로 남고 다시 나오지 않는다(“정확히 한 번 귀환”과 부합하지만 영구 미종결 기록).

## 4. 마을·던전 Actor 생명주기 — 같은 용병의 이중 Actor 방지

- 결함: 주점 고용 데이터는 autoload `MercenaryRoster`와 `MercenaryRoster3D`가 같은 `MercenaryData` 참조를 공유한다. 방어 구역이 지정된 용병이 원정 중이면 밤에 마을에도 spawn되고, 밤에 출발하면 마을 Actor가 그대로 남아 같은 용병이 두 곳에서 동시에 싸웠다.
- 수정: `MercenaryRoster3D.spawn_night_actors()`가 `DungeonPreparationManager.get_unavailable_member_ids()`(IN_PROGRESS 원정 편성원)를 건너뛴다. 신규 `MercenaryRoster3D.despawn_actor(mercenary_id) -> bool`(queue_free, 사망 기록 없음)을 `DungeonRuntime.spawn_party`가 arena Actor 생성 전에 호출한다.
- `tests/dungeon_village_actor_test.gd`(신규): HEAD 스크립트로는 FAIL 3건(종료 1), 수정 후 `DUNGEON_VILLAGE_ACTOR_ASSERTIONS=15/15`, PASS, 종료 0. 밤 출발 시 Actor 1개, 원정 중 다음 밤 미spawn, 복귀 후 다음 밤 재배치, 사망 기록 0.
- 회귀: `v4003` 123/123, `v4004` 49/49, `task0273/0274`, `task3dcmb0012/0013`, baseline PASS. `task0224`는 기존 inn 부재 FAIL 3건 그대로.
- 남은 한계: 원정에서 복귀한 용병은 그 밤에는 즉시 마을에 재배치되지 않고 다음 NIGHT부터 배치된다. 두 roster 병존 자체는 계약대로 해소하지 않았다.

## 5. 포션 자동 사용 — 재고 차감 성공 1회 = 효과 1회

- 결함: `MercenaryPotionService.auto_consume`이 회복·slot 감소를 먼저 적용하고 `spend()` 결과를 무시했다. 원장이 차감을 거절하면(경제 거래 중 등) 재고 차감 없이 회복됐다(INTERFACES §5 위반).
- 수정: spend 성공 후에만 회복과 `potion_slot_count` 감소를 적용한다. 실패 시 `{"ok": false, "reason": "stock_spend_failed", consumed 유지}`라서 Actor는 같은 전투에서 다시 시도할 수 있다. 수치·조건(HP 30% 이하, +30)은 그대로다.
- `tests/potion_auto_consume_test.gd`(신규): HEAD 서비스로는 spend 거절 검사 FAIL(종료 1), 수정 후 `POTION_AUTO_ASSERTIONS=13/13`, PASS, 종료 0. 실제 `MercenaryActor3D` 물리 tick으로 저HP 1회 사용, 공유 재고 1 감소, 같은 전투 재사용 없음까지 확인. 거절 원장은 테스트 파일 내부 double이다.
- 회귀: `task0213`, `task0275`, baseline PASS.
- 남은 한계: 한 Actor(밤/원정)당 1회만 자동 사용하는 기존 규칙을 유지했다. slot_count가 2 이상이어도 같은 전투에서 두 번째 사용은 없다(설계 수치 미정).

## 6. 장비·스킬 기존 테스트 감사 (테스트만 수정, 기능 미구현 상태를 정직하게 보고)

- `tests/v3006_test.gd`: 존재하지 않는 `get_mercenary_data`를 `.call()`해 스크립트 오류 후 `quit()`에 도달하지 못하고 멈췄다(60초 timeout, 종료 124 재현). 실제 `add_mercenary`/`get_mercenary`로 바꾸고 장비 검사 11개를 조건 없이 실행한다. 결과: FAIL 11, `V3006_EQUIPMENT=NOT_IMPLEMENTED`, `RESULT=FAIL`, 종료 1(즉시 종료). 수정 중 장비 검사가 `if` 블록 안에 들어가 건너뛰어지는 vacuous PASS가 한 번 나와 구조를 다시 썼다.
- `tests/v3007_test.gd`: Godot 4에 없는 `Script.has_constant`/`has_variable` 호출로 스킬 검사 전체가 중단된 뒤 PASS를 출력했다. `get_script_constant_map()`과 실제 instance의 속성·메서드로 바꾸고, 완료 표시 검사를 추가했다. 결과: FAIL 20, `V3007_SKILLS=NOT_IMPLEMENTED_OR_INCOMPLETE`, `V3007_RESULT=FAIL`, 종료 1.
- 두 테스트의 weapon/armor/accessory·basic_attack/shield_bash 기대는 V3 당시의 것이며 확정 설계가 아니다(INTERFACES §4, 설계 브리프 §19 “직업·스킬 목록 미정”). 장비 시스템은 Codex 개별 아이템 인벤토리(`get_item/bind_item/unbind_item`, 미구현)와 슬롯 설계 결정이 필요해 구현하지 않았다. 가짜 인벤토리로 완료를 선언하지 않았다.
- `v3012_test.gd`(진영 API를 WaveManager에서 기대)는 계약대로 스텁을 추가하지 않았고 미구현 상태 그대로다(이번 세션에서 실행하지 않음).

## 통합 요청

- `scripts/inn_roster_ui.gd:215`(공유 UI): 용병 정원 표시가 `MercenaryRoster.get_count()`(사망자 포함)를 쓴다. 정원 규칙과 맞추려면 `get_alive_count()`로 표시해야 한다. 공유 레이아웃 파일이라 수정하지 않았다.

## 결정 필요

- 망령 출현 최소 날짜(eligible_day)를 강제할지, 처치되지 않은 망령 기록(ACTIVE)을 어떻게 종결할지.

- 같은 프레임 양측 전멸의 결과(현재 명세: 미해소). 후보: DEFEAT로 처리(파티 전멸 우선) 또는 수동 철수 UI 제공.
- 던전 완료 시 준비 음식 1개 반환(V3-005 코드)을 유지할지.

## 세션 요약 (2026-10-27 야간)

- 시작 커밋 `2d80cad`. 기능 커밋: `fcd2c46`(V4-003 복구), `a0f678f`(V4-004 전투 측), `3b6d230`(NIGHT 사망 기록), `46df28c`(마을·던전 Actor 단일화), `aa87655`(포션 차감 후 효과), `b3f6952`(v3006/v3007 감사), 그리고 이 인계 갱신 커밋.
- 최종 HEAD 재검증(모두 종료 0): baseline PASS, `v4003` 123/123, `v4004` 49/49(`V4004_REAL_ECONOMY=NOT_RUN`), `night_death_ledger` 14/14, `dungeon_village_actor` 15/15, `potion_auto_consume` 13/13, `task0274` PASS.
- 미커밋으로 남긴 것: Godot import가 다시 쓴 `assets/**/*.import`, 생성된 `tests/*.gd.uid`, `.claude/`, 작업 지시문 `NIGHT_PROMPT_COMBAT.md`.
- 실행하지 못한 검증: 실제 `VillageEconomy`로의 보상 재고 반영. scratchpad에 임시 worktree를 만들어 `ai/village`를 미커밋 병합하려 했으나 권한 분류기가 거부했고 우회하지 않았다.

| 항목 | 상태 |
| --- | --- |
| V4-003 승리·패배 | 완료(실제 died 경로 자동 해소, 재진입, 영구 사망, 사망 기록 1회) |
| V4-004 보상·위협도·귀환 | 부분 완료: 전투 측 결정·1회 청구·재시도·위협도 키 분리·귀환 완료. 재고 정산은 `VillageEconomy` 통합 대기 |
| Death Ledger·망령 | 반복 NIGHT 사망 누락 수정. eligible_day·미처치 망령 종결은 결정 필요 |
| 웨이브·Actor 생명주기 | 마을/던전 이중 Actor 수정 |
| 전술·AI | 기존 테스트 PASS 확인, 결함 근거 없어 변경 없음 |
| 포션 자동 사용 | 차감 성공 후 효과로 수정 |
| 장비·스킬 | 미구현(설계·인벤토리 의존). 테스트가 멈춤/허위 PASS 없이 FAIL 보고 |

### 다음 세션 첫 작업

1. 통합 단계에서 `ai/village`의 `VillageEconomy`가 포함된 소스에 이 브랜치를 합친 뒤 `DungeonManager.set_reward_settler(VillageEconomy.new(VillageResources))`를 연결하고 `tests/v4004_test.gd`가 `V4004_REAL_ECONOMY=RUN`으로 통과하는지 확인한다.
2. 위 “결정 필요” 항목(동시 전멸, 완료 시 음식 반환, eligible_day, 미처치 망령)에 대한 사용자 결정을 받는다.
3. 장비는 Codex 인벤토리 API와 슬롯 설계가 확정된 뒤 시작한다.

## 세션 요약 (2026-12-03 ~ 12-06, 용병 그림체·레전더리 란·셀레나)

- 용병 26명 시트를 레나 그림체(88칸, 대기1·공격6·걷기6)로 교체, 망령 시트 재생성. 비앙(beastkin_archer)은 후보에서 뺌(시트는 예전 저장용으로 남김).
- 레전더리 란(navy_musketeer, 궁수, 속성 arcane): `scripts/arsenal_3d.gd`(규칙) + `scripts/arcane_volley_3d.gd`(그림). 머리 위 일렬 소환 머스킷, 등 뒤 마법진(방향 따라 돎), 본인 사격(hand_shot), 고유 5칸.
- 레전더리 셀레나(moon_selene, 마법사, 속성 void "무속성"): `scripts/void_space_3d.gd`. 공간 절단(패시브, 평타 위력+15%·방어 절반 무시, 구슬 없이 바로 베임) · 차원 감옥 · 공간 압축 · 허수의 장막(패시브, `enemy_actor_3d.gd` 원거리 분기에서 한 발 지움) · 차원 붕괴. 룬 연계 불·물·대지·바람(번개·자연 룬은 아직 없어 빠짐). 그림 `assets/vfx/void_space/`(PixelLab), 카탈로그 `scale` 키(`vfx_player_3d.gd`).
- ElementSkills3D: 5칸 구조(패시브·액티브·액티브·패시브·액티브), 등급별 고유 칸, LOOK_SKILLS.
- 검증(종료 0): element_skills 61/61, merc_sprite_3d, baseline_3d_health, tavern_candidates, tavern_interior 22/22, rune_system_3d, starting_soldiers. 실제 화면 캡처 tools/capture_void_space.gd·capture_arsenal_open.gd·capture_lineup.gd.
- 원래부터 실패(이번 변경과 무관 확인): monster_roles_3d 광폭 2개(GameTime 컴파일 오류 줄), advanced_vfx_3d 11개(효과 개수 18 고정 + 새 캐릭터 시각 프로필 없음).
- 미커밋으로 남긴 것: Godot import가 만든 `docs/design/**/*.svg.import`, 다른 작업의 `.uid`(tests/ui_v02_windows, tools/_tmp_quarry_capture 등).

## 세션 요약 (2026-12-06 후반, 레전더리 전사 발테르·카르딘)

- 발테르(immortal_knight, 전사, 무속성) `scripts/immortal_knight_3d.gd`: 불멸의 갑주(본인 30%, 반경 16 아군 10% 보호막 — 아군은 은빛 실루엣 선 `shaders/sprite_aura_outline.gdshader`) · 파멸의 반격(갑주 깨질 때) · 대지 분쇄 · 기사의 맹세(주변 아군 피해 30% 대신) · 죽음을 거부하는 자(치명상 시 5초 체력 1 유지, 끝나면 정상 사망·망령 귀환 유지). 훅: `mercenary_actor_3d.gd` take_damage·_physics_process·근접 평타.
- 카르딘(kardin_blade, 가칭, 전사, 무속성) `scripts/kardin_blade_3d.gd`: 살육 본능 · 흑철참 · 처형(tier boss/elite는 추가 피해만) · 검귀의 잔상 · 만인의 참수(추가 참격 상한 12).
- ElementSkills3D: kind "trigger"(조건 발동, try_cast 제외)·"smash"·"wave"·"execute"·"behead". VFX `assets/vfx/knight`·`assets/vfx/kardin`(PixelLab).
- 주의: PixelView3D 외곽선 패스가 화면을 덮어 그려 반투명 머티리얼은 render_priority 10이 필요.
- 검증(종료 0): element_skills 79/79(6회 연속), merc_sprite_3d, baseline_3d_health, tavern_interior 22/22, squad_tactics_3d 14/14, potion_auto_consume 13/13, tavern_candidates 25/25. 캡처 tools/capture_knight.gd·capture_kardin.gd(AI가 대치만 해서 순간을 직접 일으킴). 실제 밤 전투 AI 자동 시전 장면은 아직 미확인.

## 세션 요약 (2026-12-06, 새 몬스터 17종)

- 방향(사용자 결정): 종족(리자드맨·임프·마수·인간형 등) 위에 부패·오염 상태를 덧씌운다. 사교도는 뺀다(살아 있는 인간이라 망자 세계관과 어긋남).
- 1차 8종(일반): lizardman_spearman·rotten_lizardman·dire_boar=돌격병, lizardman_javelin·flame_imp=원거리, imp·rotten_imp·parasite_hound=암살자.
- 2차 9종(ChatGPT 라인업 중 새 기능 없이 들어가는 것): 일반 dead_kobold=공성병, rot_beetle·hollow_armor=호위병, starved_gnoll=광전사, rift_stalker=암살자 / 정예(96px) rotten_minotaur=돌격병, wallbreaker=공성병, headless_knight=호위병, lizardman_warlord=지휘관(트롤처럼 무리 대장).
- 배선: `MonsterSprite3D.LOOKS`(등급·발 여백) + `MonsterRoles3D.LOOK_ROLE`. 시트 `assets/production/ai_monsters/sprites/<look>.png`(8행 x 대기1+걷기6), 공격 `attacks/<look>/<5방향>.png`(7칸). 습격 spawner가 등급 풀에서 자동으로 섞는다(역할 해금 웨이브 규칙 그대로).
- 원본·스크립트: `D:/game-art/mercs_ai/pixellab/monsters_20261206`(monster_batch.py·qa.py·redo.py·front.py). 참수기사는 큰 목 연기 버전(칸 가장자리 흐림)을 사용자 선택으로 씀(짧은 연기 버전 headless_knight_v2는 미사용).
- 테스트 고침: monster_sprite_3d 풀 수(일반 21, 정예 5). monster_roles_3d 구울 분노 확인은 `_physics_process` 대신 `_tick_role` 직접 호출 — CALM_SLICE 때문에 프레임 번호에 따라 판단을 건너뛰어 우연히 실패하던 것(위 '원래부터 실패' 광폭 2개가 이것).
- 검증(종료 0): monster_sprite_3d, monster_roles_3d PASS, monster_pack_3d PASS, baseline_3d_health PASS. 캡처 tools/capture_new_monsters.gd(MON·ELITE·TAG)·capture_monster_pose.gd(LOOK·TIER).
- 남은 한계: 투창·불덩이는 별도 탄 그림 없이 기존 원거리 탄. 일부 공격 칸에 작은 이펙트 흔적. 라인업의 새 기능 몬스터(망령·응시자·기생 망자·리치·지네·종지기·균열술사)와 보스는 미제작.
- 이 커밋에 넣지 않은 것: 다른 작업의 `ranged_skills_3d.gd`·`tavern_interior_ui.gd`·`watch_tower_3d_test.gd` 변경(등급 스킬 한 단계 내림), `docs/design/**/*.svg.import`, 다른 도구 `.uid`.

## 2026-12-06 북동 유적 원정

새 북동 유적 원정의 4층에서는 모든 3층 경로에서 쉼터와 정예 전투로 갈 수 있다. 기존 시드만 들어 있는 지도 저장은 이전 생성 규칙으로 복원한다. 새 지도는 분기 사용 여부도 스냅샷에 저장한다.

`DungeonExpedition.projected_return_seconds()`는 즉시 귀환 소요 시간을 계산한다. 진입 가능한 노드 ID를 주면 해당 노드를 진행한 뒤 귀환하기까지의 추정 시간을 반환하며 사용할 수 없는 선택은 -1이다. 지도는 이 값과 일몰까지 남은 시간을 비교한다. 현재 원정 창과 보상 규칙을 사용하므로 별도 씬 연결은 필요 없다.

Godot에서 원정 테스트 77개와 3D baseline을 통과했다. 전체 저장 테스트는 단독 스크립트 실행에서 `GameTime` 해석 오류로 시작하지 못했다. 지도 스냅샷의 이전 형식과 새 형식 복원은 원정 테스트에서 확인했다.

## 2026-12-06 던전 자동 원정·관전

기본값은 자동 원정이다. 창의 열림 여부와 관계없이 기존 `DungeonExpedition`이 전투·이동·갈림길을 진행한다. 갈림길과 결과에 4초 동안 수동 선택할 여유가 있고, 귀환할 시간이 빠듯하면 먼저 출발한다. 창의 자동 원정 버튼은 경로 결정을 전환하며, 전투 AI는 계속 작동한다.

관전 화면은 같은 전투의 행동 신호를 받아 별도 뷰포트에서 기존 용병·몬스터 스프라이트를 재생한다. 집중 공격은 AI의 실제 표적을 바꾸며, 전투 중 철수는 이미 발생한 피해·사망과 이전 전리품을 유지하고 해당 전투 보상 없이 귀환한다. 창을 닫으면 뷰포트가 해제된다.

원정 테스트 93개, 3D baseline과 OpenGL 실렌더링을 검증했다. 전체 창 검증의 용병 상세 화면에서 원소 스킬 칸 3개 기대값과 실제 5개, Lv.5 에픽 잠금 1개 기대값과 실제 2개가 달랐다.

## 2026-12-11 아침 잔존 적 지휘 유지·전멸 후 퇴근

`UnitCommand3D.battle_on(tree)`는 밤이거나, 낮인데 `FirstEncounterSpawner3D.has_lingering()`이 참일 때 참이다. 포탈 안에서 다음 밤을 기다리는 적(`_carry_hold`)은 이 판정에 들지 않는다. 선택 지휘(`UnitCommand3D.active`), 정예 지점 집결과 공격 모드(`MercenaryRoster3D`), HUD의 정예 패널·부대 줄·선택 패널·미니맵이 밤 검사 대신 이 판정을 쓴다. 남은 적이 있는 아침에는 선택이 유지되고, `SquadRoster3D`는 출전 중 재소집과 부대장 변경을 막는다. 퇴근은 기존 `lingering_cleared` 경로를 그대로 쓴다. 낮 관리 창(농장·작업장·편성창 문구)의 낮/밤 분기는 바꾸지 않았다.

검증: `lingering_command_3d_test` 18/18(신규), `lingering_enemies_3d_test` 13/13, `lingering_save_3d_test` 35/35, `rally_point_3d_test` 14/14·`command_hud_3d_test` 142/142(마지막 낮 단언을 잔존 적 처치 후 검사로 갱신), `unit_command_3d_test` 35/35, `combat_move_3d_test` 10/10, squad 테스트 4종과 `tactical_time_runtime_3d_test` 통과, `baseline_3d_health_test` 31/31.

## 2026-12-19 Tripo 3D 용병 11명

`MercModel3D`(scripts/merc_model_3d.gd)가 `rigs.json`에 있는 look을 3D 모델로 표시하고, 없으면 기존 도트 스프라이트를 쓴다. `MercenaryActor3D`의 `_ready`·`_physics_process`·피격 번쩍임·`_on_attack_visual`에 연결했다. 전투 수치는 바꾸지 않았다.

검증: 이 커밋만 담은 체크아웃에서 `baseline_3d_health_test` PASS, 배치 확인 10/11(세오는 용병이 생성되지 않음). 추가 방법·남은 문제는 `TRIPO_MERCS_HANDOFF.md`.



## 2026-12-20 잔존 교전 중 중복 출전 방지와 재건·지연 전투 수정

`WatchTower3D.on_field(tree, merc_id)`로 지상에 출전한 용병을 확인해 탑 배치와 원정 출발에서 제외한다. 교전이 끝나면 다시 배치할 수 있다. 감시탑의 기본 재건 비용인 목재 10과 석재 5는 체력 1을 복구할 때도 차감한다. 수리 계획이 바뀐 경우 HUD가 비용을 갱신하고 결제를 보류한다. 지연 치유와 사격, 연쇄 번개는 대상과 장면의 유효성을 확인한다.

`85686a6` 기반 `fix/combat-recovery-3d` 커밋 직전 작업본에서 Godot 4.7.1로 검사했다. 각 검사에 별도 APPDATA와 LOCALAPPDATA를 사용했다. 로그는 검증 PC의 `D:/game-art/combat-push-20261220/<name>.log`에 있다.

- `Godot_v4.7.1-stable_win64_console.exe --headless --audio-driver Dummy --path . --fixed-fps 60 --quit-after 2400 --script res://tests/<name>_test.gd`
- `baseline_3d_health` PASS 31/31, `lingering_assignment_3d` PASS 30/30, `repair_cost_3d` PASS 39/39, `dungeon_expedition` PASS 93/93, `lingering_save_3d` PASS 35/35.
- `Godot_v4.7.1-stable_win64_console.exe --headless --audio-driver Dummy --path . --max-fps 90 --quit-after 2400 --script res://tests/deferred_combat_3d_test.gd` PASS 17/17.

첫 임포트 중 채석장 리소스 로딩 오류가 있었고, 임포트 후 위 6개 검사는 오류 없이 종료했다. 이 브랜치에는 별도 PC HUD나 트리포 모델을 포함하지 않았다. 분리 브랜치의 전체 캠페인과 렌더링 화면은 검증하지 않았다.

## 2026-12-20 마을과 전투 통합

`integration/v3-combat-village`의 9486a8b 작업본에 PC HUD 877dc91과 전투 수정 35cd20f를 통합했다. 13명의 기본 공격 A·B와 대기 자세를 각각 78개 관절에 연결했다. 아린은 물결 휘두르기와 사선 올려치기를 쓴다. 공격 준비와 피해 판정은 애니메이션의 release 표식을 따르고, 실제 투사체는 무기 끝에서 출발한다. 전경 카메라는 전경이 열린 동안에만 씬에 둔다. 4라운드 암살자 분산 실험은 적용하지 않았다.

Godot 4.7.1에서 저장 경로를 분리해 실행했다. 검증 PC 로그는 `D:/game-art/integration-release-20261220/`에 있다. 명령에서 <name>은 아래 검사명이다.

- `Godot_v4.7.1-stable_win64_console.exe --headless --audio-driver Dummy --path . --fixed-fps 60 --quit-after 2400 --script res://tests/<name>_test.gd` 로 pc_hud_input_3d 15, lingering_assignment_3d 30, repair_cost_3d 39개 PASS.
- 같은 명령에 `--fixed-fps 60` 대신 `--max-fps 90`으로 baseline_3d_health 31, deferred_combat_3d 17, merc_attack_direction_3d 47, vfx_integration_3d 51, skill_vfx_3d 368개 PASS. 연속 일제사격은 실시간 잠금 때문에 가속 모드 결과와 차이가 있다.
- `--max-fps 60 --verbose`로 advanced_vfx_3d 408개 PASS. 물약 음향을 정리한 뒤 종료한다.
- `D:/game-art/tripo-attacks-20261219/`의 combat.gd와 skills.gd를 같은 헤드리스 환경에서 고정 표적으로 검증했다. 13인 52회 기본 공격과 13개 기술 PASS. 전경 진입, 픽셀 전환, 원래 카메라와 일시정지 복구를 두 번 확인했다. 새 게임 전체 캠페인과 모든 지형의 렌더링은 검증하지 않았다.
