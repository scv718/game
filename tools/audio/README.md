# 황혼의 성채 오디오 제작

게임 실행에는 `assets/audio`와 Godot만 필요하다. 이 폴더의 Python 프로그램은 사전에 음원을 만들 때 쓴다. [음원 장부](../../assets/audio/LICENSES.md)에 현재의 164개 파일, 제작 방식, 설계 참고 자료를 기록했다.

## 제작 환경

- 확인한 환경은 Windows, CPython 3.12.15, NumPy 2.5.5, SciPy 1.18.1, FFmpeg 2026-02-09 빌드다. FFmpeg에 `libvorbis` 인코더가 포함되어 있어야 한다.
- 작업 폴더는 프로젝트 루트다. `--output`은 필수다. 새 음원을 비교할 때는 게임 프로젝트 밖의 빈 폴더로 내보낸다.
- 샘플과 음표는 파일 이름과 악기별 시드로 재현한다. Ogg는 컨테이너의 일련번호가 달라질 수 있다. 검증 시 WAV는 파일을 비교하고 Ogg는 디코딩된 PCM을 비교한다.

```powershell
$python = 'D:/tools/local-mage-3d/venv/Scripts/python.exe'
$env:PYTHONDONTWRITEBYTECODE = '1'
$env:OPENBLAS_NUM_THREADS = '1'
& $python tools/audio/render.py --output D:/game-art/audio-render
& $python tools/audio/render.py --output D:/game-art/audio-test work_chop skill_ice event_night_bell
& $python tools/audio/render.py --output D:/game-art/audio-test --masters D:/game-art/audio-wav bgm_day
```

다른 PC에서는 위 `$python`을 같은 의존성이 있는 실행 파일로 바꾼다. 선택 인수를 생략하면 전체를 만든다. 이름을 여러 개 쓰거나 `ui`, `sfx`, `music`, `ambient`, `shots`, `loops`로 묶어 만들 수도 있다. `--masters`는 반복 음원에 한해 압축 전 WAV를 추가로 남긴다.

## 소리를 바꿀 곳

| 파일 | 내용 |
|---|---|
| [score.py](score.py) | 7곡의 악보와 편곡. 한 칸은 8분음표이고 `-`는 앞 음을 늘리며 `.`은 쉰다. |
| [instruments.py](instruments.py) | 현을 뜯고 켜는 소리, 피리의 숨, 호른, 북, 종, 모음 공명 |
| [materials.py](materials.py) | 나무, 돌, 뼈, 금속, 유리의 잔향과 부딪힘, 마찰, 공기의 움직임 |
| [foley.py](foley.py) | 마을 일, 무기와 스킬, 적군, 조작음, 신호와 전환곡 |
| [landscape.py](landscape.py) | 마을, 밤, 숲, 강, 균열, 오염 지대, 던전의 순환 환경음 |
| [acoustics.py](acoustics.py) | 스테레오 배치, 잔향, 반복 경계 처리, 음량과 피크 조절, WAV·Ogg 저장 |
| [render.py](render.py) | [SoundBank](../../scripts/sound_bank.gd)에서 ID·폴더·변형 수를 읽어 파일을 만드는 진입점 |

편집한 소리를 반영할 때에는 생성한 파일 중 채택한 음원만 `assets/audio`의 같은 상대 경로에 넣고 Godot에서 다시 가져온다. 기존 .import의 UID를 보존한다. 새 효과음을 추가할 때에는 `DEFS`의 `dir`, `n`, `bus` 순서와 줄 형식을 유지하고 해당 합성 함수와 발생 지점을 연결한다. 반복 음원은 `LOOPS`와 `CUES` 또는 `DURATIONS`에 동시에 등록한다.

## 게임에서 확인할 사항

- `AudioManager`가 재생 개수·중복 억제·화면 좌우·중요 신호를 제어한다. 효과음은 24개가 기준이다. 긴급 신호는 낮은 우선순위의 소리를 먼저 끊는다. 설정의 효과음 슬라이더는 UI와 좌우 효과음도 조절한다.
- `SoundEvents3D`가 곡 전환과 게임 사건을 담당한다. 보스, 웨이브, 원정 화면, 밤, 낮 순으로 고른다. 보이지 않는 다음 습격 인원은 승리 판정을 보류하는 데만 쓰고 보스 음악은 보스 등장 후에 시작한다.
- `WorldAmbience3D`가 카메라 위치와 나무 밀도, 강의 폭, 오염 경계를 읽는다. 헤드리스 실행에서는 렌더러에 의존하는 장식 나무를 제외하고 벌목 가능한 나무 위치를 읽는다.
- `audio/default_bus_layout.tres`의 네 방향 버스는 SFX로 보낸다. Master에서 3.5 dB 보강 후 −1.5 dB로 피크를 제한한다. 기존 프로젝트 설정 키가 자동 적용되지 않아 시작 시 버스가 Master 하나이면 `AudioManager`가 레이아웃을 불러온다.
- `tests/sound_citadel_3d_test.gd`는 타이틀 진입, 곡 교대, 원정 화면, 10번째 웨이브의 세 차례 습격, 거점 함락을 실행한다. 별도 사용자 데이터 폴더에서 실행하면 저장 및 오디오 설정이 평소 플레이와 분리된다.

```powershell
# 프로젝트 루트의 새 PowerShell에서 Godot 경로를 지정한 뒤 실행한다.
$godot = (Get-ChildItem "$env:LOCALAPPDATA/Microsoft/WinGet/Packages/Godot*/Godot*console.exe" | Select-Object -First 1).FullName
$env:APPDATA = 'D:/game-art/audio-check/roaming'
$env:LOCALAPPDATA = 'D:/game-art/audio-check/local'
New-Item -ItemType Directory -Force -Path $env:APPDATA, $env:LOCALAPPDATA | Out-Null
& $godot --path . --headless --audio-driver Dummy --script res://tests/sound_citadel_3d_test.gd
```
