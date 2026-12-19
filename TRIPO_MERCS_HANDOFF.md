# 3D 용병 인수인계 (2026-12-19)

용병을 도트 스프라이트에서 Tripo 3D 모델로 바꾸는 작업이다. 이 문서만 읽고 이어서 작업할 수 있게 썼다.

## 1. 지금 상태

| 상태 | 용병 (look 키) |
|---|---|
| 게임 적용 완료 (11명) | 카르딘 kardin_blade, 발테르 immortal_knight, 레나 f1_tsundere, 시아 rose_sash_duelist, 루드 m1_bastard, 카일 rustcloak_swordsman, 가렛 m2_veteran, 로웬 polearm_lancer, 셀레나 moon_selene, 아린 greatstaff_mage, 세오 crossbow_ranger |
| 몸체·동작 완료, 무기 3D 없음, 게임 미적용 (7명) | 피오 w2_spark_girl, 모라 s2_tempest_witch, 바스 m1_lighter, 미렐 mothbound_scholar, 바르크 shield_bulwark, 레온 crimson_berserker, 도윤 mountain_warder |
| 캡처까지만 완료 | 란 navy_musketeer (머스킷 사격 동작은 란 전용) |
| 그림만 있음 | 칼렌 iron_vanguard(다음 차례), 노엘 dusk_cartographer, 테오 rune_artificer, 유나 temple_healer, 하람 battle_medic, 에린 grove_herbalist, 루카 dagger_shadow_scout, 제나 shortwand_elven_mage, 하준 fortress_guardian, 다온 night_courier, 세릭 m3_knight, 리아 f2_wanderer |
| 보류 | 이브 field_alchemist (사용자가 나중에 하기로 함) |

## 2. 게임 코드

- `scripts/merc_model_3d.gd` (`MercModel3D`): 모델, 무기, 외곽선, 동작 재생을 맡는다.
- `scripts/mercenary_actor_3d.gd`: `_ready`에서 `MercModel3D.attach()`를 먼저 시도하고, 모델이 없으면 기존 도트 스프라이트로 간다.
- `assets/production/ai_mercs/models/tripo/`
  - `<look>.glb`: 몸체 + 대기·달리기·공격 동작
  - `weapons/<이름>.glb`: 무기
  - `rigs.json`: look별 동작 이름과 무기 부착 위치. **여기에 항목이 있고 glb가 있으면 그 용병은 3D로 나온다.**

동작 규칙 (사용자가 정한 것):
- 대기·공격 때는 무기를 손에 들고, 이동할 때는 허리나 등에 넣는다.
- 베기는 칼날이 움직이는 방향을 향한다.
- 지팡이는 돌리지 않는다. 머리가 늘 위, 땅을 찍을 때는 아래쪽 끝으로 찍는다.
- 방패는 세워서 몸 바깥에 둔다. 몸을 뚫으면 안 된다.
- 카르딘의 공격은 수평 베기로 확정했다. 내려찍기로 되돌리지 않는다.

## 3. 새 용병을 게임에 넣는 순서

도구는 `D:/Tools/tripo-mercs/`, 원본 모델은 `D:/game-art/char-models-20261219/rigged/`에 있다.
Blender는 `C:/Program Files/Blender Foundation/Blender 5.2/blender.exe`다.

1. **변환:** Tripo에서 받은 glb는 압축돼 있어 Godot이 못 읽는다.
   `blender -b --factory-startup -P glb_plain.py -- raw.glb <이름>_anim.glb`
   위 7명은 이미 `<이름>_anim.glb`로 변환했다.
2. **겉옷 합치기 (모라·바스·미렐만):** 이 셋의 `_anim.glb`는 **겉옷을 뺀 몸**이다. 겉옷이 있는 모델과 합쳐야 한다.
   `blender -b --factory-startup -P coat_tripo.py -- D:/game-art/char-models-20261219/<look>_plain.glb <이름>_anim.glb <이름>_split.glb 0.5`
   같은 폴더의 `m1_lighter_split.glb`, `mothbound_scholar_split.glb`, `s2_tempest_witch_split.glb`는 새 공격 동작이 들어가기 전 파일이다. 모라의 판초는 예전 결과가 만족스럽지 않아 눈으로 확인해야 한다.
3. **무기 만들기:** 참고 그림은 `D:/game-art/weapons-20261219/<look>.png`. 완드는 `s2_tempest_witch_wand2.png`와 `w2_spark_girl_wand2.png`다. 완성한 glb를 `D:/game-art/weapons-20261219/3d/plain/`에 둔다.
4. **무기 위치 계산:** `dump_rigs.sh`에 `run <이름> <모델> <무기> <뒤집기 0/1> <길이> <각도> <쥐는 위치> "<방패>" <back|hip>` 줄을 더한다. 길이는 키에 대한 비율이다. 필요한 줄만 남기고 돌리면 빠르다.
   결과는 `D:/game-art/char-models-20261219/capture/rig_<이름>/rig.json`에 나온다.
   계산은 `D:/Tools/trellis2/capture_tripo_walk.gd`가 한다. `DUMP_ONLY=1`을 빼면 확인용 그림도 뽑는다.
5. **게임에 복사:** 몸체를 `models/tripo/<look>.glb`로, 무기를 `models/tripo/weapons/`로 복사하고 등록한다.
   `python D:/Tools/tripo-mercs/add_rig.py <look> <rig.json 경로> <무기파일명> [방패파일명]`
6. **임포트:** `bash /d/Tools/godot-dotnet.sh --headless --path . --import`
7. **확인:** `bash /d/Tools/godot-dotnet.sh --path . --position 10000,10000 --audio-driver Dummy --fixed-fps 20 -s D:/Tools/tripo-mercs/lineup_test.gd -- <그림 저장 폴더>`
   용병을 세워 놓고 대기·달리기·공격 그림을 저장한다. 새 용병은 스크립트의 `LOOKS`에 더한다.

모라는 `mercenary_actor_3d.gd`에 전용 모델(`mora.glb`)을 먼저 쓰는 코드가 작업 폴더에 따로 있다(다른 세션의 미커밋 변경). 새 모델로 바꾸려면 그 분기를 먼저 정리해야 한다.

## 4. 무기·동작 짝

| 용병 | 무기 | 이미 들어 있는 공격 동작 |
|---|---|---|
| 피오·모라 | 완드 | 완드 겨누기 |
| 바스 | 랜턴 달린 긴 지팡이 (`STAFF=1`) | 지팡이를 세우고 불 쏘기 |
| 미렐 | 마법서. 왼손에 들고 오른손으로 시전 | 책 들고 시전 |
| 바르크 | 타워 실드 + 짧은 검 | 방패 들고 찌르기 |
| 레온 | 양손 도끼 | 양손 내려치기. 예비로 단검·치유·물약 투척도 들어 있음 |
| 도윤 | 한손 도끼 + 둥근 방패 | 한손 내려찍기 |

미렐의 책은 왼손 무기라 지금 도구가 그대로 지원하지 않는다(무기는 오른손, `WEAPON2`는 왼손 방패로 처리).

## 5. Tripo

- 기존 계정은 크레딧이 거의 없다. 새 계정은 결제 전이다. 칼렌부터 이어서 만든다.
- 기본 단가: 몸체 25, 리깅 20, 새 동작 20. 동작 입히기와 내보내기는 크레딧이 줄지 않았다.
- 설정: `family=hd`, `model_version=v3.1-20260211`, `texture=true`, `pbr=false`, `face_limit` 몸체 100000·무기 30000, 리깅은 `topology=biped`.
- 원본 그림은 팔을 45도 벌리고 무기를 들지 않은 자세여야 한다. 코트나 망토가 있으면 겉옷을 뺀 그림도 따로 필요하다.
- 계정이 바뀌면 예전 모델·동작 ID는 쓸 수 없다. 백업은 `D:/game-art/tripo-account-backup-20261219/`, ID 기록은 그 안의 `batch2_tasks.tsv`.
- 같은 뼈 이름을 쓰므로 동작을 다른 캐릭터로 옮길 수 있다. 쉬는 자세 대비 월드 회전 차이를 옮기면 된다. 계산으로만 확인했고 변환 도구는 아직 없다.

## 6. 남은 문제

- **세오가 배치 테스트에서 나오지 않는다(`NO_ACTOR`).** 모델 문제가 아니라 용병 자체가 생성되지 않는다. 원인은 모른다. 궁수 배치 규칙부터 본다.
- 앞으로 나가는 공격은 몸이 앞으로 갔다가 제자리로 튄다.
- 카르딘의 검은 검은 어두운 배경에서 잘 안 보인다.
- 조명을 받지 않아 밤에도 밝기가 같다(도트 스프라이트와 같은 방식).
- 실제 전투에서 여러 명이 뭉쳤을 때 한 명씩 자세히 확인하지 못했다.
- 루드(m1_bastard)는 공격할 때 정면이 아니라 약 65도 옆으로 돌진한다. 동작 파일의 이동 방향을 재서 확인했고 아직 고치지 않았다.

### 테스트 (2026-12-19)

| 검사 | 이 커밋만 담은 체크아웃 | 여러 세션 변경이 섞인 작업 폴더 |
|---|---|---|
| `tests/baseline_3d_health_test.gd` | 통과 | 실패: `exactly one Camera3D owner` |
| `lineup_test.gd` | 11명 중 10명 3D로 나옴 (세오만 `NO_ACTOR`) | 같음 |

작업 폴더의 실패는 다른 미커밋 변경에서 생긴 것이다. 어느 변경인지는 찾지 않았다.

## 7. 작업 규칙

- 이 폴더에는 여러 세션의 미커밋 변경이 섞여 있다. **자기 파일만 골라 커밋하고 `git add -A`와 `git stash`를 쓰지 않는다.**
- 게임은 화면 밖(`--position 10000,10000`)에서 백그라운드로 띄운다.
- 사용자에게는 한국어로만 답한다.
- 사용자가 싫어한 것: 특정 게임과 똑같은 그림체, 뛸 때 흔들리는 무기, 지팡이 돌리기.
- `D:/Comfy-Desktop`과 `D:/Tools/trellis2`, `D:/Tools/tripo-mercs`는 지우지 않는다.
