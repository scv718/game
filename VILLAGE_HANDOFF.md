# Codex 마을·경제팀 인계

날짜: 2026-10-27 (Asia/Seoul). 작업 폴더: `D:\game-village`, 브랜치: `ai/village`.
공통 계약: main `9d874924567fa96950c5d557fb9e842e994ab4c0`. 기능 개발 시작: `99b9a29`.

최신 상태: 여관 농부 관리와 실제 목재 업그레이드, 구매·판매 API, 별도 제작/거래 UI까지 추가했다. 여섯 행동 테스트 총 203/203과 3D baseline이 PASS다. 기존 task0222/0223/0224는 메인의 핵심 여관 부재 때문에 FAIL이며 이를 숨기지 않았다. 가격 기본값·main 초기 마을 복원·새 패널 진입 연결·물류·저장은 아직 완료하지 않았다. 아래는 단계별 구현·검증 이력이다.

## 2026-12-06 농부 수확물 반납

당장 수확할 작물이 없으면 농부가 들고 있는 수확물부터 마을 재고에 반납한다. 수확물이 없으면 기존 주기로 다시 확인한다. 공개 API 변경과 별도 연결 작업은 없다.

익은 작물이 한 포기뿐인 상황에서 수확부터 재고 반납까지 검증했다. 변경 전 반납 검증 실패, 변경 후 생산 루프 33/33 및 3D baseline PASS.

## 경제 거래 API

구현 파일: `scripts/village_economy.gd`, `scripts/village_resources.gd`.

```gdscript
var economy = load("res://scripts/village_economy.gd").new(VillageResources)
var hired = economy.hire_mercenary(request_id, mercenary, gold_cost, roster)
var paid = economy.grant_dungeon_rewards(unique_run_id, reward_table.get_entries())
```

- 두 결과 모두 `{ok, code, request_id, applied}`다. 처음 성공은 `committed`, 같은 요청 재호출은 `already_committed`이며 applied=false다.
- 이 코드는 실제 존재한다. 다른 브랜치에서는 구현 커밋을 검토·반영한 뒤 호출한다. Codex는 combat 브랜치를 수정하거나 main에 기능을 병합하지 않았다.
- VillageResources가 재고·성공 요청 기록을 함께 관리한다. 서비스 재생성으로 중복 지급되지 않는다. 명단 등록 실패 시 골드를 용량 제한과 무관하게 정확히 복구한다.
- 결과 시그널의 전투팀 원정별 고유 ID를 보상 ID로 쓴다. WaveManager의 기존 dungeon_id 중복 규칙은 별개다. 누락 테이블은 호출 전에 확인한다. 명시적인 빈 entries는 무보상 완료로 처리한다.
- 여러 보상 항목은 전량 성공 또는 전량 거절이다. 실패한 요청은 같은 ID·내용으로 재시도할 수 있다. 같은 성공 ID의 다른 내용은 request_conflict다.
- 시그널 구독자가 거래 중 새 거래를 요청하면 busy다. 재고 알림에서 즉시 자원을 변경하지 않는다. 기존 add/spend/get_amount의 반환형은 유지했다.
- 기존 무료 고용 UI·가격·초기 골드는 변경하지 않았다. 실제 3D roster 연결과 최종 UI wiring은 통합 작업이다. 저장·불러오기와 세션 간 중복 방지는 미구현이다.

## 실제 검증

Godot: `C:\Users\skfnx\AppData\Local\Microsoft\WinGet\Packages\GodotEngine.GodotEngine_Microsoft.Winget.Source_8wekyb3d8bbwe\Godot_v4.7.1-stable_win64_console.exe`.

| 실행 | 결과 |
| --- | --- |
| `--headless --path D:\game-village -s tests/village_economy_test.gd` | 종료 0, `VILLAGE_ECONOMY_ASSERTIONS=45/45`, `VILLAGE_ECONOMY_RESULT=PASS` |
| `--headless --path D:\game-village -s tests/baseline_3d_health_test.gd` | 종료 0, `BASELINE_3D_RESULT=PASS`; 기존 CanvasItem/ObjectDB/렌더러·텍스트 누수 진단은 남음 |

첫 테스트 실행은 검사 수 상수 오기로 42/43 FAIL이었다. 이후 누락된 입력·생존 상태 검증을 추가해 45/45로 재실행했다. 그 실패를 PASS로 보고하지 않는다. 실행 로그는 저장소 밖 `D:\game-wt\village_economy_20261027.log`, `village_economy_baseline_20261027.log`다.

## 생산·식량 루프

경제 서비스 커밋: `d1fd05d7a0c50036e283bfcb6e2675ef69e31fe7`.

- 기존 crop/meat와 두 recipe 출력이 인구 식량 소비에 등록됐다. 요리·포션은 원장의 일괄 거래로 재료와 완제품을 함께 처리한다. 생산 UI와 연금술 건물·요리 건물은 새로 만들지 않았다.
- 실제 주점에서 농부 2명·벌목꾼·광부를 고용하고, 이동한 부모 아래 실제 시설에 배치해 생산·반납·소비를 검증했다. 부모 좌표를 월드 좌표로 중복 적용하던 spawn을 수정했다.
- 주민 제거가 Actor 정리를 시작하도록 했고, 철거 후 freed Actor를 typed 변수에 먼저 대입해 발생하던 스크립트 오류도 수정했다.
- 실제 나무의 nav carve 경계에서 벌목꾼이 접근을 반복하는 문제를 재현했다. 도달 여유에 기존 navigation의 path desired distance와 cell 크기를 반영했다. 전역 navigation 정책은 변경하지 않았다.

| 추가 실행 (`--headless --fixed-fps 60 --path D:\game-village -s ...`) | 결과 |
| --- | --- |
| `tests/village_production_loop_test.gd` | 종료 0, `VILLAGE_PRODUCTION_ASSERTIONS=31/31`, `VILLAGE_PRODUCTION_RESULT=PASS` |
| `tests/task3dwrk0012_test.gd` | 종료 0, `TASK3DWRK0012_RESULT=PASS`, 실패 출력 없음 |
| `tests/task0202_test.gd` | 종료 0, `TASK0202_RESULT=PASS`, 요리 driver 실제 생산 검증 |
| `tests/task0203_test.gd` | 종료 0, `TASK0203_RESULT=PASS`, 요리·생재료 소비 검증 |
| `tests/task0212_test.gd` | 종료 0, `TASK0212_RESULT=PASS`, 포션 재료·완제품 검증 |
| `tests/baseline_3d_health_test.gd` | 종료 0, `BASELINE_3D_RESULT=PASS`, 기존 종료 시 누수 진단은 남음 |

초기 새 생산 테스트는 벌목 실패와 철거 후 스크립트 오류를 발견했다. 수정 후 31/31로 통과했다. 기존 worker 회귀도 처음에는 총 생산량이 충분한데 마지막 한 프레임에서 GATHER가 아니라는 이유로 FAIL했다. 상태가 생산 구간 중 실제로 관찰됐는지 추적하도록 수정했고, 생산량 검사도 이전 단계 누적값이 아니라 해당 단계 증가분으로 강화했다. 테스트를 삭제하거나 실패 검사를 건너뛰지 않았다.

## 개별 장비 인벤토리

생산 루프 커밋: `1fc303684c586e5e338de56dc5a8f3ed2f6152db`.

구현 파일: `scripts/equipment_inventory.gd`의 EquipmentInventory Node. 통합 시 공유 인벤토리 한 개를 생성해 전투팀에 주입한다. 세부 계약은 INTERFACES.md 10절이다.

```gdscript
var inventory = load("res://scripts/equipment_inventory.gd").new()
var received = inventory.create_item(source_request_id, definition_id, options)
var equipped = inventory.bind_item(received.item_id, mercenary_id, slot)
var released = inventory.unbind_item(received.item_id, mercenary_id, slot)
```

- 같은 종류의 실물도 instance_id로 구분한다. 지급 출처 request_id가 같으면 실물을 추가 생성하지 않는다. 조회는 깊은 복사본이고, 모든 귀속은 이 인벤토리 하나가 소유한다.
- bind_item은 빈 실물을 검증하고 기존 슬롯의 실물 해제와 새 실물 귀속을 함께 처리한다. 실패 시 기존 귀속이 보존된다. 성공 결과 previous_item_id로 이전 실물을 확인한다. 먼저 unbind하고 교체를 시도하지 않는다.
- 전투팀은 실제 용병 생존·슬롯 적합성·장비 정의를 검증한 뒤 호출하고 성공 시에만 스탯을 계산한다. 임의의 장비 스탯·직업·슬롯 개수·사망 드롭 정책은 추가하지 않았다.
- 새 인벤토리 실물과 수량형 VillageResources는 분리돼 있다. 아직 main/autoload/장비 UI에 연결하지 않았으므로 게임 전체 장비 시스템의 완료를 의미하지 않는다.

## 최종 검증

Godot editor import 종료 0이며 import 로그에 ERROR/SCRIPT ERROR는 없었다. 새 소스·테스트의 Godot uid만 커밋 대상으로 추가하고 기존 import 변경·다른 uid·외부 자산은 제외했다.

마지막으로 stdout/stderr를 모두 캡처하고 timeout·종료 코드·실패 출력·정확한 assertion 수·PASS 마커를 확인했다.

| 테스트 | 최종 결과 |
| --- | --- |
| village_economy_test.gd | 종료 0, 45/45, PASS, ERROR/SCRIPT ERROR/FAIL 없음 |
| village_production_loop_test.gd | 종료 0, 31/31, PASS, ERROR/SCRIPT ERROR/FAIL 없음 |
| equipment_inventory_test.gd | 종료 0, 30/30, PASS, ERROR/SCRIPT ERROR/FAIL 없음 |
| baseline_3d_health_test.gd | 종료 0, PASS; 기존 CanvasItem/ObjectDB/DummyTexture/ShapedText/Font 누수 진단은 남음 |

최종 증거: `D:\game-wt\village_final_verification_20261027.json` 및 같은 폴더의 `final_*.stdout.log`, `final_*.stderr.log`. 신규 세 테스트는 총 106/106이다. 기존 요리·음식·포션·작업자 회귀의 별도 결과는 위 표에 기록했다.

## 남은 작업과 통합 순서

1. 전투팀이 경제·인벤토리 구현 커밋을 검토하고, 통합 단계에서 VillageResources 주입·원정별 보상 ID·공유 EquipmentInventory 한 개·실제 roster 연결을 확정한다. Codex는 combat 브랜치의 진행 중 변경을 수정하지 않았다.
2. 실제 가격표·유료 고용 UI·상점·건설 비용·시설 업그레이드 결제는 아직 구현하지 않았다. 시작 자금 100, 임의 매매 가격, 통과용 buy/sell 함수도 추가하지 않았다. v3011_test.gd의 상점 계약은 완료로 보고하지 않는다.
3. 요리/연금술 건물·전용 UI 연결과 물류·창고·생산 시설 carry 초과 처리는 남아 있다. 현재 검증을 최종 물류 구현이나 실제 화면 전체의 완성으로 간주하지 않는다.
4. 기존 Auto Lane·큐·state는 변경하지 않았고, main에 기능을 병합하지 않았다. GameTime·main scene·project.godot·공용 HUD·전투 소스·GAME_DESIGN.md도 수정하지 않았다.
5. 새 동작을 main으로 옮기기 전 기존 원본 미커밋 변경을 보존하고, 전투팀 변경과 함께 전체 플레이를 검증해야 한다. 세션 간 저장·경제 정산 ID·장비 ID 영속성은 후속 공통 작업이다.

## 후속 작업: 여관 UI·실제 업그레이드 결제

- 여관의 주민 시설 조회에 farms를 추가했다. 농부가 UI의 실제 배치·해제 버튼으로 일할 수 있고, 상태 표시도 Farm이다. 시설/주민 목록만 기존 영역 안에 ScrollContainer로 감쌌으며 용병 영역의 부모·좌표·관리 함수를 변경하지 않았다.
- 복귀 중 Actor는 작업 슬롯을 즉시 놓지만, 같은 주민은 Actor 정리가 끝날 때까지 재배치하지 않는다. 다른 주민은 빈 슬롯에 배치할 수 있다. 복귀 완료 시 workers_changed가 발생해 여관을 다시 열지 않아도 버튼 상태가 갱신된다.
- 실제 Actor 생성에 실패한 배치는 WorkerData 배치를 복구한다. 시설의 parent가 없는 경우에는 Actor를 생성하지 않는다. 시설 슬롯 거절 시 생성한 Actor도 정리한다.
- 기존 여관 UI가 표시하던 목재 50/100 비용을 VillageResources 거래로 실제 결제한다. 골드 비용으로 바꾸거나 기존 수치를 새로 정하지 않았다. 부족하면 레벨·재고가 그대로이고 시그널 재진입으로 다음 레벨을 중복 구매하지 않는다. 기존 용병/주민 수용량 조회 이름과 수치는 유지한다.
- `tests/village_inn_management_test.gd`: 최종 종료 0, `VILLAGE_INN_ASSERTIONS=32/32`, `VILLAGE_INN_RESULT=PASS`. 실제 버튼·복귀 대기/교대·재배치·철거·부족/성공/최대 레벨 결제·기존 용병 UI 영역 보존을 검증했다. 최초 31/32 실행은 예상 검사 수 상수 오류로 FAIL이었고, 추가 복귀 완료 UI 자동 갱신 검증까지 포함해 32/32로 재실행했다.
- 변경 후 기존 village_production_loop 31/31, village_economy 45/45 및 3D baseline을 재실행해 PASS했다. baseline의 기존 종료 누수 진단은 여전하다.

### 실제 메인 초기 마을 누락: 통합 시 해결 필요

현재 `scenes/main_3d.tscn`에는 core_building scene ext_resource 선언만 있고 실제 core 건물 인스턴스가 없으며 WorldContent3D는 `grass_only=true`다. world_content_3d.gd는 이 값이면 초기 gameplay 자원 생성을 건너뛴다. CoreBuilding3D의 여관 노드가 메인에서 생성되지 않아 `count_inns()`가 0이다. 이 보호된 파일들은 수정하지 않았다.

기존 task0222/0223/0224에 비용 테이블 합계의 목재를 테스트 fixture로 공급하고 실행했지만, 세 테스트 모두 기존 메인의 여관 부재 검사가 FAIL이다. 결제·레벨·용량·UI 검사들은 통과했다. task0224에는 dummy renderer의 null material 진단도 있었다. 종료 코드는 옛 테스트 구조상 0이지만 실패 마커·FAIL 출력이 있으므로 세 테스트를 PASS로 보고하지 않는다. task0223의 최대 레벨 반복은 실패 시 멈추는 bounded 반복으로 바꿔 비용 부족 시 무한 루프를 방지했다.

후속 통합은 실제 초기 거점·주점·여관·식료품점·장비점과 자원/시설을 복원한 뒤 이 세 회귀를 다시 실행해야 한다. 이번 독립 마을 기능 검사 통과는 메인 초기 마을/UI 진입까지 완성됐다는 뜻이 아니다.

## 후속 작업: 실제 구매·판매

여관·결제·배치 커밋: `9a07e2d`.

VillageEconomy에 set_trade_prices/get_trade_prices/get_resource_price/buy_resource/sell_resource를 구현했다. 가격표는 명시적으로 주입하고 실제 초기값은 빈 표다. 단가는 양의 정수, 양방향이면 판매 단가가 구매 단가보다 높지 않아야 한다. 잘못된 표는 이전 표를 보존한다. 양방향/단방향 거래, 재고·골드 부족, 양쪽 용량 초과, 재시도, 중복 요청, 단가 변경 충돌, 정수 최대값/곱셈 overflow, 시그널 재진입을 기존 자원 거래로 처리한다.

```gdscript
economy.set_trade_prices(configured_prices)
var quote = economy.get_resource_price(resource_id, "buy")
var bought = economy.buy_resource(unique_request_id, resource_id, integer_amount)
var sold = economy.sell_resource(another_request_id, resource_id, integer_amount)
```

기존 v3011_test.gd를 실제 거래 행동 테스트로 교체해 36/36, V3011_RESULT=PASS, RESULT=PASS, 종료 0을 확인했다. 이전의 초기 골드 100 기대값이나 VillageResources에 존재하지 않는 함수 존재 검사는 유지하지 않았다. 테스트 fixture로만 가격과 자금을 준비하며 생산 시작 자금·상품 가격을 새로 정하지 않았다. 경제 서비스 45/45와 3D baseline도 재실행해 PASS했다. baseline의 알려진 종료 누수는 남아 있다.

기본 가격표·실제 상점 진입/UI·개별 장비 매매는 아직 연결하지 않았다. 이 절의 서비스 구현은 상점 전체 화면과 밸런스 완료를 뜻하지 않는다. 거래 없는 초기 표에서는 unpriced_resource로 안전하게 거절한다.

## 후속 작업: 실제 제작·거래 패널

구매·판매 API 커밋: `6c7bcd8`.

`ui/village_supply_ui.tscn`과 `scripts/village_supply_ui.gd`를 추가했다. 재고·재료·보관 용량에 맞춰 요리·포션·거래 버튼을 갱신하고 실제 기존 서비스로 처리한다. 배경 클릭과 시그널 재진입 클릭을 차단하고 ESC/닫기와 source 준비 전/후 이탈을 처리한다. source를 재설정하면 이전 구독을 해제한다. 새 `VillageResources.capacity_changed`로 보관 용량 변경도 재고 증감 없이 즉시 반영한다.

```gdscript
var panel = load("res://ui/village_supply_ui.tscn").instantiate()
panel.configure(VillageResources, configured_trade_prices)
ui_parent.add_child(panel)
panel.open()
```

이는 통합 단계의 사용 예시다. main·공용 HUD·world selection/camera는 수정하지 않았다. 전체 화면 mouse filter의 GUI 클릭 차단은 확인했지만 새 그룹 village_supply_ui의 전역 모달/단축키 연동은 main 통합 때 검증해야 한다. 기본 가격표는 빈 값이며 요리사·연금술사 건물이나 시간을 소모하는 새 생산 규칙도 임의로 추가하지 않았다. 최종 픽셀 아트 UI가 아닌 기능 검수용 Control 패널이다.

### 추가 실제 검증과 화면

- village_supply_ui_test.gd: 최종 29/29, PASS, 종료 0. 실제 버튼과 거래, 보관 용량, source 변경·해제, 작은 화면, 클릭 차단·복귀를 검증했다.
- 여섯 기능 테스트 전체(경제 45, 생산 31, 인벤토리 30, 여관 32, 거래 36, 새 UI 29) 총 203/203을 실행해 통과했다. baseline도 종료 0/PASS이며 알려진 종료 누수 3종의 ERROR와 CanvasItem/ObjectDB 경고는 남아 있다. 그 외 새 ERROR/SCRIPT ERROR/FAIL은 없었다.
- 검증 증거는 `D:\game-wt\village_followup_verification_20261027.json`, `followup_*.stdout.log`, `followup_*.stderr.log`다. 마지막 source 구독 정리 변경 후 UI 29/29도 별도로 다시 실행했다.
- Godot editor import 종료 0, ERROR/SCRIPT ERROR 없음. 새 소스·테스트의 uid만 추가하며 import 캐시·기존 변경은 커밋에 섞지 않는다.
- OpenGL 실제 렌더링 검수 종료 0, SUPPLY_PREVIEW_RESULT=PASS. 화면은 `D:\game-wt\village_supply_production_20261027.png`, `D:\game-wt\village_supply_trading_20261027.png`다. 캡처 자원/가격은 테스트 fixture이며 게임의 기본 시작 자금·가격표가 아니다. 두 탭의 문자·배치가 잘리지 않는 것을 확인했다.

## 2026-10-28 통합 브랜치에서 이어받음(Claude): 시설 연결·기본 가격표

Codex 사용이 당분간 어려워 마을 작업을 통합 브랜치(`integration/v3-combat-village`)에서 이어간다.

- 마을 시설 11종(주방·연금술 공방·교역소·원정대 회관·추모관·대장간·창고·훈련장·치료소·공병소·농가)을
  TownFill3D가 세우고 `service_buildings_3d` 그룹·`service_type` 메타로 등록한다.
- `scripts/service_interactable_3d.gd`: 클릭 진입. 주방 → 물자 패널 요리 구역, 연금술 공방 → 포션 구역,
  교역소 → 거래 탭(`VillageSupplyUI.open_section`), 원정대 회관 → 원정 준비, 추모관 → 사망 기록부.
  대장간·창고·훈련장·치료소·공병소·농가는 연결할 화면이 없어 선택되지 않고 호버에 "기능 준비 중"을 띄운다.
- `VillageSupplyUI.open()`은 기존처럼 전체 구역(식료품점). `open_section("cooking"|"alchemy"|"trade")`과
  `get_section()`을 추가했다. 기존 행 딕셔너리에 `row`(행 컨테이너)를 더했다.
- 기본 가격표 `VillageServices3D.DEFAULT_TRADE_PRICES`(골드/개): 목재 4/2, 석재 5/2, 곡물 3/1, 고기 6/3, 약초 6/3
  (구매/판매). 판매가 < 구매가라 되팔기 차익이 없다. 밸런스는 검증하지 않았고 시작 골드는 0 그대로다.
- 검증: `tests/village_facility_service_test.gd` 20/20 PASS(실제 main_3d에서 시설 클릭·구역·판매 정산),
  village_supply_ui 29/29, village_economy, integration_main_village_loop PASS.
- 남은 일: 건설 비용(사용자 커밋 b7dfad6에서 의도적으로 0), 유료 고용, 대장간 제작·강화 화면, 창고 용량과
  물류 운반, 훈련장·치료소·공병소 기능, 시설 자체를 건설 메뉴로 짓는 흐름.

## 2026-12-20 일반병 두 종류와 낮 주민 여섯 종류

- `assets/production/village_people/`에 몸체 8개, 창·방패·활·화살통·화살 5개와 동작 라이브러리 8개를 둔다. 주민은 기존 외형 순서와 키를 그대로 쓴다. `VillageBody3D.resident()`가 78관절 몸체와 원본 48fps 대기·보행을 연결한다. `MilitiaDisplay3D.attach()`가 일반병 외형 두 개에만 장비와 동작을 연결한다. 모델을 쓸 수 없을 때는 기존 시트가 남는다.
- 일반 창병은 검사 평타의 원래 공격 신호에 찌르기를 맞춘다. 왼손은 가로 방패 손잡이를 붙든다. 궁병은 화살통에서 꺼낸 화살을 시위에 건 뒤 같은 인스턴스를 비행에 넘긴다. 부대와 성벽은 기존 비행 시간, 감시탑은 발사 즉시 피해를 적용한다. 처음부터 공격이 가능하면 준비를 건너뛰고 첫 판정에 맞춘다. 전용 용병의 공격 지연 조건을 일반병에 적용하지 않는다.
- 훈련장의 장식용 창병은 허수아비 옆에 보이도록 마당 기준점에서 대각선으로 표시한다. 과녁은 메시의 중심을 겨눈다. 성문 경비는 바깥쪽을 향한다. 감시탑 일반 궁병은 카메라 쪽 발판의 기둥 사이에 표시한다. 시설별로 인물 표시 크기를 조정했다. 주민 생성·경로·귀가와 부대 편성·집결·전투 수치는 유지했다. 같은 지점에 여러 부대가 모일 때의 겹침과 성문 뒤쪽 시야 가림이 남는다.

### 검증

Godot 4.7.1.stable.mono.official.a13da4feb 실행 파일은 `D:/tools/godot-dotnet/Godot_v4.7.1-stable_mono_win64/Godot_v4.7.1-stable_mono_win64_console.exe`다. 기준은 `267fb42`와 이 변경만 합친 사본 `clean08`, 같은 기준의 공유 작업본에 이 변경을 합친 `active08`이다. 검수 루트는 `D:/game-art/tripo-motion-revision-20261220`이며 두 사본은 `local/` 아래에 있다. 사용자 데이터 경로는 각각 격리했고 검수에서 Godot AI 편집기 플러그인을 비활성화했다.

```powershell
$godot = 'D:/tools/godot-dotnet/Godot_v4.7.1-stable_mono_win64/Godot_v4.7.1-stable_mono_win64_console.exe'
foreach ($job in 'clean08','active08') {
    $folder = "D:/game-art/tripo-motion-revision-20261220/local/$job"
    foreach ($case in 'baseline_3d_health','militia_motion_3d','villager_life_3d','town_npcs_3d','watch_tower_3d','wall_rampart_3d','squad_tactics_3d','squad_upgrades_3d','watch_tower_siege_3d','mage_tower_3d','deferred_combat_3d','merc_attack_direction_3d','squad_cap_town_scale_3d','squad_elite_leader_3d','soldier_ghost_return_3d') {
        & $godot --path $folder --headless --fixed-fps 60 --script "res://tests/${case}_test.gd" --
    }
}
```

- 두 사본 모두 PASS. 기본 31, 일반병 59, 낮 주민 18, 성문·훈련장 22, 감시탑 49, 성벽 26, 부대 전술 14, 감시탑 공성 19, 공격 방향 47, 병사 귀환 12개를 확인했다. 일반병 5개 거리 조건에서 15회 공격의 신호·피해 틱과 피해량이 교체 전과 일치했다.
- 기존 편성 기대값을 쓰는 세 검사에서 FAIL. `squad_upgrades_3d` 24/29, `squad_cap_town_scale_3d` 12/19, `squad_elite_leader_3d` 19/21이다. 원본 비교 결과도 같다. 현행 훈련장 레벨별 정원과 5개 부대 규칙을 유지했다.
- 마력탑 33/33과 지연 전투 17/17은 판정 PASS. 마력탑의 빈 재질 오류와 공유본의 지연 콜백 해제 오류가 원본에서도 출력된다. 기준 사본의 지연 전투 종료 때 한 번 출력된 잔여 리소스 메시지는 `--verbose`로 두 번 재실행했을 때 나오지 않았다.
- 새 사본 `release08`에서 `& $godot --path $folder --headless --editor --import`를 두 번 실행했다. 최초 채석장 GLB 선로딩 오류 12줄은 변경 전과 같았다. 두 번째 가져오기에는 오류가 없었고 기본 검사와 일반병 검사 PASS. 가져오기 결과물은 게임 저장소에서 제외했다.
- Vulkan 화면 검수는 검수 루트에서 `python militia/render_final.py old before beforecrowd oldtown new after crowd newtown instant near far`로 `visual08` 전용 사본에 실행했다. 60fps 전후 비교에서 훈련장 3레벨의 낮 주민 30명, 밤 창병 20명과 궁병 10명의 이동 경로·집결점·귀가 시점을 대조했다. 5레벨 별도 사본은 주민 40명, 창병 35명과 궁병 15명이다. 장면 전체 플레이와 모든 세이브 변형은 검사 범위에 포함하지 않았다.
- 커밋 직전 공유본의 반격 사격 변경을 검수용 사본에도 병합했다. 같은 옵션으로 일반병 59/59, 기본 검사 31개, 공격 방향 47/47과 공유본 전용 `tests/return_fire_3d_test.gd` 19/19 PASS. 반격 사격 코드는 공유본에 남겨 두었다.
- 로그는 검수 루트의 `inspection/militia/{clean08,active08}-q4-*.log`, `*-after.log`, `active08-q5-*.log`, `prior*08-baseline-*.log`, `release08-*.log`에 있다. 전후 영상과 시각별 기록은 `deliverables/08-village/index.html`에서 확인할 수 있다.
