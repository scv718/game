# Codex 마을·경제팀 인계

날짜: 2026-10-27 (Asia/Seoul). 작업 폴더: `D:\game-village`, 브랜치: `ai/village`.
공통 계약: main `9d874924567fa96950c5d557fb9e842e994ab4c0`. 기능 개발 시작: `99b9a29`.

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

## 다음 작업과 한계

장비 인벤토리·가격표·상점·물류는 아직 완료하지 않았다. 생산 시설의 창고 용량·물류와 작업자 carry 초과 처리도 최종 물류 구현으로 간주하지 않는다. 기능 완료를 서비스 단독 테스트와 실제 UI 통합 완료로 혼동하지 않는다. 다음은 전투팀의 장비 연결을 지원할 개별 아이템 소유·귀속 인벤토리다. 장비 스탯·직업·슬롯 수를 임의로 확정하지 않는다.
