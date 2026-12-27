## 2026-12-20 룬 조합과 전투 연계

> 2026-12-23: 이 절의 룬 규칙은 옛것이다. 지금 규칙은 맨 아래 "룬 재기획 첫 버전 14종".

룬 17종과 조합식 21개를 통합했다. 공방·부대장·망령 회수는 tests/rune_workshop_3d_test.gd, 실시간 전투는 tests/rune_actions_3d_test.gd, 던전은 tests/dungeon_rune_test.gd와 tests/rune_panel_effects_test.gd에서 검증한다.

- Runes3D.combination, resolve의 pairs, active, select_leader, preview, price로 조합·활성 슬롯·미리보기를 공유한다. fuse는 선택 재료 배열과 거래 ID를 선택 인자로 받는다(carve는 2026-12-23에 삭제). 같은 거래 재시도에는 같은 ID를 전달한다.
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

## 2026-12-21 던전 전투창: 스킬 · 3D 무대 · 방 분리 (던전세션)
- 스킬: `DungeonPanelBattle.skills_of(merc)`가 `ElementSkills3D.unlocked()`를 읽는다(스킬 배정이 바뀌면 자동 반영). 공격 차례에 준비된 스킬이 있으면 평타 대신 쓴다(높은 칸부터). 범위(radius·width·cone·self_aoe·area)=적 전원, count=그 수, 나머지=한 명. 기절·둔화·화상 적용. 노드 화면에 용병별 "스킬 바로 쓰기" 버튼(`use_skill`). 신호 `skill_cast`.
- 무대: `dungeon_battle_stage.gd`가 MercModel3D·MonsterModel3D를 세운다(없으면 도트). 돌진·깜빡임+밀림·쓰러짐(임시, 정식 모션은 `_hurt`/`_fall` 교체). 캐릭터는 마을 크기 그대로 두고 방을 `DungeonRoom3D.UNIT = ACTOR_SCALE / 0.32`배 키운다(MercModel3D가 매 프레임 월드 크기를 다시 정해서 캐릭터를 줄일 수 없음). 큰 몬스터는 키 제한.
- 방: `dungeon_room_3d.gd`(카메라·조명·자리 + 임시 돌방). `assets/production/dungeon_rooms/ne_ruins.glb` / `ne_crypt.glb`(또는 .res 메시)를 넣으면 그것을 쓴다. 좌표: 바닥 y=0, 아군 -X, 적 +X, 뒷벽 z≈-4.8.
- 적 외형: 망령=wandering_wraith, 수호자=funeral_bellkeeper, 해골 궁수=skeleton_warrior(해골 궁수 모델 없음 — 필요).
- 남은 문제(이번 범위 아님): 난이도 — 일반 등급 원정대는 거의 전멸, 유니크 이상은 거의 무손실. 스킬 추가로 상위 등급이 더 강해졌을 수 있다.
- 테스트: `dungeon_expedition_test` 93/93, `dungeon_rune_test` 43/43(스킬 6개 추가).

## 던전 전용 몬스터 7종 (2026-12-23, 던전세션, 미커밋)

- 고대 유적 석상 테마. 던전에만 나오고 게이트 웨이브에는 나오지 않는다. 도트 시트는 없다(3D만).
- `scripts/dungeon_battle_stage.gd` `ENEMY_LOOKS`: skeleton→석상 파수병 `statue_sentinel`, shield→태양 방패지기 `sun_shieldbearer`, archer→빛의 눈 `light_eye`, wraith→가면 사제 `masked_priest`, knight→짐승머리 처형자 `lion_executioner`, warden→폐허 `sun_colossus` / 묘실 `bell_high_priest`.
- 묘실(`ne_crypt`)은 `MonsterModel3D.set_glow()`로 눈·균열 빛을 청록으로 바꾼다.
- 이름만 바뀌었고 체력·공격력·내부 kind 값은 그대로다. 특수 행동(부서짐, 대신 맞기, 화상, 흡혈, 기절, 전체 공격, 느려짐)은 아직 없다.
- 원본: `D:/game-art/dungeon-monsters-20261223/models/source/<id>.py`(공통 `temple.py`). 다시 만들기: `models/b.sh <id> save` → GLB를 `assets/production/ai_monsters/models/<id>/`로 복사 → `--import`.

## 레전더리 후보 4명 새 기술 16개 (2026-12-23, 캐릭터제작_클로드, 미커밋·미배정)

- 정의는 `ElementSkills3D.SKILLS`의 `axe_legend_*`, `dagger_legend_{footfall,cross,ankle,turned}`, `bow_legend_{read,heel,guide,survey}`, `s_moon_needle`·`s_tack`·`s_knot`·`s_dark_seam`(모두 `candidate: true`).
- 규칙 `scripts/legendary_kits_3d.gd`, 지속 효과 `scripts/legendary_fields_3d.gd`, 그림 `scripts/vfx/skill_legendary.gd`. `cast()`는 kind가 `legend_`로 시작하면 넘긴다. `mercenary_actor_3d.gd`는 평타 배수(`might`)와 평타 적중(`basic_landed`)만 부른다.
- 테스트 `legendary_kits_3d_test` 173/173, `skill_vfx_3d_test` 585/585, `baseline_3d_health_test` PASS. `weakness_fracture_3d`, `advanced_vfx_3d`, `squad_tactics_3d`, `vfx_integration_3d`의 실패는 이 연결을 뺀 사본에서도 같다.
- 남은 일: 모델 등록 뒤 무기 끝·박자 확인, 배정, 던전 전투창(`skills_of`) 처리. 지금은 `radius`가 있으면 적 전원 공격으로 읽어서, 배정하면 `bow_legend_heel` 같은 단일 대상 기술도 전원을 때린다.
- 구성표와 캡처: `D:/game-art/legendary-chars-20261223/skills/README.md`.


## 2026-12-23 던전 기술 대상 수 · 몬스터 특수 행동 · 전투창 끊김 (던전세션, 미커밋)

- 대상 수: `DungeonPanelBattle.target_count(def)`가 `kind`로 정한다. `radius`/`width`만으로 전원 판정하지 않는다. 반경 3 이하 폭발은 3명, 그보다 크면 전원. `power`가 없는 지원 기술 4개(철의 군기·낮은 연막·후퇴 쐐기·그림자 미끼)는 던전에서 쓰지 않는다(전에는 전원 1배 공격으로 잘못 나갔다).
- 새 액티브 기술을 추가하면 `tests/dungeon_rune_test.gd`의 `TARGETS` 표에도 넣어야 통과한다(현재 94개).
- 특수 행동: `DungeonExpedition.ENEMY_TYPES`의 `special`/`guard`, 묘실 보스는 `CRYPT_WARDEN`. 예고 중에는 `unit.charge`에 노리는 용병이 들어 있고 전투창이 이것과 `cd`를 읽어 붉은 원을 채운다. 기절·둔화를 걸면 늦어진다. 집중 지정한 적은 방패지기가 대신 맞지 못한다.
- 끊김: 창을 열 때마다 용병 모델을 다시 읽던 것이 원인. 출발하면 `ExpeditionUI3D._warm_models`가 뒤에서 읽고 원정이 끝날 때까지 들고 있다. 게임 하나만 켠 실측: 첫 열기 1140→119ms, 다시 열기 약 800→30ms.
- 난이도(등급·레벨별 250회, 물약·룬 없음, 유적 완주율 전→후): 일반1 32→39%, 일반5 72→76%, 레어1 83→89%, 레어5 이상 100→100%. 끝난 뒤 남은 체력은 0~7%p 감소.
- 테스트: dungeon_rune 60, dungeon_expedition 93, rune_panel_effects 24, dungeon_prep_ui_3d 27, baseline 31, monster_models_3d 121, monster_attack_3d 85, monster_specials_3d 98, legendary_kits_3d 173, sound_expedition 14, dungeon_runtime_integration PASS. `dungeon_village_actor`는 FAIL 6(테스트는 밤에 출발하는데 게임 규칙은 "낮에만 출발"이라 거부됨. 이번 변경과 무관, 테스트를 고쳐야 함).
- 던전에 아직 없는 효과: 이동 불가, 표식·약점, 대기 단축·환급, 밀기·끌기, 방어 감소, 군기·연막·쐐기·미끼, 피해 나눔·매듭 폭발, 연속 타격, 처형, 불씨 옮김, 조건부 추가 피해, 역할·체력 기준 표적 고르기.


## 2026-12-23 던전 상태 그림 · 이름표 다듬기 (던전세션, 미커밋, 보이는 것만)

- `scripts/dungeon_battle_fx.gd`(신규): 화상=등 뒤 불꽃과 불티, 기절=머리 위 별, 느려짐=얼음 결정·가라앉는 고리·처진 몸짓, 태양 심판=뒤쪽 빛기둥과 바닥 균열, 흡혈=사제에게 흐르는 줄기, 대신 맞기=휜 방패 막. `scripts/vfx`의 Fire·Frost·Contact·Currents·Geometry를 재사용한다.
- 화상·느려짐은 전투 값(`burn_left`·`slow_left`)이 남아 있는 동안만 붙는다. 기절은 전투에 상태값이 없어 전투창이 `cd` 증가로 확인한다.
- `scripts/dungeon_battle_labels.gd`(신규): 글자를 무대 위 2D로 그리고, 캐릭터와 다른 글자를 피해 가장 가까운 빈자리에 둔다. 여럿이 걸리면 "모두 느려짐"처럼 한 번만 쓴다.
- 적이 서는 자리는 전투창의 `SPOTS`/`BOSS_SPOTS`(보이는 자리만, 적 번호와 공격 순서는 그대로).
- 전투 규칙 파일(`dungeon_panel_battle.gd`, `dungeon_expedition.gd`)은 이번에 바꾸지 않았다.

## 스킬 단계 시험판: 네브·녹시아 (2026-12-23, 캐릭터제작_클로드, 미커밋)

- `scripts/skill_ranks_3d.gd`의 `KITS`에 있는 외형(`legend_neb`, `legend_noxia`)만 다섯 기술을 1레벨부터 쓰고 레벨마다 1점으로 3단계까지 올린다. 두 외형은 `rigs.json`과 고용 목록에 없다. 나머지 용병은 `UNLOCK_LEVELS` 그대로다.
- `ElementSkills3D.slots_for()`가 이 외형이면 단계가 적용된 `def`와 `rank`를 돌려준다. 2단계 = `SKILLS`의 수치. 단계는 용병 meta `skill_ranks`("13121")라 저장 코드는 그대로다.
- 장부(`merc_detail_window_3d.gd`)는 이 외형일 때만 점수·올리기·자동 배분·초기화를 보인다.
- `dungeon_panel_battle.gd`는 건드리지 않았다. 3단계 새 효과(`leap`, `wound`, `burst`, `hops`, `again`, `echo` 등)는 던전에서 나오지 않는다.
- 테스트 `skill_ranks_3d_test` 109/109, `baseline_3d_health_test` PASS. 시험 실행과 비교표: `D:/game-art/legendary-chars-20261223/skills/LEVELS.md`.

## 2026-12-23 룬 공방 새기기 제거 · 공방 레벨 저장 (던전세션, 미커밋)

- `Runes3D.carve`, `carve_block`, `CARVE_COST`를 지웠다. 기본 룬은 던전 전리품으로만 새로 생긴다(망령은 되찾기).
- 공방 레벨 1/2/3 = 두/세/네 원소 합성. 기준은 `Runes3D.fuse_level(result)`, 화면 목록은 `recipes_at(level)`. 비용·효과·조합식·발견 규칙은 그대로.
- 저장 버그: 간판(`shop_signs_3d`)도 `service_type` 메타가 있어 저장 때 공방·대장간 레벨이 1로 덮였다. `Runes3D.is_smith`, `Smithy3D.is_smithy`, `EngineerWorks3D.is_engineer`가 `service_buildings_3d` 그룹만 인정하게 고쳤다. engineer_stone_wall_3d_test의 저장 확인이 수정 전 실패(30/31), 수정 뒤 통과(31/31).
- 테스트: rune_workshop_3d 116, rune_system_3d 40, rune_materials_3d 27, shop_interior 53, baseline_3d_health 31, save_game_3d 30, command_hud_3d 372, village_facility_service 26, dungeon_rune 63, dungeon_expedition 93, rune_panel_effects 24 모두 통과. rune_actions_3d는 32 통과 1 실패("Seo piercing arrow…")이며 수정 전에도 같다.
- 룬은 새 기획 세션이 다시 설계한다. 획득량 계산과 조사 결과: D:/game-art/rune-workshop-20261223/NOTES.md

## 2026-12-23 한손검 맞바꾸기 (캐릭터제작_클로드, 미커밋)
- 규칙과 무기 기준표: `scripts/merc_swords_3d.gd`. 한손검 용병 9명(세릭·리아·다온·가렛·카일·시아·레나·발테르·바르크)끼리만 맞바꾼다. 다른 무기는 이유를 보여 주고 막는다. 능력치는 그대로다.
- 누구 검을 들었는지는 용병 메타 `sword_owner`(검 주인 id)에 둔다. 저장 형식은 바꾸지 않았다. `EquipmentInventory`는 저장되지 않고 용병 창이 다른 경로를 봐서 쓰지 않았다.
- 용병 창 장비 칸에서 바꾸고 되돌린다. 밤, 원정 중, 전장에 있을 때는 막는다. 남의 검을 들고 죽으면 망령이 그 검을 들고 나오고, 쓰러뜨리면 주인이 되찾는다.
- 한계: 장부·고용 그림과 감시탑 2D 그림은 원래 검이다. 주점 손님과 훈련장은 무기를 들지 않는다.
- 검사: `tests/merc_swords_3d_test.gd` 46개 통과. 화면: `D:/game-art/weapon-swap-20261223/ingame/`(`capture.gd`로 다시 찍는다).

## 2026-12-23 룬 재기획 첫 버전 14종 (던전세션, 미커밋)

- 룬 id는 원소 글자(f 불, w 물, a 바람, e 대지)를 정렬한 것: f w a e ff ww aa ee fw af ef aw ew ae. 자원 이름은 `rune_<id>`, 도감은 `rune_known_<id>`. 원소로 표현되지 않는 룬은 DEFS에 `elements`를 적으면 되고, 읽을 때는 `Runes3D.elements_of`만 쓴다.
- 합치기 결과는 `Runes3D.combine` 한 곳에서만 정한다. 제단 칸은 넣은 룬의 수이고 합성 룬도 재료 하나다. 결과가 없는 조합은 "아직 준비되지 않은 조합"이고 룬과 골드를 쓰지 않는다. 원소 합이 4를 넘을 때의 규칙은 사용자가 아직 정하지 않았다.
- 공방 2·3레벨은 잠겨 있다(`READY_LEVEL`). 이미 올린 레벨은 저장에 남는다. 나누면 원소를 모두 돌려준다. 장착만으로 생기던 반응은 없어졌다.
- 전투 효과는 `rune_combat_3d.gd` 한 곳이 밤 전투와 던전 패널 전투를 함께 맡는다. 룬 피해는 다른 룬을 부르지 않고, 공격 한 번에 룬마다 한 번, 적 8명까지, 용병 기본 공격력만 쓴다. 묶임·얼림 뒤 4초 면역, 정예 절반, 보스 4분의 1.
- 그림: `rune_vfx_3d.gd`(한 번 나오는 것), `rune_marks_3d.gd`(걸려 있는 동안). 화면 오른쪽이 -Z라서 납작한 그림은 카메라 방향(Geo.view)으로 돌려야 보인다.
- 옛 저장은 `SaveGame3D.apply` 첫머리의 `Runes3D.migrate_save`가 보관함, 장착, 도감, 돌아오지 않은 망령까지 옮긴다.
- 던전 룬 양은 `dungeon_expedition.gd` 위쪽 상수(보스 2, 정예 100%, 늦은 귀환에도 유지).
- 검사: rune_actions_3d, rune_panel_effects, rune_system_3d, rune_workshop_3d, rune_materials_3d, dungeon_rune, dungeon_expedition, save_game_3d. 세기 표와 손볼 후보: D:/game-art/rune-first-20261223/NOTES.md
- 남은 실패: weakness_fracture 1, weight_break 1(룬 작업 전부터). element_skills "ice spikes slow once they land"는 되었다 안 되었다 한다(세 번 중 두 번 실패). 0.5초 뒤 떨어지는 기술을 0.6초에 검사해서다. 사본에서 1.2초로 늘리면 네 번 모두 통과한다. 원본 테스트는 고치지 않았다.

## 2026-12-23 망령 3D 통일 (캐릭터제작_클로드, 미커밋)
- `ghost_actor_3d.gd`: 용병 망령은 `MercModel3D`(죽을 때 든 무기), 병사 망령은 `MilitiaDisplay3D`, 던전 몬스터 망령은 전투창과 같은 `MonsterModel3D`. 모두 `shaders/ghost_body_3d.gdshader` 한 가지로 보라를 입힌다. `ghost_figure.gdshader`는 추모관 2D 그림용이라 쓰지 않았다.
- 능력치, 행동, 되찾기, 저장 형식은 그대로다. 공격 준비 동작만 다음 공격 시각에 맞춰 미리 보인다.
- 2D로 남는 외형: 이브(`field_alchemist`), 예전 저장의 비앙(`beastkin_archer`). 전투용 3D 모델이 없다.
- `ghost_spawn_mix.gd`: 돌아올 망령의 모델을 낮에 하나씩 미리 읽는다. 없으면 해 질 때 10명 약 1.2초, 30명 약 2.6초 더 멈춘다.
- 성능(1600x900, 망령 30명): 평균 7.1ms에서 9~11ms, 그래픽 메모리 0.76GB에서 1.56GB. 10명은 프레임 시간이 같다.
- 검사: `tests/ghost_figure_3d_test.gd` 50개. 화면과 측정: `D:/game-art/ghost-3d-20261223/`(`capture.gd`).

## 2026-12-24 용병 특성, 이름 바꾸기, 특성 치료 (용병 특성 세션)

- 규칙, 숫자(`N`), 확률, 특성 표(`TRAITS`), 레전더리 고정 표(`LEGENDS`), 어긋나는 짝(`CLASH`)은 모두 `scripts/merc_traits_3d.gd`에 있다. 다른 파일은 짧게 부르기만 한다. 오토로드는 `/root/이름`으로 찾는다.
- 저장은 `MercenaryData`의 문자열·숫자 meta다: `traits`, `traits_gained`(쉼표로 이음), `traits_lost`, `trait_events`, `trait_fed`, `cure_trait`, `cure_days`. 저장 형식은 바꾸지 않았다. 특성이 없던 저장은 `SaveGame3D._apply_mercs`에서 한 번 받는다.
- 난수는 `dice([...])`가 `MercCandidates.game_seed`와 날짜, 용병 id로 정한다. 저장을 다시 불러와도 결과가 같다. 전투 중 빗나감과 불씨만 보통 난수다.
- 밤 전투의 용병·망령과 던전 전투의 유닛은 `traits` 사전을 든다(일반 병사와 몬스터는 빈 사전). 밑줄로 시작하는 칸은 그 전투의 상태다.
- 특성이 있는 용병은 룬이 없어도 `RuneCombat.action`이 비지 않는다. 그래서 스킬도 룬을 낀 용병과 같은 길로 때린 사람을 넘긴다.
- 사망 기록 metadata에 `traits`가 남고 망령이 그것을 물려받는다(`GhostSpawnMix._try_spawn`).
- 쓰는 공개 함수: `VillageResources.apply_transaction / add / get_amount / get_food / get_food_efficiency`, `PopulationConsumption.get_tick_state`, `GameTime`. 알림은 `command_hud_3d._event`(ghost_actor_3d가 쓰던 것과 같다).
- **요청(고치지 않은 파일)**
  - `village_supply_ui.gd` `RESOURCE_NAMES`에 `"forgotten_tear": "잊힌 이의 눈물"`을 넣어야 자원 창에 이름이 보인다. 그림은 `ui/icons/items/forgotten_tear.svg`.
  - `pc_command_hud_3d.gd` 밤 용병 카드에서 긴 이름(6자쯤부터)이 양끝에서 잘린다. 이름은 8자까지 되므로 글자를 줄이거나 말줄임이 필요하다. **완료(2026-12-25, 던전세션)**: 카드 폭에 맞춰 글자를 줄이고, 가장 작은 글자(11)로도 안 들어가면 "…"로 끝낸다. 전체 이름은 카드 설명 글에 나온다.
  - 대식가가 "잘 먹은 날"은 지금 아침 식사 결과로 판단한다. 밤 준비 식사와 이을지는 사용자가 정한다(`merc_traits_3d._eat`).
  - 길 위의 도적 싸움(`world_roads._battle`)의 용병 정보에 `"traits": MercCandidates.TRAITS.set_of(m)`을 넣고 `interval`에 `TRAITS.wait(...)`를 곱하면(`dungeon_expedition._start_battle`과 같게) 특성이 던전과 같은 규칙으로 일한다. 지금은 일하지 않는다.
- 검사: `tests/merc_traits_3d_test.gd` 165개. 분포, 난이도 비교, 다른 검사 결과와 한계: `D:/game-art/traits-20261224/BUILD.md`. 캡처 `tools/capture_traits.gd`, 비교 `tools/trait_night.gd`.

## 2026-12-23 룬 24종과 스킬 반응 24가지 (던전세션, 미커밋)

- 스위치와 모든 수치: `scripts/rune_config_3d.gd`(`on`, `RUNES`, `REACTIONS`, `HEALING`, 화면 제한). 끄면 14종만 있던 때처럼 돌고, 저장된 새 룬은 남는다. 첫 버전 14종의 수치는 바꾸지 않았다.
- 스킬에는 첫 칸 룬 하나만 붙는다. 스킬에 속성이 있으면 `속성+원소` 반응(`rune_reactions_3d.gd`), 없으면 그 룬의 스킬 효과. 여럿을 한꺼번에 때리는 스킬은 때리기 전 `Reactions.aim`, 다 때린 뒤 `settle`을 부른다. 부르지 않으면 처음 맞은 적이 반응 자리가 된다. 새 스킬의 `def`에는 `element`, `kind`, `power`, `radius`가 있어야 한다.
- 땅에 남는 효과: 밤은 `rune_ground_3d.gd`(화면에 6개, 용병마다 반응 하나), 던전은 `battle.rune_zones`. 같은 적은 같은 종류의 땅 효과에 한 박자에 한 번만 다친다.
- 룬과 반응 피해는 다른 룬이나 반응을 부르지 않는다. 특수 행동 중인 보스는 룬으로 멈추거나 밀리지 않는다(`RuneCombat.steady`).
- 조합은 `Runes3D.mix`: 조합식 → 없으면 닮은 룬과 남는 원소. 같은 룬만 올린 조합은 조합식이 있을 때만. `runes.py`와 20,450개 조합을 모두 견주어 같다.
- `EnemyActor3D._receive_hp(amount)`의 모양은 그대로다. 때린 쪽은 `_damage_source`로 넘긴다.
- 시험장(개발용): `tools/rune_lab.gd`, 실행은 `D:/game-art/rune-full-20261223/룬시험장.bat`. 보통 게임에는 나오지 않는다.
- 검사: rune_react_3d 92, rune_mix_3d 32, rune_panel_effects 85, rune_actions_3d 63, rune_system_3d 72, rune_workshop_3d 83, dungeon_rune 57, baseline_3d_health 31 모두 통과. frost_trace_3d는 얼음 스킬 + 불 룬이 화상 대신 반응을 일으키게 되어 기대값 하나를 바꿨다.
- 남은 실패: weakness_fracture 1, weight_break 1, dungeon_village_actor 6(모두 전부터). `skill_ranks_3d` 2: 용병 창의 단계 올리기 단추(`RankUp`)가 사라져서다. 2026-12-23 10:07에 들어갔고 12:16 사본에는 이미 없다. 룬 작업이 아니라서 고치지 않았다. **2026-12-24 해결**: 새 창 모양에 맞춰 다시 붙였다(미커밋, `D:/game-art/skill-rank-button-20261224/README.md`).
- 세기 표, 그림, 성능: `D:/game-art/rune-full-20261223/NOTES.md`

## 2026-12-24 대륙 지도, 길 잇기, 특산품 상단 (교역 지도 세션, 미커밋)

- 숫자와 지도 데이터는 `scripts/world_roads_data.gd`, 상태는 `scripts/world_roads.gd`(`service(tree)`로 얻음), 화면은 `scripts/continent_map.gd`. 지도 창의 '대륙' 단추로 연다.
- 특산품은 이름만 있고 `VillageResources`에 넣지 않는다. 골드와 자재는 `apply_transaction`으로만 오간다. 상단 돈은 아침 `phase_changed`에서 들어오고, 자동 저장은 그 뒤에 돈다.
- 저장 키는 `world_roads`. 없으면 이은 길도 상단도 없음. 길목 id를 바꾸면 예전 저장에서 그 길이 사라지므로 이름만 바꾼다.
- 이웃 나라 네 곳(`Data.NEIGHBOR`: 붉은 문, 하르벤, 갈매기항, 물새섬)은 처음에 잠겨 있다. 휴전 규칙이 생기면 `WorldRoads.service(tree).neighbor_open = true` 한 줄로 연다. 저장에 `neighbor_open`으로 남고, 없으면 잠김. 잠겨도 이미 이은 길은 그대로 쓴다.
- 검사: world_roads_3d 71, save_game_3d 30, baseline_3d_health 31 통과. 화면, 균형 계산, 약점: `D:/game-art/world-map-20261224/README_v2.md`(1차는 `README.md`).

## 2026-12-24 자원 쓸 곳: 석재, 시장 총액, 밤 준비 (자원 세션, 미커밋)

- 기획 `D:/game-art/resource-sinks-20261224/PLAN.md`, 결과와 잰 값 `BUILD.md`(같은 폴더).
- **버는 양**: 광부 간격 3초(`miner_3d.gd`). 시장과 연금술 길드가 하루 총액 하나를 함께 쓴다(`VillageServices3D.MARKET_GOLD`, 마을 크기별 200/300/400/500). 파는 거래의 확정 콜백으로 `take_sale(골드)`을 넘기므로, 새 판매 통로를 만들면 같은 콜백을 꼭 붙인다. 넘으면 코드 `market_closed`.
- 길 값은 `world_roads_data.gd`의 COST_BASE, COST_PER_100, 상단 이익은 PROFIT_PER_100.
- **밤 준비**: 상태와 거래는 `night_prep_3d.gd`(`service(tree)`), 성문 앞 함정과 기름은 `night_field_3d.gd`, 창은 `night_prep_ui.gd`. 숫자는 두 파일 맨 위 "조정할 숫자"에 모여 있다. 상태는 날짜에 묶이고 아침에 지워지며 `_last`에 기록만 남는다.
- 바리스타와 마력탑은 `is_loaded`, `is_charged`로 묻는다. 식사는 Actor의 `meal_attack_multiplier`, `meal_damage_taken_multiplier`다. 부모가 world3d 그룹일 때만 받으므로 던전 Actor는 빠지고, 망령은 merc_data만 물려받아 옮겨 가지 않는다.
- 함정과 기름은 성문에서 50 앞에 있다. 40보다 가까우면 비스듬한 화면에서 성문 탑에 가려 안 보인다. 충돌이 없고, 길 찾기는 정적 충돌체만 읽으므로 길을 막지 않는다.
- `night_prep_3d.gd`는 `SaveGame3D`가 preload한다. 자동 로드 이름을 직접 쓰면 `--script` 테스트에서 저장까지 함께 깨진다. `/root/이름`으로 찾는다.
- 저장 키 `night_prep`, `market`. 없으면 안 넣음, 안 팔았음으로 읽는다. 낸 자원은 저장된 자원에서 이미 빠져 있어 불러올 때 더하거나 빼지 않는다.
- "오늘 할 일"의 줄은 `pc_command_hud_3d.gd`의 `_day_slats`. 앞 네 줄, 밤 준비, 오늘 밤 적까지 여섯 줄이고 한 줄 더 들어갈 자리가 있다.

## 2026-12-24 길 위의 일행, 도적, 이벤트 (교역 지도 세션, 미커밋)

- 기획 `D:/game-art/road-travel-20261224/PLAN.md`, 결과와 잰 값 `BUILD.md`(같은 폴더). 단추를 누르면 바로 이어지던 `link()`는 없어졌다. 이제 `send_party(갈 곳, 호위 id들)`이다.
- 숫자(속도, 위험, 도적, 졌을 때 잃는 양)는 `world_roads_data.gd` 위쪽, 이벤트 10개의 글과 숫자는 `road_events.gd`, 상태와 규칙은 `world_roads.gd`, 화면은 `continent_map.gd`.
- 일행은 해 질 때(`_commit`) 여행 번호를 받고, 도적과 이벤트가 그 자리에서 정해진다. 운은 `game_seed`, 여행 번호, 떠난 날로만 정하므로 다시 불러와도 같다. 새로 우연을 넣을 때도 `_seed_of`를 쓴다.
- 길 위의 용병은 `DungeonExpedition.away_ids()`에 "road"로 들어간다. 밤 출전, 감시탑, 병상, 목욕, 던전 편성, 검 맞바꾸기가 모두 이 함수로 거르므로 따로 고치지 않았다. **새로 용병을 고르는 화면을 만들면 이 함수로 거른다.**
- 도적 싸움은 `DungeonPanelBattle`을 화면 없이 끝까지 돌린다. 도적은 기록부에 남지 않고, 호위는 체력 20%까지만 떨어진다.
- 저장 키는 그대로 `world_roads`이고 안에 `parties`, `serial`, `trips`, `caravans`, `seen`이 늘었다. 없으면 빈 값이다. `risk`가 없는 예전 상단은 약속한 돈을 그대로 받는다.
- 검사: `tests/road_parties_3d_test.gd` 120개, `tests/world_roads_3d_test.gd` 72개.

**공용 HUD 담당에 요청 → 완료(2026-12-25, 던전세션)**: `pc_command_hud_3d.gd`의 `_day_slats()` 첫 줄 `var out := []` 바로 아래에 두 줄을 넣어 주세요. 앞 네 줄만 보이므로 꼭 맨 앞이어야 합니다. 넣지 않아도 지도 단추의 느낌표와 아침 알림으로 이벤트가 온 것을 알 수 있습니다.

```gdscript
	for p in load("res://scripts/world_roads.gd").service(get_tree()).asking():   # 길 위의 이벤트(2026-12-24)
		out.append(["road%d" % p.id, _icon("dock_map"), "길 위의 일행이 묻는다", "보기", func(): get_tree().get_first_node_in_group("world_map_overlay").open_party(p.id), false])
```

## 2026-12-25 끊김 줄이기 (던전세션, 미커밋)

- 원인 조사 `D:/game-art/stutter-20261224/README.md`, 넣은 것과 전후 숫자 `BUILD.md`(같은 폴더).
- **나눠 세우기**(`first_encounter_spawner_3d.gd`): 실제 웨이브의 적은 밤이 되는 순간 모두 만들어 `_enemies`와 `_surge_wait`에 바로 들어가지만, 월드에 넣는 일은 `_placing`에 쌓아 한 프레임에 4ms(`PLACE_USEC`)씩 한다. 그래서 밤 시작 뒤 몇 초 동안은 `get_enemies()`에 **부모가 없는 적**이 섞인다. 위치나 그룹이 필요하면 `is_in_group("enemies_3d")`로 거른다. 수는 `get_enemy_count()`, `lingering_count()`, `surge_status()`가 처음부터 맞게 준다. `enemies_3d` 그룹의 수만 세면 처음 몇 초는 적게 나온다.
- 아침이 오거나 아직 안 선 고비를 당기면 남은 적을 그 자리에서 모두 세운다(`_place_all`). 고정 수 테스트 웨이브는 전처럼 한꺼번에 선다. 망령은 전처럼 밤이 되는 순간 한꺼번에 나온다.
- **나무는 길을 다시 굽지 않는다**(`tree_3d.gd`): 베거나 다시 자라도 굽지 않는다. 심을 때(`_ready`)와 없어질 때만 한 번 알린다. 벌목장 나무는 첫 굽기보다 늦게 심어져 길 그물에 없었는데, 전에는 첫 나무를 벨 때 우연히 채워졌다.
- **낮에 미리 읽기**(`ghost_spawn_mix.gd`): 오늘 밤 나올 망령, 적, 용병의 모델을 1초에 하나쯤 뒤에서 읽어 들고 있는다. 새 몬스터 외형은 `MonsterModel3D.RIGS.LOOKS`에 있으면 저절로 들어간다.
- `MonsterSprite3D.pool()`과 `ElementSkills3D.pool()`은 이제 같은 배열을 돌려준다. **받은 배열을 고치지 말고 `duplicate()`해서 쓴다.**
- 검사: `tests/spread_spawn_3d_test.gd`(수, 종류, 순서, 자리, 난수, 망령 1회, 승리 판정, 밤 저장, 나누는 중의 아침), `tests/tree_walk_3d_test.gd`(벤 나무 옆 140번 걷기, 새 건물 뒤의 길).
- **요청(고치지 않은 것)**
  - `pc_command_hud_3d.gd` 밤 부대 깃발(`_draw_banner`)의 부대장 이름도 8자면 뒤가 잘린다("가나다라마바사아" → "가나다라마바"). 이번에 허락받은 곳이 아니라 그대로 두었다. → 아래 "큰 밤 전투"에서 고침.

## 2026-12-25 큰 밤 전투 빠르게 (던전세션)

- 전후 숫자와 제안 `D:/game-art/battle-perf-20261225/BUILD.md`. **전투 규칙은 그대로**다. 같은 시작 조건으로 매 틱 모든 적·아군의 자리, 체력, 상태, 목표, 피해, 공격 대기를 견줘 같음을 확인했다.
- **공성 대상 찾기**는 `SiegeTarget3D.nearest(tree, point, limit, skip)`을 쓴다. 외곽 상자를 물리 틱마다 한 번만 꺼낸다. 같은 틱 안에 건물을 옮기면 다음 틱부터 반영된다.
- **불빛**(`NightLight3D.lit_at`)도 자리와 반지름을 틱마다 한 번 모은다. 켜짐은 부를 때마다 본다. 들고 움직이는 불빛을 새로 만들면 한 틱 늦을 수 있다.
- 적이 용병을 찾을 때 거리부터 잰다. 새 특성이 "적이 더 가깝게 치는 값"(`merc_traits_3d.gd::lure`)을 키우면 **`LURE_MAX`도 같이 올려야 한다.**
- **병사 몸동작**은 한 화면에 물리 틱이 몰리면 첫 틱만 바로 옮기고 나머지는 그리기 전에 한 번에 옮긴다(`MercenaryActor3D._process`). `MercenaryActor3D`를 잇는 클래스가 `_process`를 만들면 `super(delta)`를 부른다.
- 성벽 체력 막대와 건물 이름표는 카메라나 마우스가 움직이면 바로, 아니면 여섯 화면마다 다시 그린다.
- 부대 깃발의 대장 이름은 용병 카드처럼 글자를 줄이고, 그래도 넘치면 글자 폭만 좁혀 8글자를 다 보인다(`pc_command_hud_3d.gd::_draw_banner`).
- 검사: `tests/battle_scan_3d_test.gd`(빠른 찾기가 옛 방식과 같은 답인지 600곳씩 세 번).

## 2026-12-25 왼쪽 적 목록 (던전세션)

- 전후 숫자와 조사 결과 `D:/game-art/battle-perf-20261225/BUILD2.md`. 전투 규칙은 그대로다.
- 전투 중 왼쪽 목록(`pc_command_hud_3d.gd::_refresh_slats`)은 있던 줄을 다시 쓰고 글자, 그림, 칩 숫자만 바꾼다(`_fill_slat`). 줄은 `_night_slats()`의 첫 칸(id)으로 짝짓는다. **같은 id의 줄은 누를 때 할 일, 칩이 있는지, 붉은 판인지가 늘 같아야 한다.** 달라져야 하면 id를 다르게 준다.
- 낮 목록은 줄마다 누를 때 할 일이 달라 전처럼 새로 만든다.
- 적 목록의 작은 그림도 낮에 미리 읽는다(`ghost_spawn_mix.gd::_night_paths`).
- 검사: `tests/enemy_slats_3d_test.gd`(다시 쓴 목록이 새로 만든 목록과 같은지 25번).

## 2026-12-26 걷기와 달리기 동작 다시 만들기

- 용병 12명의 `carry`, 주민 6명의 `walk`, 병사 2종의 `walk`와 `run`을 UAL1(CC0)의 Walk, Jog_Fwd에서 옮겨 구웠다. 예전 것은 A자 기본 자세에 흔들림만 얹어 다리와 팔이 벌어져 있었다.
- 도구: `tools/bake_gait.gd -- apply`. 캐릭터별 값은 `TUNE`. 병사 팔은 예전 값을 그대로 둔다.
- 보폭을 바꾸면 출력의 `travel`을 `VillageBody3D.STRIDE`에, 병사 달리기의 `unit`을 `RUN_STRIDE`에 옮겨 적는다. 틀리면 발이 미끄러진다.
- 통과: baseline_3d_health, militia_motion, villager_life, merc_swords, brace_strike, sidestep_thrust, town_npcs, ghost_figure. 변경 전 파일로도 실패하는 것: advanced_vfx, weight_break(늘), skill_vfx의 저격 시간, soldier_ghost_return의 궁수 사격(가끔).
- 남은 것: 긴 로브 용병 둘(temple_healer, grove_herbalist)은 무릎을 들 때 옷이 조금 뚫린다.

## 2026-12-26 성문 길목 따로 떼기 (던전세션)

- 전후 숫자와 확인한 것 `D:/game-art/battle-perf-20261225/GATE.md`. 사용자가 승인한 "가"안이라 길 지도 파일(`navigation_manager_3d.gd`, `navigation_policy_3d.gd`)을 고쳤다.
- **마을 성문 넷은 이제 전체 굽기에 들어가지 않는다.** 굽기가 끝나면 `gate_nav_cut_3d.gd`가 성문 자리의 다각형을 떼어 성문마다 작은 region 하나로 만들고, 열림용과 닫힘용 지도 두 장을 들고 있는다. 여닫기, 붕괴, 수리는 `NavigationPolicy3D.gate_changed(gate)` 한 줄로 지도만 갈아 끼운다. **`nav_rebuild_count`는 늘지 않는다.** 성문이 바뀐 것을 굽기 횟수로 기다리면 안 된다.
- 지도가 실제로 바뀌는 데는 전처럼 1초쯤, 바쁠 때는 2초 가까이 걸린다(엔진이 뒤에서 바꾼다).
- 성벽, 건물, 들판에 따로 세우는 `Gate3D`는 전처럼 전체를 다시 굽는다. 굽는 도중에 바뀐 성문은 결과를 놓을 때의 상태를 따른다.
- region 두 개를 `enabled`로 켜고 끄면 안 된다(꺼 둔 쪽의 변도 이음새로 세어 열린 길이 끊긴다). `NavigationRegion3D` 노드는 월드에 하나라는 약속은 그대로라서 길목은 노드 없이 서버 RID로 둔다.
- 성문 모양이나 자리(`passage_size`, footprint)를 바꾸면 전체 굽기를 한 번 불러야 새 자리로 다시 떼어진다. 두 성문을 아주 가까이 붙이면 떼는 계산을 고쳐야 한다(파일 머리의 `shortcut:`).
- **같이 고친 원래 있던 문제 둘**
  - 문을 열자마자 내보낸 용병이 문 앞에서 멈췄다. 이제 성문이 바뀐 뒤 4초 안에 찾은 길이 막히면 포기하지 않고 다시 찾는다(`NavigationPolicy3D.path_outdated`, `mercenary_actor_3d.gd::_move_towards`).
  - 가까이에 용병도 닫힌 문도 없을 때 성문이 부서지면 적이 부서진 문 가운데에 영영 멈춰 설 수 있었다. 이제 향하던 문이 열리거나 부서지면 12칸 안의 적은 곧장 지나간다(`enemy_actor_3d.gd::_tick_move_route`).
- 검사: `tests/gate_passage_map_3d_test.gd`(열린 문 양방향, 닫힌 문, 부서짐과 수리, 무너진 성벽, 굽는 도중 여닫기, 바뀐 직후). `tests/gate_rubble_reach_3d_test.gd`의 "부서진 뒤 다시 굽는다"는 약속이 바뀌어 "굽지 않고도 길이 난다"로 고쳤다.

## 2026-12-26 밤 자리·돕기·추격 제한 (던전세션)

원인: 성문 진지의 대기 자리가 문에서 38~62 뒤라, 자리에서 22.5 안의 적만 상대하는 규칙으로는 문 앞 싸움에 닿지 않았다.

- 자리: `DefensePosts3D.gate_of(tree, post)`, `hold_spot(tree, gate, zone, line, k)`. 앞줄(근접) 문 안쪽 6.5부터, 마법사·치료사 11부터, 궁수 13.5부터. 가운데 문길(좌우 3.4)은 비운다. 네 성문이 같은 규칙이고, 전방·군사 구역·광장은 예전 자리 그대로다.
- 예비: `SquadRoster3D.RESERVE_EVERY = 3`. 병사 셋에 하나가 예전 부대 블록 자리에 남는다. 정예와 부대장은 예비가 되지 않는다. `hold_place(...)`가 `Vector3.INF`면 예비이거나 성문 진지가 아니다.
- 행동: `MercenaryActor3D.hold_at(gate, reserve)`가 켠다. `move_to_point`, `set_defense_zone`, `mount_wall`이 끈다. `set_defense_zone`을 직접 부르는 새 코드는 뒤이어 `DefensePosts3D.hold(tree, actor)`(정예)나 `hold_at`을 불러야 문 규칙이 붙는다.
- 던전, 성벽 위 사수, 징집한 용병, 플레이어가 지점을 찍어 보낸 용병은 `hold_gate`와 `helps`가 꺼져 있어 예전 규칙 그대로다.
- 낮 배치 화면(`post_preview_3d.gd`)도 새 자리를 보여 준다.
- 거리: 열린 문 밖 10칸까지, 문밖에서 아군을 때리는 적은 18칸까지 함께 친다. 예비는 문밖으로 나가지 않고, 문에서 12칸 넘게 들어온 적에게 나선다. 성 안에서 8칸 안의 적은 자리가 멀어도 지나치지 않는다.
- `tests/monster_roles_3d_test.gd`는 준비에서 부대 병사를 치운다. 예비 병사가 도우러 와서 "가장 가까운 용병"이 바뀌기 때문이다. 확인 문장은 그대로다.
- 시험: `tests/gate_hold_3d_test.gd`. 전후 비교와 남은 것: `D:/game-art/battle-perf-20261225/HOLD.md`.
- 공용 HUD에 요청할 것: `pc_command_hud_3d.gd`의 `post_pressed`는 서문을 누르면 아직 옛 집결 지점(문에서 63 뒤)을 비춘다. 성문 진지는 `DefensePosts3D.gate_of`의 위치를 비추는 편이 맞다. 고치지 않았다.

## 2026-12-27 · 균열 가고일 저공비행

- 5웨이브 정예 `rift_gargoyle` 한 종의 기존 `Pounce`를 사용한다. 본체 GLB도 같은 경로에서 Pounce만 교체했다. 42개 관절과 스킨, Ready, Sentinel을 보존했다. 실제 위치는 CharacterBody3D가 바꾼다. Root에 이동을 더하지 않는다.
- `scripts/gargoyle_flight_3d.gd`는 진로 앞 수비대 또는 성문 바깥 지점을 고정한다. 0.40초부터 올라가 최고 고도 3.8에서 날개를 펴고 1.30초부터 급강하한다. 1.65초에 반경 2.6으로 한 번 타격하고 2.85초에 일반 행동으로 복귀한다. 대기시간 18초는 시전 시작부터 센다. 원본 클립 기준 착지는 30fps의 50번이며 게임 기준은 60Hz의 99번이다.
- 공중 표적은 `EnemyActor3D.is_airborne()`으로 확인한다. 이륙과 하강 중에는 높이가 2 이하여도 근접 타격을 보류한다. 지정 공격은 착지 뒤 재개한다. 기존 궁수·마법사·망루는 원래 사거리와 사격 경로를 쓴다. 지상 투영 경로와 실제 공중 경로 양쪽의 충돌을 확인하고 열린 문이나 무너진 문을 지날 때도 미리 착지한다. 문에 대한 추가 피해는 없다.
- `EnemyActor3D.ground_position()`은 잔존 적 저장용 좌표다. 공중에서는 수평 좌표를 유지하고 원래 바닥 높이를 쓴다. 실제 공중 상태를 저장 과정에서 바꾸지 않는다. 불러오면 재사용 대기시간을 유지하고 착지 타격을 반복하지 않는다. 공용 저장 형식과 야간 저장 제한은 유지했다.
- `tests/rift_gargoyle_flight_3d_test.gd` 44개, `baseline_3d_health_test.gd` 31개, 몬스터 전용기 98개를 포함한 본편 기본·몬스터·성벽·저장 결과는 아래 검증표에서 확인한다. 별도 본편 명령·저장 검증 30개 통과. 5웨이브 180마리 등장 순서로 서문 밖 이륙, 착지, 회복 후 지상 진입까지 관찰했다.
- [야간 장면과 원본 프레임](D:/game-art/monsters-20261227/rift-gargoyle-flight-v1/index.html) · [추가 기술 회귀와 비교 실행](D:/game-art/monsters-20261227/rift-gargoyle-flight-v1/checks.md) · [제작 원본과 인계](D:/game-art/monsters-20261227/rift-gargoyle-flight-v1/README.md). 영상은 본편 정예 한 마리의 접근 구간을 분리해 촬영했다. 전체 무리는 별도 헤드리스 검사다.
