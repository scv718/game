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

## 다음 작업

농장 실제 작업자 -> crop 반납 -> 인구 식량 소비 연결, 요리/포션 제조의 용량 부족 시 재료 보존을 구현·검증한다. 장비 인벤토리·가격표·상점·물류는 아직 완료하지 않았다. 기능 완료를 서비스 단독 테스트와 실제 UI 통합 완료로 혼동하지 않는다.
